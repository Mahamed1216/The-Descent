/**
 * Which builds of the game the server serves (decision 0061): a build older than the oldest it
 * serves is refused at the door, and told which build it needs and where to get it.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { startHarness, registerDevice, asDevice, truncateAll, type Harness } from './helpers.js';
import { compareBuilds, parseBuild } from '../src/client_build.js';

let harness: Harness;

beforeAll(async () => {
  harness = await startHarness({
    config: {
      minClientBuild: '0.2.0',
      clientDownloadUrl: 'https://descent.example/download',
    },
  });
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

function register(build: string | undefined) {
  return harness.app.inject({
    method: 'POST',
    url: '/v1/auth/device',
    payload: {},
    headers: build === undefined ? {} : { 'x-descent-build': build },
  });
}

describe('a build number', () => {
  it('is three whole numbers, compared part by part', () => {
    expect(parseBuild('0.1.0')).toEqual([0, 1, 0]);
    expect(parseBuild(' 1.20.3 ')).toEqual([1, 20, 3]);
    for (const wrong of ['', '1.2', '1.2.3.4', 'v1.2.3', '1.2.x', '1.2.-3', '99999.0.0']) {
      expect(parseBuild(wrong)).toBeNull();
    }
    // Ten comes after nine, which comparing the text would get wrong.
    expect(compareBuilds([0, 10, 0], [0, 9, 9])).toBeGreaterThan(0);
    expect(compareBuilds([0, 2, 0], [0, 2, 0])).toBe(0);
    expect(compareBuilds([0, 1, 9], [0, 2, 0])).toBeLessThan(0);
  });
});

describe('the oldest build served', () => {
  it('refuses an older build, saying which build it needs and where to get it', async () => {
    const response = await register('0.1.9');
    expect(response.statusCode).toBe(426);
    expect(response.json()).toEqual({
      error: 'client_outdated',
      minimum: '0.2.0',
      download_url: 'https://descent.example/download',
    });
    // Refused before anything was done for it.
    const { rows } = await harness.db.query('SELECT id FROM accounts');
    expect(rows).toHaveLength(0);
  });

  it('serves that build and any newer one', async () => {
    expect((await register('0.2.0')).statusCode).toBe(201);
    expect((await register('0.10.0')).statusCode).toBe(201);
    expect((await register('1.0.0')).statusCode).toBe(201);
  });

  it('refuses something claiming a build that is not one', async () => {
    for (const wrong of ['latest', '0.2', '0.2.0-beta', '']) {
      const response = await register(wrong);
      expect(response.statusCode, wrong).toBe(426);
    }
  });

  it('refuses an outdated build on a signed-in route too', async () => {
    const device = await registerDevice(harness.app);
    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/stash',
      headers: { ...asDevice(device), 'x-descent-build': '0.0.1' },
    });
    expect(response.statusCode).toBe(426);
  });

  it('lets through what names no build, such as the sign-in page in a browser', async () => {
    expect((await register(undefined)).statusCode).toBe(201);
  });

  it('never guards health, readiness or the pages', async () => {
    for (const url of ['/health', '/ready']) {
      const response = await harness.app.inject({
        method: 'GET',
        url,
        headers: { 'x-descent-build': '0.0.1' },
      });
      expect(response.statusCode, url).toBe(200);
    }
  });
});
