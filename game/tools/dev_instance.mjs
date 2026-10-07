// Starts an instance server on this machine and joins it (decision 0053), for playing the game
// online in development:
//
//   node game/tools/dev_instance.mjs                 two windowed players, steered by hand
//   node game/tools/dev_instance.mjs --capture=<dir> one windowed player following steps, with a
//                                                    scripted second player, keeping pictures
//   options: --seed=<number> --floor=<number> --dark (the floor's own lamps put out)
//
// Each run makes a fresh ticket secret and hands it to the server in its environment; tickets
// are minted here as the service will mint them in milestone 11c. Nothing leaves this machine.

import { spawn } from 'node:child_process';
import { createHmac, randomBytes } from 'node:crypto';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const GODOT =
  process.env.GODOT ?? join(ROOT, 'tools', 'godot', 'Godot_v4.7.1-stable_win64_console.exe');
const options = Object.fromEntries(
  process.argv.slice(2).map((argument) => {
    const [key, value] = argument.replace(/^--/, '').split('=');
    return [key, value ?? true];
  }),
);
const PORT = 18000 + Math.floor(Math.random() * 1000);
const SECRET = randomBytes(32).toString('hex');
const INSTANCE = `dev-${randomBytes(4).toString('hex')}`;
const SEED = Number(options.seed ?? 4242);

function mint(account, name) {
  const now = Math.floor(Date.now() / 1000);
  const payload = { v: 1, acct: account, name, party: '', inst: INSTANCE, iat: now, exp: now + 300 };
  const body = Buffer.from(JSON.stringify(payload)).toString('base64url');
  const signature = createHmac('sha256', SECRET).update(body).digest('base64url');
  return `${body}.${signature}`;
}

function run(args, env = {}, show = false) {
  const child = spawn(GODOT, ['--path', join(ROOT, 'game'), ...args], {
    env: { ...process.env, ...env },
    stdio: show ? ['ignore', 'inherit', 'inherit'] : ['ignore', 'pipe', 'pipe'],
  });
  child.lines = [];
  if (!show) {
    child.stdout.on('data', (chunk) => child.lines.push(...chunk.toString().split(/\r?\n/)));
    child.stderr.on('data', (chunk) => child.lines.push(...chunk.toString().split(/\r?\n/)));
  }
  child.done = new Promise((done) => child.on('exit', done));
  return child;
}

const serverArgs = [
  '--headless',
  'res://src/scenes/net/instance_server.tscn',
  '--',
  `--instance=${INSTANCE}`,
  `--seed=${SEED}`,
  `--floor=${options.floor ?? 1}`,
  `--port=${PORT}`,
];
if (options.dark) serverArgs.push('--lights=off');
const server = run(serverArgs, { DESCENT_INSTANCE_SECRET: SECRET });
const started = Date.now();
while (!server.lines.some((line) => line.includes('INSTANCE READY'))) {
  if (server.exitCode !== null || Date.now() - started > 60000) {
    console.log(server.lines.join('\n'));
    throw new Error('the instance server did not start');
  }
  await new Promise((done) => setTimeout(done, 100));
}
console.log(`instance ${INSTANCE} on port ${PORT}, seed ${SEED}`);
const join_ = (ticket) => [`--join=127.0.0.1:${PORT}`, `--ticket=${ticket}`];

let players;
if (options.capture) {
  const folder = resolve(String(options.capture));
  const steps = [
    'wait:2.5',
    'steer:1:0:1.0',
    'wait:1.5',
    'steer:0:1:1.0',
    'wait:1.5',
    'door',
    'wait:2',
    'steer:-1:0:1.2',
    'wait:1.5',
    'torch:off',
    'wait:2.5',
    'torch:on',
    'wait:1.5',
    'quit',
  ].join(',');
  const watcher = run(['--', ...join_(mint('acct-dev-1', 'Ash')), `--steps=${steps}`, `--capture=${folder}`]);
  const wanderer = run([
    '--headless',
    'res://tools/instance_probe.tscn',
    '--',
    ...join_(mint('acct-dev-2', 'Birch')),
    '--steps=wait:1.5,steer:-1:0:0.8,wait:2,steer:1:1:1,wait:2,steer:0:-1:1,wait:8,quit',
  ]);
  players = [watcher, wanderer];
  await watcher.done;
  wanderer.kill();
  console.log(`pictures in ${folder}`);
} else {
  players = [
    run(['--', ...join_(mint('acct-dev-1', 'Ash'))], {}, true),
    run(['--', ...join_(mint('acct-dev-2', 'Birch'))], {}, true),
  ];
  await Promise.all(players.map((player) => player.done));
}
server.kill();
const errors = [server, ...players].flatMap((child) =>
  child.lines.filter((line) => line.includes('SCRIPT ERROR')),
);
if (errors.length > 0) console.log(`script errors:\n${errors.slice(0, 20).join('\n')}`);
