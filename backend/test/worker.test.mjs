// Local tests for the worker. No Cloudflare account needed: the D1 binding
// is shimmed over node:sqlite running the real migrations/schema.sql, and
// time is injected through the ALLOW_TEST_CLOCK-gated x-test-now header.
// Run from backend/:  npm test
import { test } from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { handleRequest } from "../src/index.js";
import { generateKeyPairSync, createSign } from "node:crypto";

const here = dirname(fileURLToPath(import.meta.url));
const SCHEMA = readFileSync(join(here, "..", "migrations", "schema.sql"), "utf8");

/** Minimal D1-shaped shim: prepare().bind().first()/all()/run(). */
class D1Shim {
  constructor() {
    this.db = new DatabaseSync(":memory:");
    this.db.exec(SCHEMA);
  }
  prepare(sql) {
    const stmt = this.db.prepare(sql);
    const wrap = (args) => ({
      first: async () => stmt.get(...args) ?? null,
      all: async () => ({ results: stmt.all(...args) }),
      run: async () => {
        const info = stmt.run(...args);
        return { success: true, meta: { changes: Number(info.changes) } };
      },
    });
    return { ...wrap([]), bind: (...args) => wrap(args) };
  }
}

const SEASON_START = "2026-12-20";
const DAY = 86400000;
const T0 = Date.parse(SEASON_START + "T12:00:00Z"); // Day 1, midday UTC

function makeEnv() {
  return {
    DB: new D1Shim(),
    SEASON_START,
    DEVICE_SALT: "test-salt",
    ALLOW_TEST_CLOCK: "1",
    IP_DEVICE_CAP: "20",
    GOOGLE_CLIENT_IDS: "test-ios-client,test-web-client",
  };
}

let uuidCounter = 0;
function device() {
  uuidCounter += 1;
  return `00000000-0000-4000-8000-${String(uuidCounter).padStart(12, "0")}`;
}

