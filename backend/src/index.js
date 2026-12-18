// One Country Left — real backend (Cloudflare Worker + D1).
//
// One secret vote + one guess per device per UTC day. At 00:00 UTC the
// most-voted country is eliminated (cron at 00:05 UTC, plus lazy
// self-healing on /state). See backend/README.md for the full contract.
//
// Privacy: device ids and IPs are stored only as salted SHA-256 hashes.
// The only location kept is the voter's country (request.cf.country).
// No accounts, no names, no raw identifiers.

import { COUNTRY_CODES } from "./countries.js"; // generated, see scripts/
const COUNTRY_SET = new Set(COUNTRY_CODES);
const DAY_MS = 86400000;
const MAX_BODY_BYTES = 2048;
const ONLINE_WINDOW_MS = 120000; // "online now" = heartbeat in last 120s
const DEFAULT_IP_DEVICE_CAP = 20; // distinct devices per IP-hash per day
const RATE_LIMIT_PER_MINUTE = 60; // POSTs per IP-hash (per isolate, v1)
const UUID_RE =
  /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/;

// ---------------------------------------------------------------- time ----

function seasonStartMs(env) {
  const raw = String(env.SEASON_START || "2027-01-01");
  const ms = Date.parse(raw.length <= 10 ? raw + "T00:00:00Z" : raw);
  return Number.isFinite(ms) ? ms : Date.UTC(2027, 0, 1);
}

/** Current time. The x-test-now header is honoured ONLY when the
 *  ALLOW_TEST_CLOCK env flag is "1" (local dev / tests). Never set it in
 *  production — it would let clients pick their own day. */
function nowMs(request, env) {
  if (env.ALLOW_TEST_CLOCK === "1" && request) {
    const header = request.headers.get("x-test-now");
    if (header) {
      const parsed = /^\d+$/.test(header) ? Number(header) : Date.parse(header);
      if (Number.isFinite(parsed)) return parsed;
    }
  }
  return Date.now();
}

/** 1-based season day containing `now`. Clamped to >= 1, so set
 *  SEASON_START to the actual launch date (UTC) at deploy time. */
function dayNumber(env, now) {
  return Math.max(1, Math.floor((now - seasonStartMs(env)) / DAY_MS) + 1);
}

function revealAtMs(env, day) {
  return seasonStartMs(env) + day * DAY_MS; // 00:00 UTC ending `day`
}

// -------------------------------------------------------------- helpers ----

async function sha256Hex(text) {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(text)
  );
  return [...new Uint8Array(digest)]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function salt(env) {
  return String(env.DEVICE_SALT || "dev-only-salt-change-me");
}

async function deviceHash(env, device) {
  return sha256Hex(salt(env) + ":device:" + device.toLowerCase());
}

async function ipHash(env, request) {
  const ip =
    request.headers.get("cf-connecting-ip") ||
    request.headers.get("x-forwarded-for") ||
    "unknown";
  return sha256Hex(salt(env) + ":ip:" + ip.split(",")[0].trim());
}

function voterCountry(request) {
  const code = request.cf && request.cf.country;
  return code && COUNTRY_SET.has(code) ? code : "??";
}

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
      // No Access-Control-Allow-Origin on purpose: the only client is the
      // native app (no browser origin). Browsers therefore cannot read
      // responses cross-origin, which is the lockdown we want for v1.
      "x-content-type-options": "nosniff",
    },
  });
}

function error(code, status) {
  return json({ error: code }, status);
}

// In-memory POST rate limit. Per-isolate, so it is a speed bump against
// naive flooding, not a hard guarantee. v2 hardening: App Attest +
// Cloudflare rate-limiting rules (see README).
const rateBuckets = new Map();
function rateLimited(key, now) {
  const windowStart = Math.floor(now / 60000);
  const bucketKey = key + ":" + windowStart;
  const count = (rateBuckets.get(bucketKey) || 0) + 1;
  rateBuckets.set(bucketKey, count);
  if (rateBuckets.size > 10000) rateBuckets.clear();
  return count > RATE_LIMIT_PER_MINUTE;
}

