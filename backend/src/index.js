// One Country Left — real backend (Cloudflare Worker + D1).
//
// One secret vote + one guess per device per UTC day. At 00:00 UTC the
// most-voted country is eliminated (cron at 00:05 UTC, plus lazy
// self-healing on /state). See backend/README.md for the full contract.
//
// Privacy: device ids and IPs are stored only as salted SHA-256 hashes.
// The only location kept is the voter's country (request.cf.country).
// Accounts are optional (Apple / Google / email); guest play needs none.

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
function rateLimited(key, now, limit = RATE_LIMIT_PER_MINUTE) {
  const windowStart = Math.floor(now / 60000);
  const bucketKey = key + ":" + windowStart;
  const count = (rateBuckets.get(bucketKey) || 0) + 1;
  rateBuckets.set(bucketKey, count);
  if (rateBuckets.size > 10000) rateBuckets.clear();
  return count > limit;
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

async function readBody(request, maxBytes = MAX_BODY_BYTES) {
  const declared = Number(request.headers.get("content-length") || 0);
  if (declared > maxBytes) return { tooLarge: true };
  const text = await request.text();
  if (text.length > maxBytes) return { tooLarge: true };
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

  await associateSessionDevice(request, env, pick.device, now);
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
  await associateSessionDevice(request, env, pick.device, now);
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

// ------------------------------------------------------------------ auth ---
// Optional accounts. Guest play is unchanged: every game endpoint works
// with only a device id. Signing in links that device identity to a user
// so picks/streak identity survive a reinstall or a new phone.
//
// Providers: Sign in with Apple (identity token verified against Apple
// JWKS), Google (ID token verified against Google JWKS), email+password
// (PBKDF2-HMAC-SHA256 via WebCrypto, per-user salt, never plaintext).
// Sessions are random bearer tokens; only a salted SHA-256 hash is stored.

const APPLE_ISSUER = "https://appleid.apple.com";
const APPLE_JWKS_URL = "https://appleid.apple.com/auth/keys";
const APPLE_AUDIENCE = "com.abdulrahman.onecountryleft"; // bundle id
const GOOGLE_ISSUERS = ["https://accounts.google.com", "accounts.google.com"];
const GOOGLE_JWKS_URL = "https://www.googleapis.com/oauth2/v3/certs";
const SESSION_TTL_MS = 90 * DAY_MS;
const PBKDF2_ITERATIONS = 100000;
const AUTH_RATE_LIMIT_PER_MINUTE = 15;
const AUTH_MAX_BODY_BYTES = 16384; // identity tokens exceed the game cap
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

const AUTH_TABLES_SQL = [
  `CREATE TABLE IF NOT EXISTS users (
     id TEXT PRIMARY KEY,
     email TEXT,
     display_name TEXT,
     password_hash TEXT,
     password_salt TEXT,
     password_iterations INTEGER,
     created_at INTEGER NOT NULL,
     updated_at INTEGER NOT NULL
   )`,
  `CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email
     ON users (email) WHERE email IS NOT NULL`,
  `CREATE TABLE IF NOT EXISTS user_identities (
     provider TEXT NOT NULL,
     subject TEXT NOT NULL,
     user_id TEXT NOT NULL,
     email TEXT,
     created_at INTEGER NOT NULL,
     PRIMARY KEY (provider, subject)
   )`,
  `CREATE INDEX IF NOT EXISTS idx_identities_user ON user_identities (user_id)`,
  `CREATE TABLE IF NOT EXISTS sessions (
     token_hash TEXT PRIMARY KEY,
     user_id TEXT NOT NULL,
     device_hash TEXT,
     created_at INTEGER NOT NULL,
     expires_at INTEGER NOT NULL,
     last_seen INTEGER NOT NULL
   )`,
  `CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions (user_id)`,
  `CREATE TABLE IF NOT EXISTS user_devices (
     device_hash TEXT PRIMARY KEY,
     user_id TEXT NOT NULL,
     linked_at INTEGER NOT NULL
   )`,
  `CREATE INDEX IF NOT EXISTS idx_user_devices_user ON user_devices (user_id)`,
];

const authTablesReadyFor = new WeakSet();
/** Idempotent; also shipped as migrations/0002_accounts.sql. Safe to run
 *  lazily so a deploy that forgets the migration still works. */
async function ensureAuthTables(env) {
  if (authTablesReadyFor.has(env.DB)) return;
  for (const sql of AUTH_TABLES_SQL) {
    await env.DB.prepare(sql).run();
  }
  authTablesReadyFor.add(env.DB);
}

function base64UrlEncode(bytes) {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function base64UrlDecode(text) {
  const padded = text.replace(/-/g, "+").replace(/_/g, "/")
    .padEnd(Math.ceil(text.length / 4) * 4, "=");
  const binary = atob(padded);
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

function randomToken() {
  return base64UrlEncode(crypto.getRandomValues(new Uint8Array(32)));
}

async function sessionTokenHash(env, token) {
  return sha256Hex(salt(env) + ":session:" + token);
}

const jwksCache = new Map(); // url -> {keys, fetchedAt}
async function fetchJwks(url) {
  const cached = jwksCache.get(url);
  if (cached && Date.now() - cached.fetchedAt < 3600000) return cached.keys;
  const res = await fetch(url);
  if (!res.ok) throw new Error("jwks_fetch_failed");
  const body = await res.json();
  const keys = Array.isArray(body.keys) ? body.keys : [];
  jwksCache.set(url, { keys, fetchedAt: Date.now() });
  return keys;
}

/** Verify an RS256 JWT against a JWKS endpoint. Returns claims or null. */
async function verifyJwt(token, { jwksUrl, issuers, audiences, now }) {
  if (typeof token !== "string" || token.length > 8192) return null;
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  let header, claims;
  try {
    header = JSON.parse(new TextDecoder().decode(base64UrlDecode(parts[0])));
    claims = JSON.parse(new TextDecoder().decode(base64UrlDecode(parts[1])));
  } catch (_) {
    return null;
  }
  if (header.alg !== "RS256" || typeof header.kid !== "string") return null;
  if (!issuers.includes(claims.iss)) return null;
  const auds = Array.isArray(claims.aud) ? claims.aud : [claims.aud];
  if (!auds.some((a) => audiences.includes(a))) return null;
  const nowSec = Math.floor(now / 1000);
  if (typeof claims.exp !== "number" || claims.exp <= nowSec) return null;
  if (typeof claims.sub !== "string" || !claims.sub) return null;

  let keys;
  try {
    keys = await fetchJwks(jwksUrl);
  } catch (_) {
    return null;
  }
  const jwk = keys.find((k) => k.kid === header.kid && k.kty === "RSA");
  if (!jwk) {
    jwksCache.delete(jwksUrl); // key rotation: refetch once
    try {
      keys = await fetchJwks(jwksUrl);
    } catch (_) {
      return null;
    }
  }
  const retryJwk = keys.find((k) => k.kid === header.kid && k.kty === "RSA");
  if (!retryJwk) return null;
  try {
    const key = await crypto.subtle.importKey(
      "jwk",
      { kty: "RSA", n: retryJwk.n, e: retryJwk.e, alg: "RS256", ext: true },
      { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
      false,
      ["verify"]
    );
    const valid = await crypto.subtle.verify(
      "RSASSA-PKCS1-v1_5",
      key,
      base64UrlDecode(parts[2]),
      new TextEncoder().encode(parts[0] + "." + parts[1])
    );
    return valid ? claims : null;
  } catch (_) {
    return null;
  }
}

async function hashPassword(password, saltBytes, iterations) {
  const material = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(password), "PBKDF2", false, ["deriveBits"]
  );
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", hash: "SHA-256", salt: saltBytes, iterations },
    material,
    256
  );
  return base64UrlEncode(new Uint8Array(bits));
}

function timingSafeEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length !== b.length) {
    return false;
  }
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

async function publicUser(env, userId) {
  const user = await env.DB
    .prepare("SELECT id, email, display_name, created_at FROM users WHERE id = ?")
    .bind(userId)
    .first();
  if (!user) return null;
  const { results: identities } = await env.DB
    .prepare("SELECT provider FROM user_identities WHERE user_id = ?")
    .bind(userId)
    .all();
  const providers = identities.map((r) => r.provider);
  const me = await env.DB
    .prepare("SELECT password_hash FROM users WHERE id = ?")
    .bind(userId)
    .first();
  if (me && me.password_hash && !providers.includes("email")) providers.push("email");
  const devices = await env.DB
    .prepare("SELECT COUNT(*) AS n FROM user_devices WHERE user_id = ?")
    .bind(userId)
    .first();
  return {
    id: user.id,
    email: user.email,
    displayName: user.display_name,
    providers,
    linkedDevices: devices ? devices.n : 0,
    createdAt: new Date(user.created_at).toISOString(),
  };
}

async function linkDevice(env, userId, device, now) {
  if (typeof device !== "string" || !UUID_RE.test(device)) return false;
  const hash = await deviceHash(env, device);
  await env.DB
    .prepare(
      `INSERT INTO user_devices (device_hash, user_id, linked_at) VALUES (?, ?, ?)
       ON CONFLICT(device_hash) DO UPDATE SET
         user_id = excluded.user_id, linked_at = excluded.linked_at`
    )
    .bind(hash, userId, now)
    .run();
  return true;
}

async function createSession(env, userId, device, now) {
  const token = randomToken();
  const hash =
    typeof device === "string" && UUID_RE.test(device)
      ? await deviceHash(env, device)
      : null;
  await env.DB
    .prepare(
      `INSERT INTO sessions
         (token_hash, user_id, device_hash, created_at, expires_at, last_seen)
       VALUES (?, ?, ?, ?, ?, ?)`
    )
    .bind(await sessionTokenHash(env, token), userId, hash, now, now + SESSION_TTL_MS, now)
    .run();
  if (device) await linkDevice(env, userId, device, now);
  return token;
}

async function authSuccess(env, userId, device, now) {
  const token = await createSession(env, userId, device, now);
  return json({
    ok: true,
    token,
    expiresAt: new Date(now + SESSION_TTL_MS).toISOString(),
    user: await publicUser(env, userId),
  });
}

/** Resolve Authorization: Bearer <token> to a user id, or null. */
async function sessionUserId(request, env, now) {
  const header = request.headers.get("authorization") || "";
  const match = /^Bearer\s+(.+)$/i.exec(header.trim());
  if (!match) return null;
  await ensureAuthTables(env);
  const row = await env.DB
    .prepare("SELECT user_id, expires_at FROM sessions WHERE token_hash = ?")
    .bind(await sessionTokenHash(env, match[1].trim()))
    .first();
  if (!row || row.expires_at <= now) return null;
  return row.user_id;
}

/** If a valid session rides along on a game request, associate the
 *  device with that user. Guests (no header) are untouched. */
async function associateSessionDevice(request, env, device, now) {
  try {
    const userId = await sessionUserId(request, env, now);
    if (userId) await linkDevice(env, userId, device, now);
  } catch (_) {
    // Association must never break voting.
  }
}

async function findOrCreateProviderUser(env, provider, claims, displayName, now) {
  const existing = await env.DB
    .prepare("SELECT user_id FROM user_identities WHERE provider = ? AND subject = ?")
    .bind(provider, claims.sub)
    .first();
  if (existing) {
    if (displayName) {
      await env.DB
        .prepare(
          "UPDATE users SET display_name = COALESCE(display_name, ?), updated_at = ? WHERE id = ?"
        )
        .bind(displayName, now, existing.user_id)
        .run();
    }
    return existing.user_id;
  }
  const email =
    typeof claims.email === "string" && EMAIL_RE.test(claims.email)
      ? claims.email.toLowerCase()
      : null;
  // Same verified email as an existing account: attach this provider to it
  // instead of creating a duplicate account.
  if (email && claims.email_verified !== false && claims.email_verified !== "false") {
    const byEmail = await env.DB
      .prepare("SELECT id FROM users WHERE email = ?")
      .bind(email)
      .first();
    if (byEmail) {
      await env.DB
        .prepare(
          `INSERT OR IGNORE INTO user_identities
             (provider, subject, user_id, email, created_at) VALUES (?, ?, ?, ?, ?)`
        )
        .bind(provider, claims.sub, byEmail.id, email, now)
        .run();
      return byEmail.id;
    }
  }
  const userId = crypto.randomUUID();
  await env.DB
    .prepare(
      `INSERT INTO users (id, email, display_name, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?)`
    )
    .bind(userId, email, displayName || null, now, now)
    .run();
  await env.DB
    .prepare(
      `INSERT INTO user_identities (provider, subject, user_id, email, created_at)
       VALUES (?, ?, ?, ?, ?)`
    )
    .bind(provider, claims.sub, userId, email, now)
    .run();
  return userId;
}

function cleanDisplayName(value) {
  if (typeof value !== "string") return null;
  const trimmed = value.trim().slice(0, 80);
  return trimmed || null;
}

async function readAuthBody(request) {
  const result = await readBody(request, AUTH_MAX_BODY_BYTES);
  if (result.tooLarge) return { response: error("payload_too_large", 413) };
  if (result.invalid || !result.body || typeof result.body !== "object") {
    return { response: error("invalid_json", 400) };
  }
  return { body: result.body };
}

async function handleAuthApple(request, env, now) {
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  await ensureAuthTables(env);
  const claims = await verifyJwt(body.identityToken, {
    jwksUrl: env.APPLE_JWKS_URL || APPLE_JWKS_URL,
    issuers: [APPLE_ISSUER],
    audiences: [env.APPLE_AUDIENCE || APPLE_AUDIENCE],
    now,
  });
  if (!claims) return error("invalid_apple_token", 401);
  const userId = await findOrCreateProviderUser(
    env, "apple", claims, cleanDisplayName(body.displayName), now
  );
  return authSuccess(env, userId, body.device, now);
}

async function handleAuthGoogle(request, env, now) {
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  const audiences = String(env.GOOGLE_CLIENT_IDS || "")
    .split(",").map((s) => s.trim()).filter(Boolean)
    .filter((s) => !s.startsWith("TODO"));
  if (audiences.length === 0) return error("google_not_configured", 503);
  await ensureAuthTables(env);
  const claims = await verifyJwt(body.idToken, {
    jwksUrl: env.GOOGLE_JWKS_URL || GOOGLE_JWKS_URL,
    issuers: GOOGLE_ISSUERS,
    audiences,
    now,
  });
  if (!claims) return error("invalid_google_token", 401);
  const userId = await findOrCreateProviderUser(
    env, "google", claims, cleanDisplayName(body.displayName || claims.name), now
  );
  return authSuccess(env, userId, body.device, now);
}

function validCredentials(body) {
  const email =
    typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
  const password = typeof body.password === "string" ? body.password : "";
  if (!EMAIL_RE.test(email) || email.length > 254) return null;
  if (password.length < 8 || password.length > 200) return null;
  return { email, password };
}

async function handleEmailRegister(request, env, now) {
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  const creds = validCredentials(body);
  if (!creds) return error("invalid_email_or_password", 400);
  await ensureAuthTables(env);
  const existing = await env.DB
    .prepare("SELECT id FROM users WHERE email = ?")
    .bind(creds.email)
    .first();
  if (existing) return error("email_already_registered", 409);
  const saltBytes = crypto.getRandomValues(new Uint8Array(16));
  const passwordHash = await hashPassword(creds.password, saltBytes, PBKDF2_ITERATIONS);
  const userId = crypto.randomUUID();
  await env.DB
    .prepare(
      `INSERT INTO users
         (id, email, display_name, password_hash, password_salt,
          password_iterations, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`
    )
    .bind(
      userId, creds.email, cleanDisplayName(body.displayName),
      passwordHash, base64UrlEncode(saltBytes), PBKDF2_ITERATIONS, now, now
    )
    .run();
  return authSuccess(env, userId, body.device, now);
}

async function handleEmailLogin(request, env, now) {
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  const creds = validCredentials(body);
  if (!creds) return error("invalid_credentials", 401);
  await ensureAuthTables(env);
  const user = await env.DB
    .prepare(
      `SELECT id, password_hash, password_salt, password_iterations
         FROM users WHERE email = ?`
    )
    .bind(creds.email)
    .first();
  // Always run PBKDF2 so unknown emails cost the same as wrong passwords.
  const saltBytes = user && user.password_salt
    ? base64UrlDecode(user.password_salt)
    : new Uint8Array(16);
  const iterations =
    user && user.password_iterations ? user.password_iterations : PBKDF2_ITERATIONS;
  const candidate = await hashPassword(creds.password, saltBytes, iterations);
  if (!user || !user.password_hash || !timingSafeEqual(candidate, user.password_hash)) {
    return error("invalid_credentials", 401);
  }
  return authSuccess(env, user.id, body.device, now);
}

async function handleAuthMe(request, env, now) {
  const userId = await sessionUserId(request, env, now);
  if (!userId) return error("unauthorized", 401);
  const user = await publicUser(env, userId);
  if (!user) return error("unauthorized", 401);
  return json({ ok: true, user });
}

async function handleLinkDevice(request, env, now) {
  const userId = await sessionUserId(request, env, now);
  if (!userId) return error("unauthorized", 401);
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  if (!(await linkDevice(env, userId, body.device, now))) {
    return error("invalid_device", 400);
  }
  return json({ ok: true, user: await publicUser(env, userId) });
}

async function handleAuthLogout(request, env, now) {
  const header = request.headers.get("authorization") || "";
  const match = /^Bearer\s+(.+)$/i.exec(header.trim());
  if (match) {
    await ensureAuthTables(env);
    await env.DB
      .prepare("DELETE FROM sessions WHERE token_hash = ?")
      .bind(await sessionTokenHash(env, match[1].trim()))
      .run();
  }
  return json({ ok: true });
}

/** Apple requires in-app account deletion. Removes the account, its
 *  sessions/identities/device links, and the linked devices' votes,
 *  guesses and heartbeats. Past reveal tallies (already public, aggregate)
 *  are not rewritten. */
async function handleDeleteAccount(request, env, now) {
  const userId = await sessionUserId(request, env, now);
  if (!userId) return error("unauthorized", 401);
  const { results: devices } = await env.DB
    .prepare("SELECT device_hash FROM user_devices WHERE user_id = ?")
    .bind(userId)
    .all();
  for (const { device_hash } of devices) {
    await env.DB.prepare("DELETE FROM votes WHERE device_hash = ?").bind(device_hash).run();
    await env.DB.prepare("DELETE FROM guesses WHERE device_hash = ?").bind(device_hash).run();
    await env.DB.prepare("DELETE FROM heartbeats WHERE device_hash = ?").bind(device_hash).run();
  }
  await env.DB.prepare("DELETE FROM user_devices WHERE user_id = ?").bind(userId).run();
  await env.DB.prepare("DELETE FROM sessions WHERE user_id = ?").bind(userId).run();
  await env.DB.prepare("DELETE FROM user_identities WHERE user_id = ?").bind(userId).run();
  await env.DB.prepare("DELETE FROM users WHERE id = ?").bind(userId).run();
  return json({ ok: true, deleted: true });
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
    if (request.method === "GET" && path === "/auth/me") {
      return await handleAuthMe(request, env, now);
    }
    if (request.method === "DELETE" && path === "/auth/me") {
      const ip = await ipHash(env, request);
      if (rateLimited("auth:" + ip, now, AUTH_RATE_LIMIT_PER_MINUTE)) {
        return error("rate_limited", 429);
      }
      return await handleDeleteAccount(request, env, now);
    }
    if (request.method === "POST") {
      const ip = await ipHash(env, request);
      if (path.startsWith("/auth/")) {
        // Stricter bucket for credential endpoints.
        if (rateLimited("auth:" + ip, now, AUTH_RATE_LIMIT_PER_MINUTE)) {
          return error("rate_limited", 429);
        }
        if (path === "/auth/apple") return await handleAuthApple(request, env, now);
        if (path === "/auth/google") return await handleAuthGoogle(request, env, now);
        if (path === "/auth/email/register") return await handleEmailRegister(request, env, now);
        if (path === "/auth/email/login") return await handleEmailLogin(request, env, now);
        if (path === "/auth/link-device") return await handleLinkDevice(request, env, now);
        if (path === "/auth/logout") return await handleAuthLogout(request, env, now);
        if (path === "/auth/delete") return await handleDeleteAccount(request, env, now);
        return error("not_found", 404);
      }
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
    try {
      await ensureAuthTables(env);
      await env.DB
        .prepare("DELETE FROM sessions WHERE expires_at < ?")
        .bind(now)
        .run();
    } catch (_) {}
  },
};