async function call(env, method, path, { body, now = T0, ip = "203.0.113.1", cfCountry, token } = {}) {
  const req = new Request("https://api.test" + path, {
    method,
    headers: {
      "content-type": "application/json",
      "x-test-now": String(now),
      "cf-connecting-ip": ip,
      ...(token ? { authorization: "Bearer " + token } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  if (cfCountry) Object.defineProperty(req, "cf", { value: { country: cfCountry } });
  const res = await handleRequest(req, env);
  return { status: res.status, json: await res.json() };
}

test("health + fresh Day 1 state: 196 alive, no reveal yet", async () => {
  const env = makeEnv();
  const health = await call(env, "GET", "/health");
  assert.equal(health.status, 200);
  assert.equal(health.json.ok, true);

  const dev = device();
  const state = await call(env, "GET", `/state?device=${dev}`);
  assert.equal(state.json.day, 1);
  assert.equal(state.json.countriesLeft, 196);
  assert.deepEqual(state.json.eliminated, []);
  assert.equal(state.json.votesToday, 0);
  assert.equal(state.json.yesterday, null);
  assert.equal(state.json.myVote, null);
  assert.equal(state.json.votingOpen, true);
  assert.equal(state.json.winner, null);
  assert.equal(state.json.revealAt, "2026-12-21T00:00:00.000Z");
});

test("vote/guess flow, change of vote, reveal with tie-break + guess %", async () => {
  const env = makeEnv();
  const [a, b, c, d] = [device(), device(), device(), device()];

  // Day 1 votes (staggered times matter for the tie-break):
  // A->US (t+0), B->US (t+1s), C->FR (t+2s), D->US then changes to FR (t+4s)
  // Final tally: US 2, FR 2. Tie -> earliest first vote wins: US (t+0 < t+2s).
  let r = await call(env, "POST", "/vote", { body: { device: a, country: "US" }, now: T0, ip: "198.51.100.1", cfCountry: "SA" });
  assert.equal(r.status, 200);
  assert.equal(r.json.votesToday, 1);
  await call(env, "POST", "/vote", { body: { device: b, country: "US" }, now: T0 + 1000, ip: "198.51.100.2", cfCountry: "US" });
  await call(env, "POST", "/vote", { body: { device: c, country: "FR" }, now: T0 + 2000, ip: "198.51.100.3", cfCountry: "GB" });
  await call(env, "POST", "/vote", { body: { device: d, country: "US" }, now: T0 + 3000, ip: "198.51.100.4", cfCountry: "FR" });
  r = await call(env, "POST", "/vote", { body: { device: d, country: "FR" }, now: T0 + 4000, ip: "198.51.100.4", cfCountry: "FR" });
  assert.equal(r.json.myVote, "FR");
  assert.equal(r.json.votesToday, 4, "changing a vote must not double-count");

  // Duplicate re-vote from same device: still 4.
  r = await call(env, "POST", "/vote", { body: { device: a, country: "US" }, now: T0 + 5000, ip: "198.51.100.1", cfCountry: "SA" });
  assert.equal(r.json.votesToday, 4);

  // Guesses: A and C call US, B calls FR -> 2/3 = 67% correct.
  await call(env, "POST", "/guess", { body: { device: a, country: "US" }, now: T0 + 6000 });
  await call(env, "POST", "/guess", { body: { device: b, country: "FR" }, now: T0 + 6000 });
  await call(env, "POST", "/guess", { body: { device: c, country: "US" }, now: T0 + 6000 });

  // Feed shows voter origins, newest first.
  let state = await call(env, "GET", `/state?device=${a}`, { now: T0 + 7000 });
  assert.equal(state.json.myVote, "US");
  assert.equal(state.json.myGuess, "US");
  assert.equal(state.json.feed[0].from, "SA");
  // Vote targets are secret until reveal: never sent in the feed.
  assert.ok(state.json.feed.every((f) => !("target" in f)));

  // Raw device id / IP must never be stored — only 64-char hashes.
  const rows = env.DB.db.prepare("SELECT device_hash, ip_hash FROM votes").all();
  for (const row of rows) {
    assert.match(row.device_hash, /^[0-9a-f]{64}$/);
    assert.match(row.ip_hash, /^[0-9a-f]{64}$/);
    assert.ok(![a, b, c, d].includes(row.device_hash));
  }

  // Advance to Day 2: lazy reveal on /state.
  state = await call(env, "GET", `/state?device=${a}`, { now: T0 + DAY });
  assert.equal(state.json.day, 2);
  assert.equal(state.json.countriesLeft, 195);
  assert.deepEqual(state.json.eliminated, [{ day: 1, country: "US" }]);
  assert.equal(state.json.yesterday.eliminated, "US");
  assert.equal(state.json.yesterday.totalVotes, 4);
  assert.equal(state.json.yesterday.guessCorrectPercent, 67);
  assert.deepEqual(state.json.yesterday.topFive, [
    { country: "US", votes: 2 },
    { country: "FR", votes: 2 },
  ]);
  assert.equal(state.json.myVote, null, "new day, no vote yet");
  assert.equal(state.json.votesToday, 0);

  // Reveal is idempotent: asking again changes nothing.
  const again = await call(env, "GET", `/state?device=${a}`, { now: T0 + DAY + 60000 });
  assert.equal(again.json.history.length, 1);

  // Voting for the eliminated country is rejected; guessing it too.
  r = await call(env, "POST", "/vote", { body: { device: a, country: "US" }, now: T0 + DAY });
  assert.equal(r.status, 422);
  assert.equal(r.json.error, "country_eliminated");
  r = await call(env, "POST", "/guess", { body: { device: a, country: "US" }, now: T0 + DAY });
  assert.equal(r.status, 422);
});

test("validation: bad device, bad country, oversized payload, unknown route", async () => {
  const env = makeEnv();
  let r = await call(env, "POST", "/vote", { body: { device: "not-a-uuid", country: "US" } });
  assert.equal(r.status, 400);
  assert.equal(r.json.error, "invalid_device");

  r = await call(env, "POST", "/vote", { body: { device: device(), country: "XX" } });
  assert.equal(r.status, 400);
  assert.equal(r.json.error, "invalid_country");

  r = await call(env, "POST", "/vote", {
    body: { device: device(), country: "US", pad: "x".repeat(3000) },
  });
  assert.equal(r.status, 413);

  r = await call(env, "GET", "/nope");
  assert.equal(r.status, 404);
});

test("zero-vote day eliminates nobody and the season extends", async () => {
  const env = makeEnv();
  const dev = device();
  // Nobody votes on Day 1. Day 2 state must show a null elimination.
  const state = await call(env, "GET", `/state?device=${dev}`, { now: T0 + DAY });
  assert.equal(state.json.day, 2);
  assert.equal(state.json.countriesLeft, 196);
  assert.deepEqual(state.json.eliminated, []);
  assert.equal(state.json.yesterday.eliminated, null);
  assert.equal(state.json.yesterday.totalVotes, 0);
  assert.deepEqual(state.json.yesterday.topFive, []);

  // And Day 2 voting still works for everyone.
  const r = await call(env, "POST", "/vote", {
    body: { device: dev, country: "GB" },
    now: T0 + DAY,
    cfCountry: "SA",
  });
  assert.equal(r.status, 200);
});

test("heartbeats drive onlineNow with a 120s window", async () => {
  const env = makeEnv();
  const [a, b] = [device(), device()];
  await call(env, "POST", "/heartbeat", { body: { device: a }, now: T0 });
  let r = await call(env, "POST", "/heartbeat", { body: { device: b }, now: T0 + 30000 });
  assert.equal(r.json.onlineNow, 2);

  // 3 minutes later both have gone stale.
  const state = await call(env, "GET", `/state?device=${a}`, { now: T0 + 180000 });
  assert.equal(state.json.onlineNow, 0);
});

test("per-IP device cap blocks the 21st distinct device, not vote changes", async () => {
  const env = makeEnv();
  const ip = "192.0.2.55";
  const devices = [];
  for (let i = 0; i < 20; i++) {
    const dev = device();
    devices.push(dev);
    const r = await call(env, "POST", "/vote", {
      body: { device: dev, country: "US" },
      now: T0 + i * 1000,
      ip,
    });
    assert.equal(r.status, 200, `device ${i + 1} should be allowed`);
  }
  const blocked = await call(env, "POST", "/vote", {
    body: { device: device(), country: "US" },
    now: T0 + 21000,
    ip,
  });
  assert.equal(blocked.status, 429);
  assert.equal(blocked.json.error, "ip_device_cap");

  // An existing device on that IP can still change its vote.
  const change = await call(env, "POST", "/vote", {
    body: { device: devices[0], country: "FR" },
    now: T0 + 22000,
    ip,
  });
  assert.equal(change.status, 200);

  // A different IP is unaffected.
  const other = await call(env, "POST", "/vote", {
    body: { device: device(), country: "US" },
    now: T0 + 23000,
    ip: "192.0.2.56",
  });
  assert.equal(other.status, 200);
});

test("multi-day catch-up: missed days reveal in order, one elimination each", async () => {
  const env = makeEnv();
  const dev = device();
  // Day 1: GB out. Then app closed for 2 days (zero votes). Day 4 state
  // must contain reveals for days 1..3, only GB eliminated.
  await call(env, "POST", "/vote", { body: { device: dev, country: "GB" }, now: T0, cfCountry: "SA" });
  const state = await call(env, "GET", `/state?device=${dev}`, { now: T0 + 3 * DAY });
  assert.equal(state.json.day, 4);
  assert.equal(state.json.history.length, 3);
  assert.deepEqual(
    state.json.history.map((h) => h.eliminated),
    ["GB", null, null]
  );
  assert.equal(state.json.countriesLeft, 195);
});


// ------------------------------------------------------------- accounts ---

function makeJwtSigner(kid) {
  const { publicKey, privateKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
  const jwk = publicKey.export({ format: "jwk" });
  jwk.kid = kid;
  jwk.alg = "RS256";
  jwk.use = "sig";
  const b64 = (obj) =>
    Buffer.from(JSON.stringify(obj)).toString("base64url");
  return {
    jwk,
    sign(claims) {
      const input = b64({ alg: "RS256", kid, typ: "JWT" }) + "." + b64(claims);
      const signature = createSign("RSA-SHA256").update(input).sign(privateKey);
      return input + "." + signature.toString("base64url");
    },
  };
}

function stubJwks(map) {
  const original = globalThis.fetch;
  globalThis.fetch = async (url) => {
    const keys = map[String(url)];
    if (!keys) throw new Error("unexpected fetch " + url);
    return new Response(JSON.stringify({ keys }), {
      headers: { "content-type": "application/json" },
    });
  };
  return () => { globalThis.fetch = original; };
}

test("email account: register, login, me, link device, guest still works", async () => {
  const env = makeEnv();
  const dev = device();
  const ip = "198.51.100.90";

  // Guest vote first: no account needed, unchanged.
  let r = await call(env, "POST", "/vote", { body: { device: dev, country: "US" }, ip });
  assert.equal(r.status, 200);

  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "Player@Example.com", password: "correct horse", device: dev }, ip,
  });
  assert.equal(r.status, 200);
  assert.ok(r.json.token.length >= 32);
  assert.equal(r.json.user.email, "player@example.com");
  assert.deepEqual(r.json.user.providers, ["email"]);
  assert.equal(r.json.user.linkedDevices, 1, "device linked on register");
  const token = r.json.token;

  // Password stored only as PBKDF2 hash + salt; session only as hash.
  const userRow = env.DB.db.prepare("SELECT * FROM users").get();
  assert.ok(!JSON.stringify(userRow).includes("correct horse"));
  assert.ok(userRow.password_salt && userRow.password_iterations >= 100000);
  const sessionRow = env.DB.db.prepare("SELECT * FROM sessions").get();
  assert.match(sessionRow.token_hash, /^[0-9a-f]{64}$/);
  assert.notEqual(sessionRow.token_hash, token);

  // Duplicate email + weak password + wrong password.
  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "player@example.com", password: "another password" }, ip,
  });
  assert.equal(r.status, 409);
  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "new@example.com", password: "short" }, ip,
  });
  assert.equal(r.status, 400);
  r = await call(env, "POST", "/auth/email/login", {
    body: { email: "player@example.com", password: "wrong password" }, ip,
  });
  assert.equal(r.status, 401);
  r = await call(env, "POST", "/auth/email/login", {
    body: { email: "nobody@example.com", password: "whatever123" }, ip,
  });
  assert.equal(r.status, 401);

  r = await call(env, "POST", "/auth/email/login", {
    body: { email: "player@example.com", password: "correct horse" }, ip,
  });
  assert.equal(r.status, 200);

  r = await call(env, "GET", "/auth/me", { token, ip });
  assert.equal(r.status, 200);
  assert.equal(r.json.user.email, "player@example.com");
  r = await call(env, "GET", "/auth/me", { ip });
  assert.equal(r.status, 401);

  // Link a second device (new phone), then logout kills the session.
  const dev2 = device();
  r = await call(env, "POST", "/auth/link-device", { body: { device: dev2 }, token, ip });
  assert.equal(r.status, 200);
  assert.equal(r.json.user.linkedDevices, 2);
  r = await call(env, "POST", "/auth/logout", { body: {}, token, ip });
  assert.equal(r.status, 200);
  r = await call(env, "GET", "/auth/me", { token, ip });
  assert.equal(r.status, 401);
});

