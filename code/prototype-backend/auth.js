const crypto = require('crypto');
const { OAuth2Client } = require('google-auth-library');
const db = require('./db');

// The OAuth client the app signs in with. This is the *web* client (type 3 in
// google-services.json) — both Flutter Web and Android ask Google to mint the
// ID token for this audience, so it is the only audience we accept. Override
// with GOOGLE_CLIENT_IDS (comma-separated) if you add an iOS/other client.
const DEFAULT_CLIENT_ID =
  '816885099598-3r8gngraicf0s2b4ema91grjvlf25b23.apps.googleusercontent.com';

const GOOGLE_CLIENT_IDS = (process.env.GOOGLE_CLIENT_IDS || DEFAULT_CLIENT_ID)
  .split(',')
  .map((s) => s.trim())
  .filter(Boolean);

const ALLOWED_EMAIL_DOMAIN = '@thapar.edu';
const ALLOWED_HOSTED_DOMAIN = 'thapar.edu';
const SESSION_TTL_MS = 30 * 24 * 60 * 60 * 1000; // 30 days

// ESCAPE HATCH, OFF BY DEFAULT. With ALLOW_INSECURE_LOGIN=1 the login endpoint
// also accepts a bare email with no proof of ownership, so you can exercise the
// booking flow before Google sign-in is wired up on a new platform. Anyone who
// can reach the server can then log in as any student. Never set this on a
// server students can reach.
const ALLOW_INSECURE_LOGIN = process.env.ALLOW_INSECURE_LOGIN === '1';

const googleClient = new OAuth2Client();

class AuthError extends Error {
  constructor(message, status = 401) {
    super(message);
    this.status = status;
  }
}

/// Shared claim checks, applied to whichever kind of token Google gave us.
/// `emailVerified` arrives as a real boolean from an ID token but as the string
/// "true" from the tokeninfo endpoint, so both spellings are accepted.
function trustedIdentity({ email, emailVerified, name, sub, hd }) {
  const address = (email || '').toLowerCase();

  if (!address) {
    throw new AuthError('That Google account did not share an email address');
  }
  if (emailVerified !== true && emailVerified !== 'true') {
    throw new AuthError('That Google account has an unverified email address');
  }
  if (!address.endsWith(ALLOWED_EMAIL_DOMAIN)) {
    throw new AuthError('Only @thapar.edu accounts can sign in', 403);
  }
  // Workspace accounts carry the hosted domain. A consumer Gmail account can
  // never hold a @thapar.edu address, so the check above is already sound —
  // this catches a misconfigured tenant and is logged rather than enforced.
  if (hd && hd !== ALLOWED_HOSTED_DOMAIN) {
    console.warn(`[auth] ${address} has unexpected hd claim: ${hd}`);
  }

  return {
    email: address,
    name: name || address.split('@')[0],
    googleSub: sub,
  };
}

/// Verifies a Google ID token. This is the strongest of the two paths: the
/// signature is checked against Google's published certs offline, along with
/// the issuer, the expiry, and that the token was minted for *our* client —
/// that last check is what stops someone presenting a token they obtained from
/// some other app. Android and iOS return this kind of token.
async function verifyGoogleIdToken(idToken) {
  if (!idToken || typeof idToken !== 'string') {
    throw new AuthError('A Google ID token is required to sign in', 400);
  }

  let ticket;
  try {
    ticket = await googleClient.verifyIdToken({
      idToken,
      audience: GOOGLE_CLIENT_IDS,
    });
  } catch (err) {
    // Deliberately vague to the client; the detail goes to the server log.
    console.warn('[auth] ID token rejected:', err.message);
    throw new AuthError('Google sign-in could not be verified');
  }

  const payload = ticket.getPayload() || {};

  return trustedIdentity({
    email: payload.email,
    emailVerified: payload.email_verified,
    name: payload.name,
    sub: payload.sub,
    hd: payload.hd,
  });
}