// --------------------------------------------------------------- reveals ---

async function eliminatedSet(db) {
  const { results } = await db
    .prepare("SELECT eliminated FROM reveals WHERE eliminated IS NOT NULL")
    .all();
  return new Set(results.map((r) => r.eliminated));
}

/**
 * Create reveal rows for every completed day that lacks one. Idempotent:
 * safe to call from cron and lazily from /state, and safe under races
 * (INSERT OR IGNORE on the day primary key).
 *
 * Rules:
 * - Most votes wins (loses). Tie-break: earliest first-vote timestamp
 *   among that country's current votes, then country code A-Z.
 * - A day with zero votes eliminates nobody: eliminated = NULL, the
 *   season simply extends by a day.
 * - Stops once one country remains (season winner).
 */
export async function ensureReveals(env, now) {
  const db = env.DB;
  const today = dayNumber(env, now);
  const eliminated = await eliminatedSet(db);

  for (let day = 1; day < today; day++) {
    if (COUNTRY_CODES.length - eliminated.size <= 1) break;

    const existing = await db
      .prepare("SELECT day FROM reveals WHERE day = ?")
      .bind(day)
      .first();
    if (existing) continue;

    const { results: tally } = await db
      .prepare(
        `SELECT country, COUNT(*) AS votes, MIN(created_at) AS first_at
           FROM votes WHERE day = ?
          GROUP BY country
          ORDER BY votes DESC, first_at ASC, country ASC`
      )
      .bind(day)
      .all();

    const totalVotes = tally.reduce((sum, r) => sum + r.votes, 0);
    const topFive = tally
      .slice(0, 5)
      .map((r) => ({ country: r.country, votes: r.votes }));
    const out = totalVotes > 0 ? tally[0].country : null;

    let guessPercent = 0;
    if (out) {
      const guessRow = await db
        .prepare(
          `SELECT COUNT(*) AS total,
                  SUM(CASE WHEN country = ? THEN 1 ELSE 0 END) AS correct
             FROM guesses WHERE day = ?`
        )
        .bind(out, day)
        .first();
      if (guessRow && guessRow.total > 0) {
        guessPercent = Math.round((100 * (guessRow.correct || 0)) / guessRow.total);
      }
    }

    await db
      .prepare(
        `INSERT OR IGNORE INTO reveals
           (day, eliminated, top_five, total_votes, guess_correct_percent, created_at)
         VALUES (?, ?, ?, ?, ?, ?)`
      )
      .bind(day, out, JSON.stringify(topFive), totalVotes, guessPercent, now)
      .run();

    if (out) eliminated.add(out);
  }
}

function revealToJSON(row) {
  if (!row) return null;
  let topFive = [];
  try {
    topFive = JSON.parse(row.top_five);
  } catch (_) {
    topFive = [];
  }
  return {
    day: row.day,
    eliminated: row.eliminated,
    topFive,
    totalVotes: row.total_votes,
    guessCorrectPercent: row.guess_correct_percent,
  };
}

// ---------------------------------------------------------------- routes ---