test("apple + google sign-in verify JWTs, reject bad audience", async () => {
  const env = makeEnv();
  const apple = makeJwtSigner("apple-test-kid");
  const google = makeJwtSigner("google-test-kid");
  const restore = stubJwks({
    "https://appleid.apple.com/auth/keys": [apple.jwk],
    "https://www.googleapis.com/oauth2/v3/certs": [google.jwk],
  });
  const ip = "198.51.100.91";
  const exp = Math.floor(T0 / 1000) + 600;
  try {
    const dev = device();
    const appleToken = apple.sign({
      iss: "https://appleid.apple.com",
      aud: "com.abdulrahman.onecountryleft",
      sub: "apple-subject-1",
      email: "relay@privaterelay.appleid.com",
      email_verified: "true",
      exp,
    });
    let r = await call(env, "POST", "/auth/apple", {
      body: { identityToken: appleToken, device: dev, displayName: "Abdul" }, ip,
    });
    assert.equal(r.status, 200);
    assert.deepEqual(r.json.user.providers, ["apple"]);
    assert.equal(r.json.user.displayName, "Abdul");
    assert.equal(r.json.user.linkedDevices, 1);
    const appleUserId = r.json.user.id;

    // Signing in again returns the same account, not a duplicate.
    r = await call(env, "POST", "/auth/apple", {
      body: { identityToken: appleToken, device: dev }, ip,
    });
    assert.equal(r.json.user.id, appleUserId);

    // Wrong audience is rejected.
    const badAud = apple.sign({
      iss: "https://appleid.apple.com", aud: "com.other.app",
      sub: "apple-subject-1", exp,
    });
    r = await call(env, "POST", "/auth/apple", { body: { identityToken: badAud }, ip });
    assert.equal(r.status, 401);

    // Expired token is rejected.
    const expired = apple.sign({
      iss: "https://appleid.apple.com",
      aud: "com.abdulrahman.onecountryleft", sub: "x", exp: exp - 7200,
    });
    r = await call(env, "POST", "/auth/apple", { body: { identityToken: expired }, ip });
    assert.equal(r.status, 401);

    const googleToken = google.sign({
      iss: "https://accounts.google.com",
      aud: "test-ios-client",
      sub: "google-subject-1",
      email: "player@gmail.com",
      email_verified: true,
      name: "Player One",
      exp,
    });
    r = await call(env, "POST", "/auth/google", {
      body: { idToken: googleToken, device: device() }, ip,
    });
    assert.equal(r.status, 200);
    assert.deepEqual(r.json.user.providers, ["google"]);
    assert.equal(r.json.user.displayName, "Player One");
  } finally {
    restore();
  }
});

