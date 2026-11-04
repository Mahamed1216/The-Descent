/**
 * Parties and skulls (decision 0056).
 *
 * - A party is formed in the menu by inviting a name; up to three; leaving ends a party of two.
 * - A party goes down together: its members are seated in the same instance, under its key.
 * - A player who kills unprovoked carries a red skull for three games, and one who betrays their
 *   own a purple one for ten. A game counts only after five minutes, and never the game a skull
 *   was earned in. The service keeps both, from what instance servers report.
 */

import { createHmac } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  asDevice,
  giveCharacter,
  registerDevice,
  startHarness,
  truncateAll,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import type { Launcher, LaunchRequest } from '../src/instances/launcher.js';
import type { InstanceSettings } from '../src/config.js';

class FakeLauncher implements Launcher {
  readonly publicHost = '127.0.0.1';
  readonly launched: LaunchRequest[] = [];
  private readonly used = new Set<number>();

  reserve(): number | null {
    for (let port = 17300; port < 17330; port += 1) {
      if (!this.used.has(port)) {
        this.used.add(port);
        return port;
      }
    }
    return null;
  }

  release(port: number): void {
    this.used.delete(port);
  }

  async launch(request: LaunchRequest): Promise<void> {
    this.launched.push(request);
  }

  onEnded(): void {}

  async close(): Promise<void> {}
}

const SECRET = 'a ticket secret for the parties suite, long enough to sign';
const settings: InstanceSettings = {
  ticketSecret: SECRET,
  launcher: 'none',
  publicHost: '127.0.0.1',
  ports: { first: 17300, last: 17329 },
  godot: 'unused',
  gamePath: 'unused',
  joinWindowSeconds: 240,
  maxParties: 6,
  apiUrl: 'http://127.0.0.1:8080',
};

let harness: Harness;
const launcher = new FakeLauncher();

beforeAll(async () => {
  harness = await startHarness({ config: { instances: settings }, launcher });
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
  launcher.launched.length = 0;
  for (let port = 17300; port < 17330; port += 1) launcher.release(port);
});

let nextAddress = 0;

async function player(name: string): Promise<RegisteredDevice> {
  nextAddress += 1;
  const device = await registerDevice(
    harness.app,
    `10.40.${Math.floor(nextAddress / 250)}.${nextAddress % 250}`,
  );
  await giveCharacter(harness.db, device.accountId);
  await harness.db.query('UPDATE accounts SET username = $1 WHERE id = $2', [
    name,
    device.accountId,
  ]);
  return device;
}

async function call(
  device: RegisteredDevice,
  method: 'GET' | 'POST',
  url: string,
  payload?: Record<string, unknown>,
) {
  return harness.app.inject({
    method,
    url,
    headers: asDevice(device),
    ...(payload === undefined ? {} : { payload }),
  });
}

interface PartyView {
  party: { id: string; leader: string; members: { username: string }[] } | null;
  invitations: { id: string; from: { username: string; skulls: { red: number } } }[];
}

async function partyView(device: RegisteredDevice): Promise<PartyView> {
  const response = await call(device, 'GET', '/v1/party');
  expect(response.statusCode).toBe(200);
  return response.json() as PartyView;
}

async function inviteAndAccept(host: RegisteredDevice, guest: RegisteredDevice, name: string) {
  const invited = await call(host, 'POST', '/v1/party/invites', { username: name });
  expect(invited.statusCode, invited.body).toBe(201);
  const { invitation } = invited.json() as { invitation: string };
  const accepted = await call(guest, 'POST', `/v1/party/invites/${invitation}/accept`, {});
  expect(accepted.statusCode, accepted.body).toBe(200);
}

function ticketParty(ticket: string): string {
  const [body, signature] = ticket.split('.');
  expect(signature).toBe(
    createHmac('sha256', SECRET)
      .update(body ?? '')
      .digest('base64url'),
  );
  return String(
    (JSON.parse(Buffer.from(body ?? '', 'base64url').toString()) as { party: string }).party,
  );
}

