/**
 * Redis: live sessions and, from 9e, rate limit buckets.
 *
 * Sessions live here rather than in PostgreSQL because an access token is
 * checked on every single request and is worthless a quarter of an hour after
 * it was issued. The durable half of a session - the device and its refresh
 * token - is in PostgreSQL, so losing Redis signs everybody out and loses
 * nothing else.
 */

import { Redis } from 'ioredis';
import type { Config } from './config.js';

export type Cache = Redis;

export function createRedis(config: Config): Cache {
  return new Redis(config.redisUrl, {
    // Fail a request rather than queue it forever behind a dead Redis. A
    // request that cannot check a session must be refused, not held.
    maxRetriesPerRequest: 2,
    enableOfflineQueue: false,
    lazyConnect: false,
  });
}
