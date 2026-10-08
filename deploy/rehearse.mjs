// The beta's dress rehearsal (milestone B4): the whole closed beta, on this machine, with the stack
// in deploy/compose.yaml and the game as players get it.
//
//   node deploy/rehearse.mjs
//
// Needs Docker, the stack started with deploy/rehearsal.env (DESCENT_DOMAIN=localhost), and the
// builds made with:
//   .\scripts\build_client.ps1 -ApiUrl https://localhost
//   .\scripts\build_client.ps1 -ApiUrl https://localhost -DebugBuild -Platforms Windows
//
// Each step is checked and printed ok or FAIL:
//   the game trusts the server's certificate and signs in over https; the door asks for the terms
//   and an invite; telemetry arrives once the player says yes; a game killed mid-session reports a
//   crash, scrubbed, at its next start; a real run is played in an instance the host started, over
//   UDP, and settled; a suspension refuses everything and is lifted; telemetry is forgotten on
//   request; an outdated build is refused; backups are restorable; and a restart loses nothing.
//
// Rehearsal only: it empties Redis, and writes and deletes the game's own "The Descent Rehearsal"
// folders under %APPDATA%. It never touches a player's folder.

import { spawn, spawnSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { request as httpsRequest } from 'node:https';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const DEPLOY = resolve(fileURLToPath(new URL('.', import.meta.url)));
const ROOT = resolve(DEPLOY, '..');
const BUILD = '0.1.0';
const RELEASE = join(ROOT, 'exports', `${BUILD}-release`, 'windows');
const DEBUG = join(ROOT, 'exports', `${BUILD}-debug`, 'windows');
const WORK = join(ROOT, 'exports', 'rehearsal');
const APPDATA = process.env.APPDATA ?? '';
const ORIGIN = 'https://localhost';

const failures = [];
function check(ok, what, detail = '') {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}${detail ? `  (${detail})` : ''}`);
  if (!ok) failures.push(what);
}

function compose(args, input) {
  const done = spawnSync(
    'docker',
    ['compose', '-f', 'compose.yaml', '--env-file', 'rehearsal.env', ...args],
    { cwd: DEPLOY, encoding: 'utf8', input, env: { ...process.env, MSYS_NO_PATHCONV: '1' } },
  );
  return { code: done.status, out: (done.stdout ?? '') + (done.stderr ?? '') };
}

function sql(query) {
  return compose(['exec', '-T', 'postgres', 'psql', '-U', 'descent', '-d', 'descent', '-tAc', query])
    .out.trim();
}

function admin(...args) {
  return compose(['exec', '-T', 'api', 'node', 'dist/admin.js', ...args]).out;
}

let rootCert = '';
function api(method, path, { token, body, build = BUILD } = {}) {
  return new Promise((resolveCall) => {
    const payload = body === undefined ? undefined : JSON.stringify(body);
    const call = httpsRequest(
      `${ORIGIN}${path}`,
      {
        method,
        ca: rootCert,
        headers: {
          'x-descent-build': build,
          ...(payload ? { 'content-type': 'application/json' } : {}),
          ...(token ? { authorization: `Bearer ${token}` } : {}),
        },
      },
      (response) => {
        let text = '';
        response.on('data', (chunk) => (text += chunk));
        response.on('end', () => {
          let json = {};
          try {
            json = JSON.parse(text);
          } catch {
            /* not every answer has a body */
          }
          resolveCall({ status: response.statusCode ?? 0, json });
        });
      },
    );
    call.on('error', (error) => resolveCall({ status: 0, json: { error: String(error) } }));
    if (payload) call.write(payload);
    call.end();
  });
}

/** A copy of a build that trusts the rehearsal's certificate and keeps its own folder. */
function prepareGame(source, name, userDir) {
  const folder = join(WORK, name);
  rmSync(folder, { recursive: true, force: true });
  cpSync(source, folder, { recursive: true });
  const crt = join(WORK, 'caddy-root.crt').replaceAll('\\', '/');
  writeFileSync(
    join(folder, 'override.cfg'),
    `[application]\n\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="${userDir}"\n\n` +
      `[descent]\n\nserver/api_url="${ORIGIN}"\n\n` +
      `[network]\n\ntls/certificate_bundle_override="${crt}"\n`,
  );
  rmSync(join(APPDATA, userDir), { recursive: true, force: true });
  return { exe: join(folder, 'TheDescent.exe'), data: join(APPDATA, userDir) };
}

/** Runs a game until it quits, or for at most [seconds]; what it printed. */
function play(game, args, seconds) {
  return new Promise((resolvePlay) => {
    const child = spawn(game.exe, args, { stdio: ['ignore', 'pipe', 'pipe'] });
    let said = '';
    child.stdout.on('data', (chunk) => (said += chunk));
    child.stderr.on('data', (chunk) => (said += chunk));
    const timer = setTimeout(() => child.kill(), seconds * 1000);
    child.on('exit', () => {
      clearTimeout(timer);
      resolvePlay(said);
    });
  });
}

function readConfig(path, section, key) {
  if (!existsSync(path)) return '';
  const text = readFileSync(path, 'utf8');
  const inSection = text.split(`[${section}]`)[1] ?? '';
  return new RegExp(`${key}="([^"]*)"`).exec(inSection)?.[1] ?? '';
}