async function handleState(request, env, now) {
  await ensureReveals(env, now);
  const db = env.DB;
  const today = dayNumber(env, now);
  const url = new URL(request.url);
  const device = url.searchParams.get("device");

  const { results: revealRows } = await db
    .prepare("SELECT * FROM reveals ORDER BY day ASC")
    .all();
  const history = revealRows.map(revealToJSON);
  const eliminated = history
    .filter((r) => r.eliminated)
    .map((r) => ({ day: r.day, country: r.eliminated }));
  const countriesLeft = COUNTRY_CODES.length - eliminated.length;

  const votesRow = await db
    .prepare("SELECT COUNT(*) AS n FROM votes WHERE day = ?")
    .bind(today)
    .first();
  const onlineRow = await db
    .prepare("SELECT COUNT(*) AS n FROM heartbeats WHERE last_seen > ?")
    .bind(now - ONLINE_WINDOW_MS)
    .first();
  const { results: feedRows } = await db
    .prepare(
      `SELECT from_country, target_country, created_at FROM feed
        ORDER BY id DESC LIMIT 30`
    )
    .all();

  let myVote = null;
  let myGuess = null;
  if (device && UUID_RE.test(device)) {
    const hash = await deviceHash(env, device);
    const vote = await db
      .prepare("SELECT country FROM votes WHERE day = ? AND device_hash = ?")
      .bind(today, hash)
      .first();
    const guess = await db
      .prepare("SELECT country FROM guesses WHERE day = ? AND device_hash = ?")
      .bind(today, hash)
      .first();
    myVote = vote ? vote.country : null;
    myGuess = guess ? guess.country : null;
  }

  const winner =
    countriesLeft === 1
      ? COUNTRY_CODES.find((c) => !eliminated.some((e) => e.country === c))
      : null;

  return json({
    seasonStart: new Date(seasonStartMs(env)).toISOString(),
    day: today,
    countriesLeft,
    eliminated,
    votesToday: votesRow ? votesRow.n : 0,
    onlineNow: onlineRow ? onlineRow.n : 0,
    revealAt: new Date(revealAtMs(env, today)).toISOString(),
    yesterday: history.find((r) => r.day === today - 1) || null,
    history,
    myVote,
    myGuess,
    // Vote targets stay secret until the reveal: never send them.
    feed: feedRows.map((r) => ({
      from: r.from_country,
      at: new Date(r.created_at).toISOString(),
    })),
    votingOpen: countriesLeft > 1,
    winner,
  });
}

async function readBody(request) {
  const declared = Number(request.headers.get("content-length") || 0);
  if (declared > MAX_BODY_BYTES) return { tooLarge: true };
  const text = await request.text();
  if (text.length > MAX_BODY_BYTES) return { tooLarge: true };
  try {
    return { body: JSON.parse(text || "{}") };
  } catch (_) {
    return { invalid: true };
  }
}

/** Shared validation for /vote and /guess. Returns {device, country, hash,
 *  today} or {response} with the error to send. */
async function validatePick(request, env, now) {
  const { body, invalid, tooLarge } = await readBody(request);
  if (tooLarge) return { response: error("payload_too_large", 413) };
  if (invalid || !body || typeof body !== "object") {
    return { response: error("invalid_json", 400) };
  }
  const { device, country } = body;
  if (typeof device !== "string" || !UUID_RE.test(device)) {
    return { response: error("invalid_device", 400) };
  }
  if (typeof country !== "string" || !COUNTRY_SET.has(country)) {
    return { response: error("invalid_country", 400) };
  }
  await ensureReveals(env, now);
  const eliminated = await eliminatedSet(env.DB);
  if (COUNTRY_CODES.length - eliminated.size <= 1) {
    return { response: error("season_over", 409) };
  }
  if (eliminated.has(country)) {
    return { response: error("country_eliminated", 422) };
  }
  return {
    device,
    country,
    hash: await deviceHash(env, device),
    today: dayNumber(env, now),
  };
}

