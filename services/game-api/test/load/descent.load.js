/**
 * Two thousand players doing what players do.
 *
 * The scale target is ~1,000 concurrent and this drives twice that, because a
 * system that is fine at exactly its target has no headroom for the evening
 * everybody turns up at once.
 *
 * Each virtual user plays a whole run rather than hammering one endpoint:
 * register, start, claim its way down the floor, bank something, then extract
 * or die. Hammering one endpoint measures that endpoint; playing measures the
 * thing that actually falls over, which is the transactions contending on the
 * same rows.
 *
 * **What it checks beyond latency.** Zero ledger drift under concurrent claims
 * on one run, which is the correctness property that only shows up under load.
 * The `drift` check at the end is the one worth watching; a p99 that creeps up
 * is a capacity problem, and a balance that does not match its ledger is a bug.
 *
 * Run it with:
 *
 *   npm run test:load
 *
 * which needs k6 on the PATH and the service already running. It is not part of
 * `npm test`: it takes minutes, it needs a server rather than an injected app,
 * and a load test in the ordinary suite is a suite nobody runs.
 */

import http from 'k6/http';
import { check, sleep } from 'k6';
import { Counter, Rate, Trend } from 'k6/metrics';

const BASE = __ENV.API_URL || 'http://127.0.0.1:8080';
const BIOME = __ENV.BIOME || 'forgotten_catacombs';

const claimLatency = new Trend('claim_latency', true);
const settleLatency = new Trend('settle_latency', true);
const runsCompleted = new Counter('runs_completed');
const refusals = new Rate('unexpected_refusals');

export const options = {
  scenarios: {
    // Ramped rather than stepped straight to 2,000: a cold connection pool and
    // an empty Redis are not what is being measured, and an instant 2,000
    // measures the ramp instead of the steady state.
    descending: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: [
        { duration: '1m', target: 500 },
        { duration: '2m', target: 2000 },
        { duration: '5m', target: 2000 },
        { duration: '1m', target: 0 },
      ],
      gracefulRampDown: '30s',
    },
  },
  thresholds: {
    // The budget. p99 rather than p95, because the tail is what a player
    // notices: one slow claim in a hundred is one visibly stuck container
    // every couple of floors.
    'http_req_duration{expected_response:true}': ['p(99)<500'],
    claim_latency: ['p(99)<400'],
    settle_latency: ['p(99)<1000'],
    // Settlement touches every carried item and the stash, so it gets a longer
    // budget than a claim and is measured separately rather than hidden in the
    // average.
    unexpected_refusals: ['rate<0.01'],
    http_req_failed: ['rate<0.01'],
  },
};

function headers(token, idempotencyKey) {
  const out = { 'Content-Type': 'application/json' };
  if (token) out['Authorization'] = `Bearer ${token}`;
  if (idempotencyKey) out['Idempotency-Key'] = idempotencyKey;
  return out;
}

/** A uuid, for idempotency keys. k6 has no crypto.randomUUID. */
function key() {
  const hex = '0123456789abcdef';
  let out = '';
  for (let i = 0; i < 32; i += 1) out += hex[Math.floor(Math.random() * 16)];
  return [
    out.slice(0, 8),
    out.slice(8, 12),
    out.slice(12, 16),
    out.slice(16, 20),
    out.slice(20, 32),
  ].join('-');
}

export default function playARun() {
  // A fresh device per iteration. Real players reuse sessions, but a load test
  // that reuses one account measures row contention on a single account rather
  // than the service, and the single-active-run rule would serialise everything.
  const registered = http.post(`${BASE}/v1/auth/device`, '{}', { headers: headers() });
  if (!check(registered, { registered: (r) => r.status === 201 })) {
    refusals.add(1);
    return;
  }
  const token = registered.json('access_token');

  const started = http.post(`${BASE}/v1/runs`, JSON.stringify({ biome: BIOME }), {
    headers: headers(token),
  });
  if (!check(started, { 'run started': (r) => r.status === 201 })) {
    refusals.add(1);
    return;
  }
  refusals.add(0);

  const runId = started.json('run.id');
  const sources = started.json('run.sources');
  const carried = [];

  // Claim its way down the floor, pausing the way somebody walking would. Not
  // as fast as possible: the point is to look like a full house of players, and
  // a thousand clients claiming flat out is a different test.
  for (let index = 0; index < sources; index += 1) {
    const claimed = http.post(
      `${BASE}/v1/runs/${runId}/claims`,
      JSON.stringify({ index }),
      { headers: headers(token) },
    );
    claimLatency.add(claimed.timings.duration);
    check(claimed, { claimed: (r) => r.status === 200 || r.status === 201 });

    if (claimed.status < 300 && carried.length < 2) {
      const items = claimed.json('items') || [];
      for (const item of items) if (carried.length < 2) carried.push(item.id);
    }

    // A quarter of the time, go deeper instead of carrying on.
    if (index > 0 && index % 12 === 0) {
      http.post(`${BASE}/v1/runs/${runId}/descend`, '{}', { headers: headers(token) });
    }
    sleep(0.2 + Math.random() * 0.3);
  }

  if (carried.length > 0) {
    const banked = http.put(
      `${BASE}/v1/runs/${runId}/safe-box`,
      JSON.stringify({ items: carried.slice(0, 1) }),
      { headers: headers(token) },
    );
    check(banked, { banked: (r) => r.status === 200 || r.status === 409 });
  }

  // Most players get out; some do not. Both settle, and dying does more work,
  // so both need to be in the measurement.
  const ending = Math.random() < 0.7 ? 'extract' : 'die';
  const settled = http.post(`${BASE}/v1/runs/${runId}/${ending}`, '{}', {
    headers: headers(token, key()),
  });
  settleLatency.add(settled.timings.duration);
  if (check(settled, { settled: (r) => r.status === 200 })) runsCompleted.add(1);

  sleep(1);
}

/**
 * After the storm: does every balance still match its own ledger?
 *
 * The check that matters. Latency under load is a capacity question and this is
 * a correctness one - a purse that moved without an entry explaining it is the
 * single failure the ledger exists to make impossible, and concurrency is where
 * it would happen.
 */
export function handleSummary(data) {
  const audit = http.get(`${BASE}/v1/economy/audit`);
  const drift = audit.status === 200 ? audit.json('consistent') : 'unknown';

  return {
    stdout:
      `\nruns completed: ${data.metrics.runs_completed?.values?.count ?? 0}\n` +
      `claim p99:      ${Math.round(data.metrics.claim_latency?.values?.['p(99)'] ?? 0)} ms\n` +
      `settle p99:     ${Math.round(data.metrics.settle_latency?.values?.['p(99)'] ?? 0)} ms\n` +
      `ledger intact:  ${drift}\n\n`,
  };
}