function logOf(game) {
  const path = join(game.data, 'logs', 'godot.log');
  return existsSync(path) ? readFileSync(path, 'utf8') : '';
}

/** Signs in as [game]'s account the way it would, and keeps the rotated token for it. */
async function sessionOf(game) {
  const sessionPath = join(game.data, 'session.cfg');
  const kept = readConfig(sessionPath, 'session', 'refresh_token');
  const answer = await api('POST', '/v1/auth/refresh', { body: { refresh_token: kept } });
  if (answer.status === 200) {
    writeFileSync(sessionPath, `[session]\n\nrefresh_token="${answer.json.refresh_token}"\n`);
  }
  return { token: answer.json.access_token, account: answer.json.account_id };
}

const sleep = (seconds) => new Promise((done) => setTimeout(done, seconds * 1000));

async function main() {
  mkdirSync(WORK, { recursive: true });
  for (const build of [RELEASE, DEBUG]) {
    if (!existsSync(join(build, 'TheDescent.exe'))) throw new Error(`No build at ${build}.`);
  }
  const ready = compose(['ps', '--format', '{{.Name}} {{.Status}}']).out;
  if (!ready.includes('api-1') || !ready.includes('healthy')) {
    throw new Error('Start the stack first: docker compose -f compose.yaml --env-file rehearsal.env up -d');
  }
  rootCert = compose(['exec', '-T', 'caddy', 'cat', '/data/caddy/pki/authorities/local/root.crt']).out;
  writeFileSync(join(WORK, 'caddy-root.crt'), rootCert);
  compose(['exec', '-T', 'redis', 'redis-cli', 'FLUSHALL']);
  const accountsBefore = Number(sql('SELECT count(*) FROM accounts'));

  // --- Signing in, and the door ---------------------------------------------------------------
  const a = prepareGame(RELEASE, 'a', 'The Descent Rehearsal A');
  await play(a, ['--headless', '--max-fps', '60', '--quit-after', '600'], 60);
  const first = logOf(a);
  check(first.includes(`talking to ${ORIGIN}`), 'the game finds its server in the address beside it');
  check(/signed in as [0-9a-f-]{36}/.test(first), 'the game trusts the certificate and signs in over https');
  const session = await sessionOf(a);
  check(typeof session.token === 'string', 'its kept session refreshes');
  const status = await api('GET', '/v1/beta/status', { token: session.token });
  check(
    status.json.terms_needed === true && status.json.invited === false,
    'the door asks a new account for the terms and an invite',
  );
  const refused = await api('GET', '/v1/stash', { token: session.token });
  check(refused.json.error === 'terms_needed', 'nothing else is served before the terms');
  const codes = admin('invites:create', '--count', '2', '--note', 'rehearsal').match(/[0-9A-Z]{4}(-[0-9A-Z]{4}){3}/g) ?? [];
  check(codes.length === 2, 'the operator mints invite codes on the server');
  const accepted = await api('POST', '/v1/beta/terms', {
    token: session.token,
    body: { version: status.json.terms_version, adult: true },
  });
  const redeemed = await api('POST', '/v1/beta/redeem', { token: session.token, body: { code: codes[0] } });
  const inside = await api('GET', '/v1/stash', { token: session.token });
  check(accepted.status === 204 && redeemed.status === 204 && inside.status === 200, 'terms accepted and a code redeemed let the account in');

  // --- Telemetry, once the player says yes -----------------------------------------------------
  mkdirSync(join(a.data, 'saves'), { recursive: true });
  writeFileSync(join(a.data, 'saves', 'settings.json'), JSON.stringify({ telemetry_consent: 1 }));
  await play(a, ['--headless', '--max-fps', '60', '--quit-after', '1500'], 90);
  const telemetryId = readConfig(join(a.data, 'telemetry.cfg'), 'telemetry', 'id');
  const sessions = Number(sql(`SELECT count(*) FROM telemetry_events WHERE install = '${telemetryId}' AND kind = 'session'`));
  check(sessions >= 1, 'a game whose player said yes sends its session', `id ${telemetryId.slice(0, 8)}`);
  const leak = sql(`SELECT count(*) FROM telemetry_events WHERE data::text LIKE '%${session.account}%'`);
  check(leak === '0', 'nothing sent names the account');

  // --- A crash -----------------------------------------------------------------------------------
  const killed = spawn(a.exe, ['--headless', '--max-fps', '60'], { stdio: 'ignore' });
  await sleep(10);
  spawnSync('taskkill', ['/PID', String(killed.pid), '/F']);
  await sleep(2);
  check(existsSync(join(a.data, 'telemetry_open')), 'a killed game leaves its session marked open');
  await play(a, ['--headless', '--max-fps', '60', '--quit-after', '900'], 60);
  const crash = sql(`SELECT summary || ' | ' || length(log_tail) FROM crash_reports WHERE install = '${telemetryId}' ORDER BY id DESC LIMIT 1`);
  check(crash !== '', 'its next start reports the crash', crash.slice(0, 80));
  check(Number(crash.split(' | ')[1] ?? 0) > 200, 'with the end of the log the game wrote before it died');
  const user = (process.env.USERNAME ?? 'nobody').toLowerCase();
  const unscrubbed = sql(`SELECT count(*) FROM crash_reports WHERE lower(log_tail) LIKE '%\\users\\${user}%' OR lower(log_tail) LIKE '%/users/${user}%'`);
  check(unscrubbed === '0', 'the crash report names no folder of the player', `checked for ${user}`);
  check(admin('crashes:list').includes(BUILD), 'the operator reads crashes on the server');

  // --- A real run, in an instance the host started ---------------------------------------------
  const name = `Ash${Math.floor(1000 + Math.random() * 8999)}`;
  await api('POST', '/v1/account/username', { token: session.token, body: { username: name } });
  const seat = await api('POST', '/v1/play', { token: session.token, body: { carry: [], safe_box: [] } });
  check(seat.status === 200 && seat.json.port > 0, 'the host starts an instance and hands out a seat', `port ${seat.json.port}`);
  if (seat.status === 200) {
    const runner = prepareGame(DEBUG, 'runner', 'The Descent Rehearsal Runner');
    const said = await play(
      runner,
      ['--headless', '--', `--join=127.0.0.1:${seat.json.port}`, `--ticket=${seat.json.ticket}`, '--steps=wait:5,leave'],
      45,
    );
    check(said.includes(`in as ${name}`), 'the game joins the instance over UDP, as the ticket says');
    await sleep(3);
    const state = sql(`SELECT state FROM runs WHERE account_id = '${session.account}' ORDER BY started_at DESC LIMIT 1`);
    check(state === 'abandoned', 'leaving settles the run on the server', state);
  }

  // --- A suspension ------------------------------------------------------------------------------
  admin('account:suspend', session.account, '--reason', 'rehearsal', '--days', '1');
  const suspended = await api('GET', '/v1/stash', { token: session.token });
  check(suspended.json.error === 'account_suspended' && suspended.json.until, 'a suspension refuses everything, and says until when');
  admin('account:restore', session.account);
  const back = await sessionOf(a);
  check((await api('GET', '/v1/stash', { token: back.token })).status === 200, 'restored, the account plays again');

  // --- Forgetting telemetry ---------------------------------------------------------------------
  const forgot = await api('DELETE', `/v1/telemetry/${telemetryId}`);
  const left = sql(`SELECT (SELECT count(*) FROM telemetry_events WHERE install = '${telemetryId}') + (SELECT count(*) FROM crash_reports WHERE install = '${telemetryId}')`);
  check(forgot.status === 204 && left === '0', 'telemetry is forgotten on request');

  // --- An outdated build --------------------------------------------------------------------------
  const envPath = join(DEPLOY, 'rehearsal.env');
  const env = readFileSync(envPath, 'utf8');
  writeFileSync(envPath, env.replace(/^MIN_CLIENT_BUILD=.*$/m, 'MIN_CLIENT_BUILD=0.2.0'));
  compose(['up', '-d', 'api']);
  await sleep(20);
  await play(a, ['--headless', '--max-fps', '60', '--quit-after', '600'], 60);
  check(logOf(a).includes('older than the server serves (0.2.0)'), 'a server serving 0.2.0 refuses build 0.1.0, and the game knows why');
  writeFileSync(envPath, env);
  compose(['up', '-d', 'api']);
  await sleep(20);

  // --- Backups, and a restart -------------------------------------------------------------------
  check(compose(['exec', '-T', 'backup', 'sh', '/backup.sh', '--once']).code === 0, 'a backup is taken on demand');
  const listing = compose(['exec', '-T', 'backup', 'sh', '-c', 'f=$(ls -t /backups/descent-*.dump | head -1); pg_restore --list "$f" | grep -c "TABLE DATA"']).out.trim();
  check(Number(listing) > 20, 'the newest backup is a whole, restorable dump', `${listing} tables`);
  const accountsNow = Number(sql('SELECT count(*) FROM accounts'));
  compose(['restart']);
  await sleep(25);
  check(Number(sql('SELECT count(*) FROM accounts')) === accountsNow, 'a restart of the whole stack loses nothing', `${accountsNow} accounts`);
  check(accountsNow > accountsBefore, 'every account the rehearsal made is still there');

  console.log(failures.length === 0 ? '\nThe rehearsal passed.' : `\n${failures.length} check(s) failed.`);
  process.exit(failures.length === 0 ? 0 : 1);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