async function handleVote(request, env, now) {
  const pick = await validatePick(request, env, now);
  if (pick.response) return pick.response;
  const db = env.DB;
  const ip = await ipHash(env, request);
  const cap = Number(env.IP_DEVICE_CAP || DEFAULT_IP_DEVICE_CAP);

  // Per-IP cap: one household/NAT is fine, a vote farm is not. Counted
  // across today's votes from this IP-hash, excluding this device itself
  // (changing your vote never trips the cap).
  const capRow = await db
    .prepare(
      `SELECT COUNT(DISTINCT device_hash) AS n FROM votes
        WHERE day = ? AND ip_hash = ? AND device_hash != ?`
    )
    .bind(pick.today, ip, pick.hash)
    .first();
  if (capRow && capRow.n >= cap) return error("ip_device_cap", 429);

  const from = voterCountry(request);
  await db
    .prepare(
      `INSERT INTO votes
         (day, device_hash, country, voter_country, ip_hash, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT(day, device_hash) DO UPDATE SET
         country = excluded.country,
         voter_country = excluded.voter_country,
         ip_hash = excluded.ip_hash,
         updated_at = excluded.updated_at`
    )
    .bind(pick.today, pick.hash, pick.country, from, ip, now, now)
    .run();

  await db
    .prepare(
      "INSERT INTO feed (day, from_country, target_country, created_at) VALUES (?, ?, ?, ?)"
    )
    .bind(pick.today, from, pick.country, now)
    .run();

  const votesRow = await db
    .prepare("SELECT COUNT(*) AS n FROM votes WHERE day = ?")
    .bind(pick.today)
    .first();
  return json({
    ok: true,
    day: pick.today,
    myVote: pick.country,
    votesToday: votesRow ? votesRow.n : 0,
  });
}

async function handleGuess(request, env, now) {
  const pick = await validatePick(request, env, now);
  if (pick.response) return pick.response;
  await env.DB
    .prepare(
      `INSERT INTO guesses (day, device_hash, country, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?)
       ON CONFLICT(day, device_hash) DO UPDATE SET
         country = excluded.country, updated_at = excluded.updated_at`
    )
    .bind(pick.today, pick.hash, pick.country, now, now)
    .run();
  return json({ ok: true, day: pick.today, myGuess: pick.country });
}

async function handleHeartbeat(request, env, now) {
  const { body, invalid, tooLarge } = await readBody(request);
  if (tooLarge) return error("payload_too_large", 413);
  if (invalid || !body || typeof body.device !== "string" || !UUID_RE.test(body.device)) {
    return error("invalid_device", 400);
  }
  const hash = await deviceHash(env, body.device);
  await env.DB
    .prepare(
      `INSERT INTO heartbeats (device_hash, last_seen) VALUES (?, ?)
       ON CONFLICT(device_hash) DO UPDATE SET last_seen = excluded.last_seen`
    )
    .bind(hash, now)
    .run();
  const onlineRow = await env.DB
    .prepare("SELECT COUNT(*) AS n FROM heartbeats WHERE last_seen > ?")
    .bind(now - ONLINE_WINDOW_MS)
    .first();
  return json({ ok: true, onlineNow: onlineRow ? onlineRow.n : 0 });
}

// ----------------------------------------------------------------- entry ---

export async function handleRequest(request, env) {
  const now = nowMs(request, env);
  const url = new URL(request.url);
  const path = url.pathname.replace(/\/+$/, "") || "/";

  try {
    if (request.method === "GET" && path === "/health") {
      return json({ ok: true });
    }
    if (request.method === "GET" && path === "/state") {
      return await handleState(request, env, now);
    }
    if (request.method === "POST") {
      const ip = await ipHash(env, request);
      if (rateLimited(ip, now)) return error("rate_limited", 429);
      if (path === "/vote") return await handleVote(request, env, now);
      if (path === "/guess") return await handleGuess(request, env, now);
      if (path === "/heartbeat") return await handleHeartbeat(request, env, now);
    }
    if (request.method === "OPTIONS") return new Response(null, { status: 204 });
    return error("not_found", 404);
  } catch (err) {
    console.error("worker error", err && err.stack ? err.stack : err);
    return error("internal", 500);
  }
}

export default {
  fetch(request, env) {
    return handleRequest(request, env);
  },
  async scheduled(_event, env) {
    const now = Date.now();
    await ensureReveals(env, now);
    // Housekeeping: feed only needs to be recent; heartbeats are ephemeral.
    await env.DB
      .prepare("DELETE FROM feed WHERE created_at < ?")
      .bind(now - 7 * DAY_MS)
      .run();
    await env.DB
      .prepare("DELETE FROM heartbeats WHERE last_seen < ?")
      .bind(now - DAY_MS)
      .run();
  },
};
