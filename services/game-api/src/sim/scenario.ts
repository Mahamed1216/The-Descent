/**
 * Who plays, and the economy they play in. Decision 0041.
 *
 * Everything the simulation knows about the game it reads from the game's own content: the
 * loot tables, the floors, the prices, the recipes, the contracts. Everything it knows about
 * players is written here, and every number here is an assumption, not a measurement. They
 * were chosen to be plausible for an extraction game of this shape, and the report repeats
 * them beside its conclusions, because the conclusions are only as good as these. The first
 * playtests' telemetry should replace them.
 */

export type ArchetypeName = 'casual' | 'regular' | 'hardcore';

export interface Archetype {
  readonly name: ArchetypeName;
  /** Share of all players. */
  readonly share: number;
  /** Chance of playing on any given day, while still playing at all. */
  readonly playChance: number;
  /** Minutes played on a day played, evenly between the two. Runs fill them. */
  readonly minutes: readonly [number, number];
  /** Median days before giving the game up. Lifetimes are exponential around it. */
  readonly lifetimeDays: number;
  /** Skill on joining, evenly between the two, nought to one. */
  readonly skill: readonly [number, number];
  /** How much skill can grow with practice, at most. */
  readonly skillGrowth: number;
  /** Floors past their comfort they aim for. */
  readonly aggression: number;
  /** Share of a floor's containers, and of its bodies, searched. */
  readonly searchContainers: number;
  readonly searchBodies: number;
  /** Chance a run is planned around a contract on the board. */
  readonly chase: number;
  /** Coin deposited on joining, and topped up to each month while it runs low. */
  readonly deposit: number;
  readonly monthlyDeposit: number;
  /** Coin always kept back from anything optional. */
  readonly reserve: number;
  /** Gear at this rarity and above is insured before a run, while coin allows. */
  readonly insureFrom: number;
  /** Chance each month of binding the best piece not yet bound, from Epic. */
  readonly bindChance: number;
  /** Dyes bought in a month, on average. */
  readonly dyesPerMonth: number;
  /** Chance each month of re-rolling the best piece. */
  readonly rerollChance: number;
  /** Chance of making a known gear recipe that would be an upgrade, each visit to camp. */
  readonly craftAppetite: number;
  /** Chance of an experiment at the crucible, with no recipe in mind, each visit to camp. */
  readonly experimentChance: number;
}

export const ARCHETYPES: readonly Archetype[] = [
  {
    name: 'casual',
    share: 0.55,
    playChance: 0.45,
    minutes: [30, 75],
    lifetimeDays: 30,
    skill: [0.05, 0.35],
    skillGrowth: 0.3,
    aggression: -1,
    searchContainers: 0.5,
    searchBodies: 0.55,
    chase: 0.3,
    deposit: 1_000,
    monthlyDeposit: 300,
    reserve: 50,
    insureFrom: 5,
    bindChance: 0.1,
    dyesPerMonth: 0.4,
    rerollChance: 0.05,
    craftAppetite: 0.4,
    experimentChance: 0.01,
  },
  {
    name: 'regular',
    share: 0.35,
    playChance: 0.7,
    minutes: [60, 150],
    lifetimeDays: 75,
    skill: [0.2, 0.5],
    skillGrowth: 0.35,
    aggression: 0.5,
    searchContainers: 0.62,
    searchBodies: 0.7,
    chase: 0.5,
    deposit: 3_000,
    monthlyDeposit: 800,
    reserve: 100,
    insureFrom: 4,
    bindChance: 0.25,
    dyesPerMonth: 1,
    rerollChance: 0.15,
    craftAppetite: 0.6,
    experimentChance: 0.02,
  },
  {
    name: 'hardcore',
    share: 0.1,
    playChance: 0.95,
    minutes: [150, 330],
    lifetimeDays: 160,
    skill: [0.4, 0.7],
    skillGrowth: 0.3,
    aggression: 1.5,
    searchContainers: 0.72,
    searchBodies: 0.8,
    chase: 0.7,
    deposit: 10_000,
    monthlyDeposit: 2_500,
    reserve: 200,
    insureFrom: 4,
    bindChance: 0.5,
    dyesPerMonth: 2,
    rerollChance: 0.3,
    craftAppetite: 0.8,
    experimentChance: 0.03,
  },
];