test("google returns 503 until client IDs are configured", async () => {
  const env = makeEnv();
  env.GOOGLE_CLIENT_IDS = "TODO_FILL_GOOGLE_IOS_CLIENT_ID";
  const r = await call(env, "POST", "/auth/google", {
    body: { idToken: "x.y.z" }, ip: "198.51.100.92",
  });
  assert.equal(r.status, 503);
  assert.equal(r.json.error, "google_not_configured");
});

test("session on a vote links the device; delete account removes data", async () => {
  const env = makeEnv();
  const ip = "198.51.100.93";
  let r = await call(env, "POST", "/auth/email/register", {
    body: { email: "bye@example.com", password: "delete me please" }, ip,
  });
  const token = r.json.token;
  assert.equal(r.json.user.linkedDevices, 0);

  const dev = device();
  r = await call(env, "POST", "/vote", { body: { device: dev, country: "FR" }, token, ip });
  assert.equal(r.status, 200);
  r = await call(env, "GET", "/auth/me", { token, ip });
  assert.equal(r.json.user.linkedDevices, 1, "vote with session links device");

  r = await call(env, "DELETE", "/auth/me", { token, ip });
  assert.equal(r.status, 200);
  assert.equal(r.json.deleted, true);
  r = await call(env, "GET", "/auth/me", { token, ip });
  assert.equal(r.status, 401);
  assert.equal(env.DB.db.prepare("SELECT COUNT(*) AS n FROM users").get().n, 0);
  assert.equal(env.DB.db.prepare("SELECT COUNT(*) AS n FROM votes").get().n, 0);

  // The email is free to register again after deletion.
  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "bye@example.com", password: "delete me please" }, ip,
  });
  assert.equal(r.status, 200);
});

test("auth endpoints are rate limited", async () => {
  const env = makeEnv();
  const ip = "198.51.100.94";
  let last;
  for (let i = 0; i < 16; i++) {
    last = await call(env, "POST", "/auth/email/login", {
      body: { email: "x@example.com", password: "whatever123" }, ip,
    });
  }
  assert.equal(last.status, 429);
  assert.equal(last.json.error, "rate_limited");
});
