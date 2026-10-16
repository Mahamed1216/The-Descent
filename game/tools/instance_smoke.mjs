// Runs an instance server and scripted players against it, and judges what each was told
// (decision 0053): node game/tools/instance_smoke.mjs
//
// The floor's lamps are put out, so the only light is what the players carry. Two players of one
// party come in together at its entrance with their torches lit and must see each other; both put their torches out and
// must lose each other; one then sprints with steering a modified client would send, and must
// move no faster than a sprint; and it asks to open the nearest door it was shown, which the
// server must answer. A third player with a forged ticket must not get in.
//
// Tickets are minted here as the service will mint them (milestone 11c): HMAC-SHA256 under a
// secret made fresh for the run and handed to the server in its environment.
//
// Then a second instance, lit, with its test hooks on and no service behind it (milestone 11d,
// decision 0055): one player strikes another down, searches what they left and takes an item from
// it; one fights a creature; one goes out through the gate; one goes down the stairs. Each is
// decided by the server and judged from what it told each player.
//
// And parties and skulls (milestone 11e, decision 0056): Elm and Fir came in as one party, so
// Fir's death is a betrayal. Jay invites Kit, who accepts, and each is shown the other on their
// party's bars; then Lark, of neither party, kills one of them unprovoked, and the other, looking
// on, sees Lark carrying a red skull.
//
// Then a third instance, dark, for talking (milestone 11f, decision 0057): Mira and Nell come in
// together, of one party with Oak, who has gone down the stairs; Pell comes in apart. Lit, what
// Mira says reaches Nell with her name; in the dark, only the words. A line for the party reaches
// Oak on the floor below, and never Pell; a slur from the service's list arrives as stars; a line
// said too soon after another is refused; and once Nell blocks Mira, nothing Mira says reaches her.
//
// And a fourth, dark, for speaking aloud (milestone 11g, decision 0058): Quill speaks to Rook beside
// them, lit and then in the dark; a hundred and fifty frames sent at once are cut to sixty; what no
// encoder makes is dropped; once Rook mutes Quill nothing more reaches Rook; and Sage, far off,
// hears nothing.

import { spawn } from 'node:child_process';
import { createHmac, randomBytes } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const GODOT =
  process.env.GODOT ?? join(ROOT, 'tools', 'godot', 'Godot_v4.7.1-stable_win64_console.exe');
const PORT = 17000 + Math.floor(Math.random() * 2000);
const SECRET = randomBytes(32).toString('hex');
const INSTANCE = `smoke-${randomBytes(4).toString('hex')}`;
const SEED = Number(process.env.SMOKE_SEED ?? 4242);

// The fastest a delver may go: base speed times the sprint multiplier, in pixels a second.
const SPRINT_SPEED = 116 * 1.6;

function mint(fields, secret = SECRET) {
  const now = Math.floor(Date.now() / 1000);
  const payload = {
    v: 1,
    acct: fields.account,
    name: fields.name,
    party: fields.party ?? '',
    inst: fields.instance ?? INSTANCE,
    iat: now,
    exp: now + 120,
  };
  const body = Buffer.from(JSON.stringify(payload)).toString('base64url');
  const signature = createHmac('sha256', secret).update(body).digest('base64url');
  return `${body}.${signature}`;
}