/**
 * How dangerous a floor is, and how much it wears what is worn. The least known part of the
 * model: there is no telemetry yet on how often anyone dies, so the curve is set to give an
 * overall death rate of about a third of runs, usual for the genre, and the deadly and gentle
 * scenarios show what moves when it is wrong.
 */
export const DANGER = {
  /** Chance of dying on a floor at exactly one's comfort depth. */
  atComfort: 0.13,
  /** How fast that grows per floor past comfort, and shrinks per floor short of it. */
  growth: 0.2,
  least: 0.004,
  most: 0.6,
  /** Comfort depth: base, plus so much per point of gear score and of skill. */
  comfortBase: 1,
  perGear: 2.4,
  perSkill: 2.5,
  /** A lantern lights more of the dark; an organ changes the rules. Floors of comfort each. */
  lantern: 0.5,
  organ: 0.5,
  /** Chance a carried rope saves a run that would have ended in a death. */
  ropeSave: 0.4,
  /** Condition worn gear loses per floor, evenly between the two. */
  wearPerFloor: [0.012, 0.02] as const,
  /** Gear below this condition is mended at camp, when it can be paid for. */
  repairBelow: 0.55,
  /** The rarest creature of a biome is killed at this share of the bodies searched at comfort
   *  depth, and so much more or less per floor short of or past it. */
  eliteKill: 0.55,
  eliteKillPerFloor: 0.12,
} as const;

/** What a delver takes down, and keeps at camp. */
/**
 * How long a floor takes. A floor of 48 rooms is crossed to its stairs in a few minutes, and
 * every container and body searched on the way adds to that; a run must fit both the session
 * and the server's limit on a run's length. So going deep means searching less.
 */
export const PACE = {
  /** Minutes to cross a floor to its stairs, searching nothing. */
  crossing: 4,
  /** Minutes per container searched, and per body. */
  perContainer: 0.05,
  perBody: 0.15,
  /** The least share of their usual thoroughness a hurried player keeps. */
  leastSearch: 0.2,
  /** Minutes a run takes at the least, camp included; a session with less left ends. */
  leastRun: 15,
} as const;

export const SUPPLIES = {
  draughtsPerFloor: 0.35,
  keysPerFloor: 0.2,
  /** A rope is carried on runs aimed at least this deep. */
  ropeFrom: 5,
  /** Most of each kept in the stash, by item; found or made beyond that is sold. */
  keep: {
    healing_draught: 12,
    greater_healing_draught: 6,
    antidote: 4,
    blessed_water: 4,
    skeleton_key: 8,
    climbing_rope: 3,
  } as Readonly<Record<string, number>>,
  /** Antidotes and blessed water drunk per floor, each, for poison and curses. */
  curesPerFloor: 0.04,
  /** Cells of the bag left for loot to sell, after supplies, trophies and finds. */
  bagCells: 46,
} as const;

export interface Scenario {
  readonly id: string;
  readonly title: string;
  /** The question it answers. */
  readonly question: string;
  readonly seed: number;
  readonly days: number;
  readonly players: number;
  /** Share of players joining in launch week; the rest join evenly after. */
  readonly launchShare: number;
  /** The first day, for the contract boards: a Monday, so weeks line up. */
  readonly start: string;
  readonly archetypes: readonly Archetype[];
  /** Whole tokens a day for every account together. Null is unfunded, as the owner left it. */
  readonly contractTotalCap: number | null;
  readonly contractAccountCap: number;
  /** Tokens in the treasury at launch. */
  readonly treasuryStart: number;
  /** The crucible's fee, against today's. */
  readonly craftFeeScale: number;
  /** Share of the crucible's fee burnt; the rest goes to the treasury. */
  readonly craftBurnShare: number;
  /** Share of every other coin sink burnt; the rest goes to the treasury. */
  readonly sinkBurnShare: number;
  /** Floors' danger against the assumed curve. */
  readonly hazardScale: number;
  /**
   * The content's own rates, against what they are today: gold from containers, bodies and
   * piles; the library's chance of a book or page; reagents. For trying a retune before making
   * it in the game's loot tables.
   */
  readonly goldScale: number;
  /** How many items sources give up, against today: emptier containers and bodies. */
  readonly itemScale: number;
  /** What the quartermaster pays for anything sold to him, against today's prices. */
  readonly saleScale: number;
  readonly libraryScale: number;
  readonly reagentScale: number;
  /** Loot weights of Rare and rarer gear, against today's. */
  readonly rareScale: number;
}

