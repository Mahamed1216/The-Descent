/**
 * Minting and checking the two kinds of token.
 *
 * **Refresh token.** Long lived, held by one device, stored here only as a
 * SHA-256 hash. It is 256 bits from `randomBytes`, so there is nothing to brute
 * force and a password hash would only make every refresh slower for no gain.
 * Rotated on every use: a token that is presented twice is either a bug or a
 * copy, and either way the session is over.
 *
 * **Access token.** Short lived, opaque, and looked up in Redis on every
 * request. Opaque rather than a JWT on purpose. A JWT saves a Redis round trip
 * and cannot be revoked before it expires, and this service needs to be able to
 * end a session now - on suspension, on a rotation conflict, on a player
 * pressing "sign out everywhere". At the scale this is built for, a Redis GET
 * costs a fraction of a millisecond, which is a cheap price for being able to
 * say no.
 *
 * Neither token is ever written to a log. `Log`'s own rule in the Godot client
 * says the same thing, and it applies here with more force.
 */

import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';

/** 32 bytes, base64url. Long enough that guessing is not a threat model. */
export function mintToken(): string {
  return randomBytes(32).toString('base64url');
}

/** What gets stored. Never store the token itself. */
export function hashToken(token: string): string {
  return createHash('sha256').update(token).digest('hex');
}

/**
 * Compares two hashes without leaking where they first differ.
 *
 * The timing signal here is small, because both sides are hex of a fixed length
 * and the lookup is by hash anyway. It is constant time regardless, because
 * arguing about whether a timing side channel is exploitable costs more than
 * using the safe comparison.
 */
export function hashesMatch(left: string, right: string): boolean {
  const a = Buffer.from(left, 'utf8');
  const b = Buffer.from(right, 'utf8');
  if (a.length !== b.length) return false;
  return timingSafeEqual(a, b);
}

/** Where a session lives in Redis. */
export function sessionKey(accessToken: string): string {
  // The token is hashed here too. Redis is not the durable store, but an
  // operator reading a key listing should not come away with live credentials.
  return `session:${hashToken(accessToken)}`;
}