describe('a party in the menu', () => {
  it('is made by inviting a name, and the invited player sees who asks', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    await harness.db.query('UPDATE accounts SET red_skull_games = 2 WHERE id = $1', [
      ash.accountId,
    ]);
    const invited = await call(ash, 'POST', '/v1/party/invites', { username: 'birch' });
    expect(invited.statusCode).toBe(201);
    const waiting = await partyView(birch);
    expect(waiting.invitations).toHaveLength(1);
    expect(waiting.invitations[0]?.from.username).toBe('Ash');
    expect(waiting.invitations[0]?.from.skulls.red).toBe(2);
    const answered = await call(
      birch,
      'POST',
      `/v1/party/invites/${waiting.invitations[0]?.id}/accept`,
      {},
    );
    expect(answered.statusCode).toBe(200);
    const together = await partyView(ash);
    expect(together.party?.members.map((member) => member.username)).toEqual(['Ash', 'Birch']);
    expect(together.party?.leader).toBe(ash.accountId);
    expect((await partyView(birch)).invitations).toHaveLength(0);
  });

  it('refuses nobody, yourself, twice, and a fourth', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const cedar = await player('Cedar');
    const dusk = await player('Dusk');
    expect((await call(ash, 'POST', '/v1/party/invites', { username: 'Nobody' })).statusCode).toBe(
      404,
    );
    expect((await call(ash, 'POST', '/v1/party/invites', { username: 'Ash' })).json()).toEqual({
      error: 'yourself',
    });
    await call(ash, 'POST', '/v1/party/invites', { username: 'Birch' });
    expect((await call(ash, 'POST', '/v1/party/invites', { username: 'Birch' })).json()).toEqual({
      error: 'already_invited',
    });
    await call(
      birch,
      'POST',
      `/v1/party/invites/${(await partyView(birch)).invitations[0]?.id}/accept`,
      {},
    );
    expect((await call(ash, 'POST', '/v1/party/invites', { username: 'Birch' })).json()).toEqual({
      error: 'already_together',
    });
    await inviteAndAccept(ash, cedar, 'Cedar');
    expect((await call(ash, 'POST', '/v1/party/invites', { username: 'Dusk' })).json()).toEqual({
      error: 'party_full',
    });
    expect((await partyView(dusk)).invitations).toHaveLength(0);
  });

  it('lets an invitation be declined, and one past its time lapse', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    await call(ash, 'POST', '/v1/party/invites', { username: 'Birch' });
    const [first] = (await partyView(birch)).invitations;
    expect(
      (await call(birch, 'POST', `/v1/party/invites/${first?.id}/decline`, {})).statusCode,
    ).toBe(200);
    expect((await partyView(birch)).party).toBeNull();
    await call(ash, 'POST', '/v1/party/invites', { username: 'Birch' });
    await harness.db.query(`UPDATE party_invites SET expires_at = now() - interval '1 second'`);
    expect((await partyView(birch)).invitations).toHaveLength(0);
    const late = await call(birch, 'POST', `/v1/party/invites/${first?.id}/accept`, {});
    expect(late.statusCode).toBe(404);
    // Lapsed, it can be made again.
    expect((await call(ash, 'POST', '/v1/party/invites', { username: 'Birch' })).statusCode).toBe(
      201,
    );
  });

  it('ends a party of two that one leaves, and passes the lead on in a party of three', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const cedar = await player('Cedar');
    await inviteAndAccept(ash, birch, 'Birch');
    expect((await call(birch, 'POST', '/v1/party/leave', {})).statusCode).toBe(204);
    expect((await partyView(ash)).party).toBeNull();

    await inviteAndAccept(ash, birch, 'Birch');
    await inviteAndAccept(ash, cedar, 'Cedar');
    await call(ash, 'POST', '/v1/party/leave', {});
    const left = await partyView(birch);
    expect(left.party?.members.map((member) => member.username)).toEqual(['Birch', 'Cedar']);
    expect(left.party?.leader).toBe(birch.accountId);
    expect((await call(ash, 'POST', '/v1/party/leave', {})).json()).toEqual({
      error: 'not_in_a_party',
    });
  });

  it('takes a player out of one party when they accept another', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const cedar = await player('Cedar');
    await inviteAndAccept(ash, birch, 'Birch');
    await inviteAndAccept(cedar, birch, 'Birch');
    expect((await partyView(ash)).party).toBeNull();
    expect((await partyView(birch)).party?.members.map((member) => member.username)).toEqual([
      'Cedar',
      'Birch',
    ]);
  });
});

