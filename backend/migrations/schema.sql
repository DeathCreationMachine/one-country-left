-- One Country Left — D1 schema.
-- Apply locally:  npx wrangler d1 execute one-country-left --local  --file=migrations/schema.sql
-- Apply remote:   npx wrangler d1 execute one-country-left --remote --file=migrations/schema.sql
--
-- Privacy: device_hash / ip_hash are salted SHA-256 hashes. Raw device ids
-- and raw IP addresses are never stored. voter_country is the ISO country
-- Cloudflare geolocates from the request IP (coarse, country-level only).

CREATE TABLE IF NOT EXISTS votes (
  day           INTEGER NOT NULL,
  device_hash   TEXT    NOT NULL,
  country       TEXT    NOT NULL,  -- country being voted OUT
  voter_country TEXT,              -- ISO code of voter origin, or '??'
  ip_hash       TEXT,              -- salted hash, for the per-IP device cap
  created_at    INTEGER NOT NULL,  -- first cast (ms epoch), kept on change
  updated_at    INTEGER NOT NULL,  -- last change (ms epoch)
  PRIMARY KEY (day, device_hash)
);
CREATE INDEX IF NOT EXISTS idx_votes_day_country ON votes (day, country);
CREATE INDEX IF NOT EXISTS idx_votes_day_ip      ON votes (day, ip_hash);

CREATE TABLE IF NOT EXISTS guesses (
  day         INTEGER NOT NULL,
  device_hash TEXT    NOT NULL,
  country     TEXT    NOT NULL,
  created_at  INTEGER NOT NULL,
  updated_at  INTEGER NOT NULL,
  PRIMARY KEY (day, device_hash)
);
CREATE INDEX IF NOT EXISTS idx_guesses_day_country ON guesses (day, country);

CREATE TABLE IF NOT EXISTS reveals (
  day                   INTEGER PRIMARY KEY,
  eliminated            TEXT,              -- NULL = zero-vote day, nobody out
  top_five              TEXT NOT NULL,     -- JSON [{country, votes}, ...]
  total_votes           INTEGER NOT NULL,
  guess_correct_percent INTEGER NOT NULL,  -- 0..100, 0 if nobody guessed
  created_at            INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS feed (
  id             INTEGER PRIMARY KEY AUTOINCREMENT,
  day            INTEGER NOT NULL,
  from_country   TEXT    NOT NULL,  -- voter origin ISO code, or '??'
  target_country TEXT    NOT NULL,
  created_at     INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_feed_created ON feed (created_at DESC);

CREATE TABLE IF NOT EXISTS heartbeats (
  device_hash TEXT PRIMARY KEY,
  last_seen   INTEGER NOT NULL  -- ms epoch
);
CREATE INDEX IF NOT EXISTS idx_heartbeats_seen ON heartbeats (last_seen);
-- One Country Left — optional accounts (Apple / Google / email).
-- Apply remote: npx wrangler d1 execute one-country-left --remote --file=migrations/0002_accounts.sql
-- The worker also creates these lazily (CREATE TABLE IF NOT EXISTS), so
-- deploying code before this migration is safe; run it anyway for clarity.
--
-- Privacy: passwords are PBKDF2-HMAC-SHA256 hashes with per-user salts.
-- Session tokens are stored only as salted SHA-256 hashes. Device links
-- use the same salted device_hash as votes/guesses; raw ids never stored.

CREATE TABLE IF NOT EXISTS users (
  id                  TEXT PRIMARY KEY,
  email               TEXT,
  display_name        TEXT,
  password_hash       TEXT,    -- email accounts only
  password_salt       TEXT,
  password_iterations INTEGER,
  created_at          INTEGER NOT NULL,
  updated_at          INTEGER NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email
  ON users (email) WHERE email IS NOT NULL;

CREATE TABLE IF NOT EXISTS user_identities (
  provider   TEXT NOT NULL,    -- 'apple' | 'google'
  subject    TEXT NOT NULL,    -- provider's stable user id (sub claim)
  user_id    TEXT NOT NULL,
  email      TEXT,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (provider, subject)
);
CREATE INDEX IF NOT EXISTS idx_identities_user ON user_identities (user_id);

CREATE TABLE IF NOT EXISTS sessions (
  token_hash  TEXT PRIMARY KEY, -- salted SHA-256 of the bearer token
  user_id     TEXT NOT NULL,
  device_hash TEXT,
  created_at  INTEGER NOT NULL,
  expires_at  INTEGER NOT NULL,
  last_seen   INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions (user_id);

CREATE TABLE IF NOT EXISTS user_devices (
  device_hash TEXT PRIMARY KEY,
  user_id     TEXT NOT NULL,
  linked_at   INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_user_devices_user ON user_devices (user_id);