/** As it stands: contracts unfunded, today's prices, 10,000 players over six months. */
export const BASELINE: Scenario = {
  id: 'baseline',
  title: 'As it stands',
  question: 'What the economy does with contracts unfunded and today’s prices.',
  seed: 41,
  days: 180,
  players: 10_000,
  launchShare: 0.3,
  start: '2027-01-04',
  archetypes: ARCHETYPES,
  contractTotalCap: null,
  contractAccountCap: 9_999,
  treasuryStart: 0,
  craftFeeScale: 1,
  craftBurnShare: 1,
  sinkBurnShare: 0.5,
  hazardScale: 1,
  goldScale: 1,
  itemScale: 1,
  saleScale: 1,
  libraryScale: 1,
  reagentScale: 1,
  rareScale: 1,
};

/** The token's hard cap, from decision 0013. */
export const TOKEN_SUPPLY = 1_000_000_000;

/** The treasury decision 0013 sets aside: a tenth of the billion. */
export const PLANNED_TREASURY = 100_000_000;

function variant(
  changes: Partial<Scenario> & Pick<Scenario, 'id' | 'title' | 'question'>,
): Scenario {
  return { ...BASELINE, ...changes };
}

export const SCENARIOS: readonly Scenario[] = [
  BASELINE,
  variant({
    id: 'self_funded',
    title: 'Contracts paid from sinks alone',
    question: 'With a 250,000 a day cap and an empty treasury, can the sinks pay for contracts?',
    contractTotalCap: 250_000,
  }),
  variant({
    id: 'funded_250k',
    title: 'Funded, 250,000 a day',
    question: 'What contracts draw from the planned 100,000,000 treasury, capped at 250,000 a day.',
    contractTotalCap: 250_000,
    treasuryStart: PLANNED_TREASURY,
  }),
  variant({
    id: 'growth',
    title: 'Three times the players, 250,000 a day',
    question: 'What a fixed total cap does to each player’s earnings as the game grows.',
    players: 30_000,
    contractTotalCap: 250_000,
    treasuryStart: PLANNED_TREASURY,
  }),
  variant({
    id: 'uncapped',
    title: 'Funded, no total cap',
    question:
      'What players would draw with only the per-account cap, and how long the treasury lasts.',
    contractTotalCap: Number.MAX_SAFE_INTEGER,
    treasuryStart: PLANNED_TREASURY,
  }),
  variant({
    id: 'fee_half',
    title: 'Crucible fee halved',
    question: 'How much more crafting, and how much less burn, at half the fee.',
    craftFeeScale: 0.5,
  }),
  variant({
    id: 'fee_double',
    title: 'Crucible fee doubled',
    question: 'How much less crafting, and how much more burn, at twice the fee.',
    craftFeeScale: 2,
  }),
  variant({
    id: 'craft_burn_half',
    title: 'Half the crucible fee to the treasury',
    question: 'What the treasury gains if crafting burns half its fee rather than all.',
    craftBurnShare: 0.5,
  }),
  variant({
    id: 'deadly',
    title: 'Floors half again as deadly',
    question: 'What moves if the floors kill more than assumed.',
    hazardScale: 1.5,
  }),
  variant({
    id: 'gentle',
    title: 'Floors a third less deadly',
    question: 'What moves if the floors kill less than assumed.',
    hazardScale: 0.67,
  }),
  variant({
    id: 'proposed',
    title: 'The proposed retune',
    question:
      'Sources yielding 15% of today’s items, gold and reagents, the library 3% of its chance, ' +
      'and contracts funded at 250,000 a day from the planned treasury. For the owner to approve.',
    itemScale: 0.15,
    goldScale: 0.15,
    reagentScale: 0.15,
    libraryScale: 0.03,
    contractTotalCap: 250_000,
    treasuryStart: PLANNED_TREASURY,
  }),
];