describe('a party going down', () => {
  it('is seated together, under its key, even once the window has shut', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    await inviteAndAccept(ash, birch, 'Birch');
    const partyId = (await partyView(ash)).party?.id;
    const first = await call(ash, 'POST', '/v1/play', {});
    expect(first.statusCode).toBe(200);
    const seat = first.json() as { instance_id: string; ticket: string };
    expect(ticketParty(seat.ticket)).toBe(partyId);
    await harness.db.query(`UPDATE instances SET open_until = now() - interval '1 second'`);
    const second = await call(birch, 'POST', '/v1/play', {});
    expect(second.statusCode).toBe(200);
    const follower = second.json() as { instance_id: string; ticket: string };
    expect(follower.instance_id).toBe(seat.instance_id);
    expect(ticketParty(follower.ticket)).toBe(partyId);
    const { rows } = await harness.db.query<{ parties: number }>(
      'SELECT parties FROM instances WHERE id = $1',
      [seat.instance_id],
    );
    expect(rows[0]?.parties).toBe(1);
  });
});

describe('skulls', () => {
  async function seated(...devices: RegisteredDevice[]) {
    let instanceId = '';
    for (const device of devices) {
      const response = await call(device, 'POST', '/v1/play', {});
      expect(response.statusCode).toBe(200);
      instanceId = (response.json() as { instance_id: string }).instance_id;
    }
    const token = launcher.launched.find((each) => each.instanceId === instanceId)?.token ?? '';
    const asInstance = (path: string, payload: Record<string, unknown>) =>
      harness.app.inject({
        method: 'POST',
        url: `/v1/instances/${instanceId}${path}`,
        headers: { authorization: `Bearer ${token}` },
        payload,
      });
    await asInstance('/events', {
      events: devices.map((device) => ({ kind: 'joined', account_id: device.accountId })),
    });
    return { instanceId, token, asInstance };
  }

  async function skulls(device: RegisteredDevice) {
    const response = await call(device, 'GET', '/v1/account');
    return (response.json() as { skulls: { red: number; purple: number } }).skulls;
  }

  async function age(device: RegisteredDevice, minutes: number) {
    await harness.db.query(
      `UPDATE runs SET started_at = now() - make_interval(mins => $2)
        WHERE account_id = $1 AND state = 'active'`,
      [device.accountId, minutes],
    );
  }

  it('marks an unprovoked killer red and a betrayer purple, from the kill reported', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const cedar = await player('Cedar');
    const { asInstance } = await seated(ash, birch, cedar);
    await asInstance('/settlements', {
      account_id: birch.accountId,
      outcome: 'died',
      killer: ash.accountId,
      unprovoked: true,
    });
    expect(await skulls(ash)).toEqual({ red: 3, purple: 0 });
    await asInstance('/settlements', {
      account_id: cedar.accountId,
      outcome: 'died',
      killer: ash.accountId,
      betrayal: true,
    });
    expect(await skulls(ash)).toEqual({ red: 3, purple: 10 });
    // A creature's kill, or self-defence, marks nobody.
    expect(await skulls(birch)).toEqual({ red: 0, purple: 0 });
  });

  it('counts down by games of five minutes or more, never by the game that earned it', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const first = await seated(ash, birch);
    await first.asInstance('/settlements', {
      account_id: birch.accountId,
      outcome: 'died',
      killer: ash.accountId,
      unprovoked: true,
    });
    // Ash's own game, the one the skull was earned in, ends after ten minutes: it does not count.
    await age(ash, 10);
    await first.asInstance('/settlements', { account_id: ash.accountId, outcome: 'extracted' });
    await first.asInstance('/events', { events: [{ kind: 'gone', account_id: ash.accountId }] });
    expect((await skulls(ash)).red).toBe(3);

    // In and straight out again: no game.
    const short = await seated(ash);
    await short.asInstance('/settlements', { account_id: ash.accountId, outcome: 'extracted' });
    await short.asInstance('/events', { events: [{ kind: 'gone', account_id: ash.accountId }] });
    expect((await skulls(ash)).red).toBe(3);

    // A real game counts.
    const real = await seated(ash);
    await age(ash, 6);
    await real.asInstance('/settlements', { account_id: ash.accountId, outcome: 'died' });
    expect((await skulls(ash)).red).toBe(2);
  });

  it('is told to the instance server with the rest of what a player brings', async () => {
    const ash = await player('Ash');
    await harness.db.query('UPDATE accounts SET purple_skull_games = 4 WHERE id = $1', [
      ash.accountId,
    ]);
    const { instanceId, token } = await seated(ash);
    const loadout = await harness.app.inject({
      method: 'GET',
      url: `/v1/instances/${instanceId}/players/${ash.accountId}`,
      headers: { authorization: `Bearer ${token}` },
    });
    expect((loadout.json() as { skulls: unknown }).skulls).toEqual({ red: 0, purple: 4 });
  });
});