/// Verifies a Google *access* token by asking Google about it.
///
/// Flutter Web's google_sign_in uses Google Identity Services, whose signIn()
/// returns an access token and no ID token (response_type=token), so the web
/// client has nothing else to offer. An access token is opaque, so it has to be
/// checked with Google over the network rather than cryptographically.
///
/// Checking `aud` is what makes this safe: without it, an access token that a
/// user granted to some completely unrelated app could be replayed here to log
/// in as them. We only accept tokens Google issued to our own client.
async function verifyGoogleAccessToken(accessToken) {
  if (!accessToken || typeof accessToken !== 'string') {
    throw new AuthError('A Google access token is required to sign in', 400);
  }

  let info;
  try {
    const response = await fetch(
      `https://oauth2.googleapis.com/tokeninfo?access_token=${encodeURIComponent(accessToken)}`,
      { signal: AbortSignal.timeout(10_000) }
    );
    if (!response.ok) {
      throw new Error(`tokeninfo responded ${response.status}`);
    }
    info = await response.json();
  } catch (err) {
    console.warn('[auth] access token rejected:', err.message);
    throw new AuthError('Google sign-in could not be verified');
  }

  if (!GOOGLE_CLIENT_IDS.includes(info.aud)) {
    console.warn(`[auth] access token was issued to another client: ${info.aud}`);
    throw new AuthError('Google sign-in could not be verified');
  }

  return trustedIdentity({
    email: info.email,
    emailVerified: info.email_verified,
    name: info.name,
    sub: info.sub,
  });
}

/// Resolves the identity for a login request from whichever proof the platform
/// could supply — an ID token (mobile) or an access token (web). With
/// ALLOW_INSECURE_LOGIN it falls back to trusting a bare email.
async function identifyLogin(body = {}) {
  const idToken = body.id_token || body.idToken;
  const accessToken = body.access_token || body.accessToken;

  if (idToken) return verifyGoogleIdToken(idToken);
  if (accessToken) return verifyGoogleAccessToken(accessToken);

  if (ALLOW_INSECURE_LOGIN) {
    const email = (body.email || '').toLowerCase();
    if (!email.endsWith(ALLOWED_EMAIL_DOMAIN)) {
      throw new AuthError('Only @thapar.edu accounts can sign in', 403);
    }
    console.warn(`[auth] INSECURE LOGIN: trusting unverified email ${email}`);
    return { email, name: body.name || email.split('@')[0], googleSub: null };
  }

  throw new AuthError('A Google sign-in token is required', 400);
}

// --- Students ---

/// One student row per email, so signing in twice does not fork a student's
/// booking history across two ids.
const getOrCreateStudent = db.transaction((email, name) => {
  const existing = db
    .prepare('SELECT * FROM students WHERE lower(email) = ?')
    .get(email);

  if (existing) {
    // Keep the display name fresh if Google's changed.
    if (name && name !== existing.name) {
      db.prepare('UPDATE students SET name = ? WHERE id = ?').run(name, existing.id);
      return { ...existing, name };
    }
    return existing;
  }

  const id = crypto.randomUUID();
  db.prepare('INSERT INTO students (id, name, email) VALUES (?, ?, ?)').run(id, name, email);
  return { id, name, email };
});

// --- Sessions ---

// Only the hash is stored, so a leaked database file does not hand out live
// sessions — the same reason you never store a password in plaintext.
function hashToken(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
}

function createSession(studentId) {
  const token = crypto.randomBytes(32).toString('hex');
  const now = Date.now();

  db.prepare(
    `INSERT INTO sessions (token_hash, student_id, created_at, expires_at)
     VALUES (?, ?, ?, ?)`
  ).run(hashToken(token), studentId, now, now + SESSION_TTL_MS);

  return token;
}

function destroySession(token) {
  db.prepare('DELETE FROM sessions WHERE token_hash = ?').run(hashToken(token));
}

function bearerToken(req) {
  const match = /^Bearer\s+(\S+)$/i.exec((req.get('authorization') || '').trim());
  return match ? match[1] : null;
}

function studentFromRequest(req) {
  const token = bearerToken(req);
  if (!token) return null;

  return (
    db
      .prepare(
        `SELECT s.* FROM sessions se
         JOIN students s ON s.id = se.student_id
         WHERE se.token_hash = ? AND se.expires_at > ?`
      )
      .get(hashToken(token), Date.now()) || null
  );
}

/// Express middleware: attaches req.student or rejects with 401.
function requireStudent(req, res, next) {
  const student = studentFromRequest(req);
  if (!student) {
    return res.status(401).json({ error: 'Please sign in again to continue' });
  }
  req.student = student;
  next();
}

function pruneExpiredSessions() {
  const { changes } = db.prepare('DELETE FROM sessions WHERE expires_at <= ?').run(Date.now());
  if (changes > 0) console.log(`[auth] pruned ${changes} expired session(s)`);
}

module.exports = {
  AuthError,
  ALLOW_INSECURE_LOGIN,
  GOOGLE_CLIENT_IDS,
  identifyLogin,
  verifyGoogleIdToken,
  verifyGoogleAccessToken,
  getOrCreateStudent,
  createSession,
  destroySession,
  bearerToken,
  requireStudent,
  pruneExpiredSessions,
};