function godot(args, env = {}) {
  const child = spawn(GODOT, ['--headless', '--path', join(ROOT, 'game'), ...args], {
    env: { ...process.env, ...env },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  child.lines = [];
  let carry = '';
  child.stdout.on('data', (chunk) => {
    carry += chunk.toString();
    const lines = carry.split(/\r?\n/);
    carry = lines.pop();
    child.lines.push(...lines);
  });
  child.stderr.on('data', (chunk) => child.lines.push(...chunk.toString().split(/\r?\n/)));
  child.done = new Promise((resolve) => child.on('exit', (code) => resolve(code)));
  return child;
}

function probe(name, steps, ticket, port = PORT) {
  return godot([
    'res://tools/instance_probe.tscn',
    '--',
    `--join=127.0.0.1:${port}`,
    `--ticket=${ticket}`,
    `--steps=${steps}`,
  ]);
}

function events(child) {
  return child.lines
    .filter((line) => line.startsWith('PROBE '))
    .map((line) => JSON.parse(line.slice('PROBE '.length)));
}

async function waitFor(child, text, seconds) {
  const until = Date.now() + seconds * 1000;
  while (Date.now() < until) {
    if (child.lines.some((line) => line.includes(text))) return true;
    if (child.exitCode !== null) return false;
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  return false;
}

const failures = [];
function check(ok, what) {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`);
  if (!ok) failures.push(what);
}

const server = godot(
  [
    'res://src/scenes/net/instance_server.tscn',
    '--',
    `--instance=${INSTANCE}`,
    `--seed=${SEED}`,
    `--port=${PORT}`,
    '--lights=off',
  ],
  { DESCENT_INSTANCE_SECRET: SECRET },
);

try {
  if (!(await waitFor(server, 'INSTANCE READY', 60))) {
    console.log(server.lines.join('\n'));
    throw new Error('the instance server did not start');
  }
  // Lit for three seconds and dark for four; then, lit again, one sprints with steering fifty
  // times too long while the other watches, asks for the nearest door by torchlight, and both stop.
  const a = probe(
    'a',
    'wait:3,torch:off,wait:4,torch:on,wait:0.5,steer:50:0:1.5:sprint,wait:1,door,wait:2,quit',
    mint({ account: 'acct-a', name: 'Ash', party: 'party-ab' }),
  );
  const b = probe(
    'b',
    'wait:3,torch:off,wait:4,torch:on,wait:6,quit',
    mint({ account: 'acct-b', name: 'Birch', party: 'party-ab' }),
  );
  const forged = probe('c', 'wait:2,quit', mint({ account: 'acct-c', name: 'Crow' }, 'x'.repeat(64)));
  // The game itself, headless, as a player would run it: it must come in, walk and leave cleanly.
  // It comes in once the others' dark is over, since its torch is lit until its steps begin and
  // its light would rightly show them to each other.
  await new Promise((done) => setTimeout(done, 9000));
  const game = godot([
    '--',
    `--join=127.0.0.1:${PORT}`,
    `--ticket=${mint({ account: 'acct-d', name: 'Dusk' })}`,
    '--steps=wait:2,torch:off,steer:-1:0:1,wait:1,door,wait:1,quit',
  ]);
  await Promise.all([a.done, b.done, forged.done, game.done]);

  const seenByA = events(a);
  const seenByB = events(b);
  for (const [who, seen, other] of [
    ['A', seenByA, 'Birch'],
    ['B', seenByB, 'Ash'],
  ]) {
    const welcome = seen.find((event) => event.event === 'welcome');
    check(welcome !== undefined, `${who} was let in and welcomed`);
    const allowed = ['peer', 'x', 'y', 'name', 'floor', 'biome', 'tile'];
    check(
      welcome !== undefined && welcome.facts.every((key) => allowed.includes(key)),
      `${who} was told nothing of the floor beyond which and how deep (${welcome?.facts})`,
    );
    const synced = seen.find((event) => event.event === 'synced');
    const darkFrom = (synced?.t ?? 0) + 3.8;
    const darkUntil = (synced?.t ?? 0) + 6.8;
    const metLit = seen.find(
      (event) =>
        event.event === 'appeared' &&
        event.t < darkFrom &&
        event.things.some((thing) => thing.kind === 'delver' && thing.name === other),
    );
    check(metLit !== undefined, `${who} saw ${other} while both carried a lit torch`);
    const otherId = metLit?.things.find((thing) => thing.name === other)?.id;
    const lost = seen.find(
      (event) => event.event === 'vanished' && event.ids.includes(otherId) && event.t < darkFrom + 1,
    );
    check(lost !== undefined, `${who} lost the other once both torches were out`);
    const leaked = seen.filter(
      (event) =>
        event.t > darkFrom &&
        event.t < darkUntil &&
        ['appeared', 'changed', 'moved'].includes(event.event) &&
        (event.things ?? event.ids.map((id) => ({ id }))).some((thing) => thing.id === otherId),
    );
    check(leaked.length === 0, `${who} was told nothing of the other in the dark (${leaked.length})`);
  }

  // The sprint, as the server told B where A was: whatever A's steering said, no faster than a
  // sprint. Measured between the server's own reports, network ticks apart.
  const firstMeeting = seenByB.find(
    (event) => event.event === 'appeared' && event.things.some((thing) => thing.name === 'Ash'),
  );
  const aId = firstMeeting?.things.find((thing) => thing.name === 'Ash')?.id;
  const reports = seenByB
    .filter((event) => event.event === 'moved')
    .flatMap((event) =>
      event.things
        .filter((thing) => thing.id === aId)
        .map((thing) => ({ ...thing, tick: event.tick })),
    );
  // Over windows of a second or more, with a step's worth to spare: the server winds a delver back
  // when its input arrives late and runs the ticks since again, so a report can lag its tick and
  // the next catch it up, without the delver ever going faster than a sprint over time. A delver
  // that really went faster, as the deliberate break to trust the steering did at 900 px/s, is
  // far past it.
  const SPARE_PX = 24;
  let worst = -Infinity;
  let moved = 0;
  for (let index = 1; index < reports.length; index += 1) {
    moved += Math.hypot(
      reports[index].x - reports[index - 1].x,
      reports[index].y - reports[index - 1].y,
    );
  }
  for (let from = 0; from < reports.length; from += 1) {
    const to = reports.findIndex(
      (report, index) => index > from && report.tick - reports[from].tick >= 30,
    );
    if (to === -1) break;
    const seconds = (reports[to].tick - reports[from].tick) / 30;
    const distance = Math.hypot(reports[to].x - reports[from].x, reports[to].y - reports[from].y);
    worst = Math.max(worst, distance - SPRINT_SPEED * seconds);
  }
  console.log(
    `     B saw A move ${moved.toFixed(0)} px, at most ${worst.toFixed(0)} px past a sprint`,
  );
  check(moved > 20, 'B watched A sprint');
  check(worst <= SPARE_PX, 'A, steering fifty times too long, went no faster than a sprint');

  const asked = seenByA.find((event) => event.event === 'asked_door');
  if (asked && asked.id !== -1) {
    const answered = seenByA.some(
      (event) =>
        event.t > asked.t &&
        (event.event === 'told' ||
          (event.event === 'changed' && event.things.some((thing) => thing.id === asked.id))),
    );
    check(answered, `the server answered A's door (${asked.distance.toFixed(0)} px away)`);
  } else {
    console.log('     A was shown no door, so asked for none');
  }

  const crow = events(forged);
  check(
    crow.some((event) => event.event === 'refused') && !crow.some((event) => event.event === 'welcome'),
    'a forged ticket was refused',
  );
  check(
    game.lines.some((line) => line.includes('in as Dusk')) && game.exitCode === 0,
    'the game itself came in, walked its steps and left cleanly',
  );
  check(server.exitCode === null, 'the instance server is still running');
  // The engine's own count of what was still held at exit is left out: the offline game prints
  // the same two lines on quitting from its menu.
  if (process.env.SMOKE_DUMP) {
    const names = ['server', 'a', 'b', 'forged', 'game'];
    for (const [index, child] of [server, a, b, forged, game].entries()) {
      console.log(`=== ${names[index]}\n${child.lines.join('\n')}`);
    }
  }
  const errors = [server, a, b, forged, game].flatMap((child) =>
    child.lines.filter(
      (line) =>
        (line.includes('SCRIPT ERROR') || line.startsWith('ERROR:')) &&
        !line.includes('resources still in use at exit'),
    ),
  );
  check(errors.length === 0, `no script errors anywhere (${errors.length})`);
  if (errors.length > 0) console.log(errors.slice(0, 10).join('\n'));
  if (failures.length > 0 && process.env.SMOKE_VERBOSE) {
    const noisy = (line) => /ERROR|WARN|error|Instance|SCRIPT/.test(line);
    console.log('--- server\n' + server.lines.filter(noisy).slice(0, 60).join('\n'));
    console.log('--- A\n' + a.lines.filter(noisy).slice(0, 60).join('\n'));
  }
} finally {
  server.kill();
}

// --- The second instance: fighting, loot, and the ways out ---------------------------------------

const FIGHT_PORT = PORT + 1;
const FIGHT = `fight-${randomBytes(4).toString('hex')}`;
const fightServer = godot(
  [
    'res://src/scenes/net/instance_server.tscn',
    '--',
    `--instance=${FIGHT}`,
    `--seed=${SEED}`,
    `--port=${FIGHT_PORT}`,
    '--test-hooks',
  ],
  { DESCENT_INSTANCE_SECRET: SECRET },
);
const fightTicket = (account, name, party) =>
  mint({ account, name, party, instance: FIGHT });

try {
  if (!(await waitFor(fightServer, 'INSTANCE READY', 60))) {
    console.log(fightServer.lines.join('\n'));
    throw new Error('the second instance server did not start');
  }
  // Elm walks up to Fir, of the same party, and strikes until Fir falls; then searches what Fir
  // left and takes something from it.
  // Re-aimed before each swing, and enough of them: the sword a run is issued takes about a tenth
  // of a delver's health a blow, and swinging costs stamina that has to come back.
  const swings = Array.from({ length: 26 }, () => 'seek:delver:0.15,attack:0.05,wait:0.55').join(',');
  const elm = probe(
    'elm',
    `wait:1,seek:delver:1.2,${swings},wait:2,seek:remains:1.5,use:remains,wait:1.5,use:item,wait:2,quit`,
    fightTicket('acct-elm', 'Elm', 'party-ef'),
    FIGHT_PORT,
  );
  const fir = probe('fir', 'wait:40,quit', fightTicket('acct-fir', 'Fir', 'party-ef'), FIGHT_PORT);
  const gorse = probe(
    'gorse',
    'wait:22,warp:exit,wait:1.5,use:exit,wait:3,quit',
    fightTicket('acct-gorse', 'Gorse', 'party-g'),
    FIGHT_PORT,
  );
  const heath = probe(
    'heath',
    'wait:1,warp:stairs,wait:1.5,use:stairs,wait:3,quit',
    fightTicket('acct-heath', 'Heath', 'party-h'),
    FIGHT_PORT,
  );
  const blows = Array.from({ length: 6 }, () => 'seek:creature:0.2,attack:0.05,wait:0.5').join(',');
  const ivy = probe(
    'ivy',
    `wait:1,warp:creature,wait:1,${blows},wait:3,quit`,
    fightTicket('acct-ivy', 'Ivy', 'party-i'),
    FIGHT_PORT,
  );
  const kit = probe(
    'kit',
    // Accepting a few seconds after the invitation is due, since each probe's steps start when its
    // own clock agrees with the server's, which can take a few seconds when the machine is busy.
    'wait:1,warp:exit,wait:8,accept,wait:25,quit',
    fightTicket('acct-kit', 'Kit', 'party-k'),
    FIGHT_PORT,
  );
  const jay = probe(
    'jay',
    // Stood beside Kit wherever the floor put Kit, and inviting Kit by name, once both have surely
    // been shown each other.
    'wait:3,warp:player:Kit,wait:2,invite:Kit,wait:28,quit',
    fightTicket('acct-jay', 'Jay', 'party-j'),
    FIGHT_PORT,
  );
  const strikes = Array.from({ length: 14 }, () => 'seek:delver:0.15,attack:0.05,wait:0.55').join(',');
  const lark = probe(
    'lark',
    `wait:7,warp:player:Kit,wait:1,${strikes},wait:8,quit`,
    fightTicket('acct-lark', 'Lark', 'party-l'),
    FIGHT_PORT,
  );
  await Promise.all([elm.done, fir.done, gorse.done, heath.done, ivy.done, kit.done, jay.done, lark.done]);

  const firSaw = events(fir);
  const hurt = firSaw.filter((e) => e.event === 'vitals' && e.hp < e.max);
  check(hurt.length > 0, `Fir was told each blow Elm landed (${hurt.length})`);
  const firEnd = firSaw.find((e) => e.event === 'ended');
  check(firEnd?.outcome === 'died', `Fir's run ended in death (${firEnd?.outcome})`);
  const firJudged = fightServer.lines.some((line) => line.includes("Fir's run ended: died, killed by a player"));
  check(firJudged, 'the server put the death down to the player who struck the last blow');
  if (!firJudged) {
    // What the server did say, since a creature wandering up to Fir can land the last blow first.
    console.log(fightServer.lines.filter((line) => /Fir's run ended|Fir .*(hit|struck)/.test(line)).join('\n'));
  }
  const elmSaw = events(elm);
  check(
    elmSaw.some((e) => e.event === 'appeared' && e.things.some((t) => t.kind === 'remains' && t.name === 'Fir')),
    'Elm saw what Fir left where Fir fell',
  );
  const searched = elmSaw.find((e) => e.event === 'asked' && e.kind === 'remains');
  check(searched !== undefined && searched.id !== -1, 'Elm asked to search the remains');
  const laid = elmSaw.some(
    (e) => e.event === 'appeared' && searched && e.t > searched.t && e.things.some((t) => t.kind === 'item'),
  );
  check(laid, 'searched, the remains laid what Fir carried round them');
  const packs = elmSaw.filter((e) => e.event === 'pack');
  const firstPack = packs[0]?.items ?? 0;
  const lastPack = packs[packs.length - 1]?.items ?? 0;
  check(lastPack > firstPack, `Elm picked something up: ${firstPack} things carried, then ${lastPack}`);

  const gorseEnd = events(gorse).find((e) => e.event === 'ended');
  check(gorseEnd?.outcome === 'extracted', `Gorse went out through the gate (${gorseEnd?.outcome})`);
  const heathSaw = events(heath);
  const down = heathSaw.find((e) => e.event === 'floor' && e.floor === 2);
  check(down !== undefined, 'Heath went down the stairs to the second floor');
  check(
    heathSaw.some((e) => e.event === 'ground' && down && e.t > down.t),
    'and was shown the second floor as it was seen',
  );
  check(
    fightServer.lines.some((line) => line.includes("Fir's run ended: died, killed by a player, betrayal")),
    "Fir's death at Elm's hands, within their own party, was counted a betrayal",
  );
  const kitSaw = events(kit);
  const jaySaw = events(jay);
  check(
    kitSaw.some((e) => e.event === 'invited' && e.name === 'Jay'),
    'Kit was asked to join Jay, and told who asked',
  );
  check(
    kitSaw.some((e) => e.event === 'party' && e.members.some((m) => m.name === 'Jay')) &&
      jaySaw.some((e) => e.event === 'party' && e.members.some((m) => m.name === 'Kit')),
    'having accepted, each was shown the other on the party bars',
  );
  const victim = ['Jay', 'Kit'].find((name) =>
    fightServer.lines.some((line) => line.includes(`${name}'s run ended: died, killed by a player, unprovoked`)),
  );
  check(victim !== undefined, `Lark's killing of ${victim} was counted unprovoked`);
  const onlooker = victim === 'Jay' ? kitSaw : jaySaw;
  check(
    onlooker.some(
      (e) =>
        (e.event === 'moved' || e.event === 'changed' || e.event === 'appeared') &&
        e.things.some((t) => t.kind === 'delver' && t.name === 'Lark' && t.rs > 0),
    ),
    'the one looking on saw Lark carrying a red skull',
  );
  check(
    onlooker.some((e) => e.event === 'party' && e.members.some((m) => m.name === victim && m.state === 'down')),
    'and saw on the party bars that their friend was down',
  );
  const ivySaw = events(ivy);
  const struck = ivySaw.some(
    (e) => (e.event === 'changed' || e.event === 'moved') && e.things.some((t) => t.kind === 'creature' && t.h < 1),
  );
  const bitten = ivySaw.some((e) => e.event === 'vitals' && e.hp < e.max);
  check(struck || bitten, `Ivy and a creature fought: the creature hurt ${struck}, Ivy hurt ${bitten}`);
  if (process.env.SMOKE_DUMP) {
    for (const child of [fightServer, elm, fir, gorse, heath, ivy, kit, jay, lark]) {
      console.log(child.lines.join('\n'));
    }
  }
  const errors = [fightServer, elm, fir, gorse, heath, ivy, kit, jay, lark].flatMap((child) =>
    child.lines.filter(
      (line) =>
        (line.includes('SCRIPT ERROR') || line.startsWith('ERROR:')) &&
        !line.includes('resources still in use at exit'),
    ),
  );
  check(errors.length === 0, `no script errors in the second instance (${errors.length})`);
  if (errors.length > 0) console.log(errors.slice(0, 12).join('\n'));
  if (failures.length > 0 && process.env.SMOKE_VERBOSE) {
    const noisy = (line) => /ERROR|WARN|error|Instance|SCRIPT/.test(line);
    console.log('--- fight server\n' + fightServer.lines.filter(noisy).slice(0, 80).join('\n'));
  }
} finally {
  fightServer.kill();
}

// --- The third instance: talking in the dark --------------------------------------------------

const TALK_PORT = PORT + 2;
const TALK = `talk-${randomBytes(4).toString('hex')}`;
const talkServer = godot(
  [
    'res://src/scenes/net/instance_server.tscn',
    '--',
    `--instance=${TALK}`,
    `--seed=${SEED}`,
    `--port=${TALK_PORT}`,
    '--lights=off',
    '--test-hooks',
  ],
  { DESCENT_INSTANCE_SECRET: SECRET },
);
const talkTicket = (account, name, party) => mint({ account, name, party, instance: TALK });
// A word the service's list hides from everybody, read from the list rather than written here.
const SLUR = JSON.parse(
  readFileSync(join(ROOT, 'services', 'game-api', 'content', 'names.json'), 'utf8'),
).offensive[0];

try {
  if (!(await waitFor(talkServer, 'INSTANCE READY', 60))) {
    console.log(talkServer.lines.join('\n'));
    throw new Error('the third instance server did not start');
  }
  // Mira and Nell come in first, side by side at the party's entrance, two and a quarter tiles
  // apart: in the dark, neither is within the other's own faint glow. (Third of a party stands
  // nearer below the first, where the glow would show the head of one to the other, rightly.)
  // Each probe's steps start when its own clock agrees with the server's, which can take a few
  // seconds on a busy machine, so what one does waits well past what the other must have done.
  const mira = probe(
    'mira',
    [
      'wait:8,say:well_met,wait:1.6,torch:off,wait:6,say:in_the_dark,wait:1.6',
      `say:${SLUR},wait:1.6,say:/p_party_only,say:too_soon,wait:8,say:after_the_block,wait:3,quit`,
    ].join(','),
    talkTicket('acct-mira', 'Mira', 'party-mno'),
    TALK_PORT,
  );
  const nell = probe(
    'nell',
    'wait:3,torch:off,wait:16,report:line,wait:1.5,torch:on,wait:1.5,block,wait:10,quit',
    talkTicket('acct-nell', 'Nell', 'party-mno'),
    TALK_PORT,
  );
  await new Promise((done) => setTimeout(done, 1500));
  // Oak, of their party, comes in after them and goes down the stairs before anything is said.
  const oak = probe(
    'oak',
    'wait:0.5,warp:stairs,wait:1.5,use:stairs,wait:31,quit',
    talkTicket('acct-oak', 'Oak', 'party-mno'),
    TALK_PORT,
  );
  const pell = probe('pell', 'wait:30,quit', talkTicket('acct-pell', 'Pell', 'party-p'), TALK_PORT);
  await Promise.all([oak.done, mira.done, nell.done, pell.done]);

  const heard = (child) => events(child).filter((e) => e.event === 'heard');
  const told = (child) =>
    events(child)
      .filter((e) => e.event === 'told')
      .map((e) => e.text);
  const nellHeard = heard(nell);
  const greeting = nellHeard.find((e) => e.text === 'well met');
  check(
    greeting?.name === 'Mira' && greeting?.who !== undefined,
    `lit, Nell heard Mira's greeting with her name, over her head (${JSON.stringify(greeting)})`,
  );
  const dark = nellHeard.find((e) => e.text === 'in the dark');
  check(
    dark !== undefined && dark.name === undefined && dark.who === undefined,
    `in the dark, Nell heard only the words, never who or where (${JSON.stringify(dark)})`,
  );
  const starred = nellHeard.find((e) => e.ch === 'near' && /^\*+$/.test(e.text));
  check(
    starred?.text.length === SLUR.length && !nellHeard.some((e) => e.text.includes(SLUR)),
    'a word from the list reached Nell as stars, and never as itself',
  );
  const oakHeard = heard(oak);
  check(
    oakHeard.some((e) => e.text === 'party only' && e.ch === 'party' && e.name === 'Mira'),
    "Oak, a floor below, heard Mira's line to the party, with her name",
  );
  check(
    !oakHeard.some((e) => ['well met', 'in the dark'].includes(e.text)),
    'and none of what Mira said aloud to those near her',
  );
  check(
    nellHeard.some((e) => e.text === 'party only' && e.name === 'Mira'),
    'Nell, in the dark beside her, heard the party line named: party members know each other',
  );
  check(heard(pell).length === 0, `Pell, far off and of no party, heard nothing (${heard(pell).length})`);
  check(
    told(mira).some((text) => text.includes('too fast')) &&
      ![...nellHeard, ...oakHeard].some((e) => e.text === 'too soon'),
    'a line said within a second of another was refused, and reached nobody',
  );
  check(
    heard(mira).some((e) => e.own && e.text === 'after the block'),
    'Mira was shown her own lines as the others were',
  );
  check(
    told(nell).includes('You block Mira. Neither of you will hear the other again.') &&
      !nellHeard.some((e) => e.text === 'after the block'),
    'once Nell blocked Mira, what Mira said never reached her',
  );
  check(
    told(nell).some((text) => text.includes('report whoever said that')) &&
      !told(nell).some((text) => text.includes('report Mira')),
    'Nell reported a line from the dark without being told whose it was',
  );
  check(
    [oak, mira, nell, pell].every((child) =>
      events(child).some((e) => e.event === 'words' && e.strong > 0),
    ),
    'every player was given the milder words, to hide if they choose',
  );
  if (process.env.SMOKE_DUMP) {
    for (const child of [talkServer, oak, mira, nell, pell]) console.log(child.lines.join('\n'));
  }
  const errors = [talkServer, oak, mira, nell, pell].flatMap((child) =>
    child.lines.filter(
      (line) =>
        (line.includes('SCRIPT ERROR') || line.startsWith('ERROR:')) &&
        !line.includes('resources still in use at exit'),
    ),
  );
  check(errors.length === 0, `no script errors in the third instance (${errors.length})`);
  if (errors.length > 0) console.log(errors.slice(0, 12).join('\n'));
} finally {
  talkServer.kill();
}

// --- The fourth instance: speaking aloud ----------------------------------------------------------

const VOICE_PORT = PORT + 3;
const VOICE = `voice-${randomBytes(4).toString('hex')}`;
const voiceServer = godot(
  [
    'res://src/scenes/net/instance_server.tscn',
    '--',
    `--instance=${VOICE}`,
    `--seed=${SEED}`,
    `--port=${VOICE_PORT}`,
    '--lights=off',
  ],
  { DESCENT_INSTANCE_SECRET: SECRET },
);
const voiceTicket = (account, name, party) => mint({ account, name, party, instance: VOICE });

try {
  if (!(await waitFor(voiceServer, 'INSTANCE READY', 60))) {
    console.log(voiceServer.lines.join('\n'));
    throw new Error('the fourth instance server did not start');
  }
  // Quill and Rook come in side by side. Quill speaks lit, then in the dark; floods, short of what
  // would see Quill let go for flooding (decision 0059); sends what no
  // encoder makes; and once Rook, lit again, has muted Quill, speaks once more.
  const quill = probe(
    'quill',
    'wait:3,voice:1,wait:1.5,torch:off,wait:6,voice:1,wait:2,flood,wait:2,junk,wait:6,voice:1,wait:3,quit',
    voiceTicket('acct-quill', 'Quill', 'party-qr'),
    VOICE_PORT,
  );
  const rook = probe(
    'rook',
    'wait:2.5,torch:off,wait:15.5,torch:on,wait:1.5,mute,wait:8,quit',
    voiceTicket('acct-rook', 'Rook', 'party-qr'),
    VOICE_PORT,
  );
  await new Promise((done) => setTimeout(done, 1500));
  const sage = probe('sage', 'wait:26,quit', voiceTicket('acct-sage', 'Sage', 'party-s'), VOICE_PORT);
  await Promise.all([quill.done, rook.done, sage.done]);

  const heardBy = (child) => events(child).find((e) => e.event === 'voices')?.heard ?? {};
  const rookHeard = Object.entries(heardBy(rook)).map(([stream, voice]) => ({
    stream: Number(stream),
    ...voice,
  }));
  const quillId = events(rook)
    .filter((e) => ['appeared', 'changed', 'moved'].includes(e.event))
    .flatMap((e) => e.things)
    .find((t) => t.kind === 'delver' && t.name === 'Quill')?.id;
  const lit = rookHeard.find((v) => v.stream === quillId);
  check(
    lit !== undefined && lit.how === 0 && lit.count >= 40,
    `lit, Rook heard Quill's voice as Quill's, from where Quill stood (${JSON.stringify(lit)})`,
  );
  const dark = rookHeard.find((v) => v.stream < 0 && v.how === 1 && v.most_bytes !== 40);
  check(
    dark !== undefined && dark.count >= 40,
    `in the dark, under a number that says nothing of who, from nowhere in particular (${JSON.stringify(dark)})`,
  );
  const flood = rookHeard.find((v) => v.most_bytes === 40);
  check(
    flood !== undefined && flood.count <= 60,
    `of a hundred and fifty frames sent at once, sixty at most were passed on (${flood?.count})`,
  );
  check(
    !rookHeard.some((v) => v.most_bytes === 300),
    'what no encoder makes was never passed on',
  );
  check(
    events(rook).some((e) => e.event === 'told' && e.text === 'You mute Quill.') &&
      (lit?.count ?? 0) <= 60,
    'once Rook muted Quill, what Quill said after never reached Rook',
  );
  check(
    Object.keys(heardBy(sage)).length === 0,
    `Sage, far off, heard nothing (${Object.keys(heardBy(sage)).length})`,
  );
  check(
    Object.keys(heardBy(quill)).length === 0,
    'and Quill was never sent their own voice back',
  );
  if (process.env.SMOKE_DUMP) {
    for (const child of [voiceServer, quill, rook, sage]) console.log(child.lines.join('\n'));
  }
  const errors = [voiceServer, quill, rook, sage].flatMap((child) =>
    child.lines.filter(
      (line) =>
        (line.includes('SCRIPT ERROR') || line.startsWith('ERROR:')) &&
        !line.includes('resources still in use at exit'),
    ),
  );
  check(errors.length === 0, `no script errors in the fourth instance (${errors.length})`);
  if (errors.length > 0) console.log(errors.slice(0, 12).join('\n'));
} finally {
  voiceServer.kill();
}

// --- The fifth instance: a betrayal in one blow ----------------------------------------------
//
// Moss is left hurt by the test hooks, and Nim, of the same party, strikes once. The one blow that
// kills must still name who struck it, and be judged as any killing is (a blow's striker used to
// be noted only after the blow had landed, so the first blow being the last named nobody).

const BLOW_PORT = PORT + 4;
const BLOW = `blow-${randomBytes(4).toString('hex')}`;
const blowServer = godot(
  ['res://src/scenes/net/instance_server.tscn', '--', `--instance=${BLOW}`, `--seed=${SEED}`, `--port=${BLOW_PORT}`, '--test-hooks'],
  { DESCENT_INSTANCE_SECRET: SECRET },
);
try {
  if (!(await waitFor(blowServer, 'INSTANCE READY', 60))) throw new Error('the fifth instance server did not start');
  const blowTicket = (account, name) => mint({ account, name, party: 'party-mn', instance: BLOW });
  const moss = probe('moss', 'wait:1,warp:wound:5,wait:20,quit', blowTicket('acct-moss', 'Moss'), BLOW_PORT);
  const nim = probe('nim', 'wait:4,warp:player:Moss,wait:1.2,seek:delver:0.8,attack:0.05,wait:4,quit', blowTicket('acct-nim', 'Nim'), BLOW_PORT);
  await Promise.all([moss.done, nim.done]);
  check(events(moss).some((e) => e.event === 'vitals' && e.hp > 0 && e.hp <= 5), 'the test hooks left Moss with five health');
  check(
    blowServer.lines.some((line) => line.includes("Moss's run ended: died, killed by a player, betrayal")),
    "Nim's one blow killed Moss, and was put down to Nim as a betrayal",
  );
} finally {
  blowServer.kill();
}

if (failures.length > 0) {
  console.log(`\nINSTANCE SMOKE FAIL: ${failures.length} check(s)`);
  process.exit(1);
}
console.log('\nINSTANCE SMOKE PASS');
