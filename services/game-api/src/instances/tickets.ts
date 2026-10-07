/**
 * Tickets into an instance (decisions 0053 and 0054): what the service hands a matched player,
 * and what the instance server checks before letting them in.
 *
 * `base64url(payload).base64url(HMAC-SHA256(secret, payload text))`, the payload JSON naming the
 * account, the name other players see, the party, the instance, and when the ticket was signed and
 * expires. The instance server checks it with the same secret (`InstanceTicket` in the game), so it
 * never needs the player's session and never asks the service whether a ticket is good.
 */

import { createHmac } from 'node:crypto';

/** How long a ticket lasts, in seconds: long enough to connect, short enough to be no use copied. */
export const TICKET_SECONDS = 120;

export interface TicketFields {
  readonly accountId: string;
  readonly username: string;
  /** Which party the player comes in with: their own account id when alone. */
  readonly partyKey: string;
  readonly instanceId: string;
}

/** A ticket for `fields`, signed under `secret`, issued at `now`. */
export function mintTicket(fields: TicketFields, secret: string, now: Date = new Date()): string {
  const issued = Math.floor(now.getTime() / 1000);
  const payload = {
    v: 1,
    acct: fields.accountId,
    name: fields.username,
    party: fields.partyKey,
    inst: fields.instanceId,
    iat: issued,
    exp: issued + TICKET_SECONDS,
  };
  const body = Buffer.from(JSON.stringify(payload)).toString('base64url');
  const signature = createHmac('sha256', secret).update(body).digest('base64url');
  return `${body}.${signature}`;
}
