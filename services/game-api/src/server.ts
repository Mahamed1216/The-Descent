/**
 * Builds the application.
 *
 * Separated from `index.ts` so a test can stand one up against a real database
 * and a real Redis without binding a port or installing signal handlers. The
 * integration tests use this; see `test/helpers.ts`.
 */

import Fastify, { type FastifyInstance } from 'fastify';
import rateLimit from '@fastify/rate-limit';
import type { Config } from './config.js';
import type { Database } from './db.js';
import type { Cache } from './redis.js';
import { registerAuthRoutes } from './auth/routes.js';
import { AUDIT_CACHE_MS, registerObservability } from './observability.js';
import { registerEconomyRoutes } from './economy/routes.js';
import { registerSinkRoutes } from './economy/sink_routes.js';
import { registerRunRoutes } from './runs/routes.js';
import { registerPartyRoutes } from './parties/routes.js';
import { registerChatRoutes } from './chat/routes.js';
import { registerGoldRoutes } from './economy/gold_routes.js';
import { loadCatalogue, type Catalogue } from './content/catalogue.js';
import { assetDecimals } from './economy/ledger.js';
import { loadContractBook, type ContractBook } from './contracts/book.js';
import { registerContractRoutes } from './contracts/routes.js';
import { registerCraftingRoutes } from './crafting/routes.js';
import { registerMarketRoutes } from './market/routes.js';
import { registerWalletRoutes } from './auth/wallet_routes.js';
import { connectChain } from './chain/client.js';
import { registerChainRoutes } from './chain/routes.js';
import { registerWithdrawalRoutes } from './wallet/withdrawal_routes.js';
import { registerUsernameRoutes } from './accounts/username_routes.js';
import { registerCharacterRoutes } from './characters/character_routes.js';
import { DEFAULT_POLICY, type EntryPolicy } from './economy/entry.js';
import { settleBurnsOnChain } from './economy/burns.js';
import { LocalLauncher, type Launcher } from './instances/launcher.js';
import { endInstance, endOrphanedInstances } from './instances/matchmaking.js';
import { registerInstanceRoutes } from './instances/routes.js';
import { registerClientBuildCheck } from './client_build.js';
import { registerTelemetryRoutes } from './telemetry/routes.js';
import { registerBetaRoutes } from './beta/routes.js';

export interface BuildOptions {
  readonly config: Config;
  readonly db: Database;
  readonly cache: Cache;
  /** Supplied by tests that want content of their own. Read from
   *  `shared/schemas/` when omitted, which is what production does. */
  readonly catalogue?: Catalogue;
  /** Supplied by tests that want a board of their own. Read from `content/contracts.json`
   *  when omitted. */
  readonly contracts?: ContractBook;
  /** How long the ledger audit's answer is kept; `AUDIT_CACHE_MS` when omitted. Tests that
   *  change balances behind the ledger's back pass nought, to see each change at once. */
  readonly auditCacheMs?: number;
  /** Supplied by tests that start no real instance servers. Made from the configuration when
   *  omitted, if it names a local launcher (decision 0054). */
  readonly launcher?: Launcher;
}

/** The configured trust as Fastify takes it: a count of hops becomes a test of each hop. */
function proxyTrust(
  trust: false | number | string,
): boolean | string | ((address: string, hop: number) => boolean) {
  return typeof trust === 'number' ? (_address: string, hop: number) => hop < trust : trust;
}

export async function buildServer(options: BuildOptions): Promise<FastifyInstance> {
  const { config, db, cache } = options;

  const app = Fastify({
    logger: {
      level: config.logLevel,
      // A player's tokens must never reach a log file, and the easiest way to
      // be sure is to never let the header through in the first place.
      redact: {
        paths: ['req.headers.authorization', 'req.headers.cookie'],
        remove: true,
      },
    },
    // Every response carries the id its request was logged under, so a player
    // reporting a problem can hand over one string that finds it.
    genReqId: () => crypto.randomUUID(),
    requestIdHeader: false,
    // The client is on a local network or the internet; nothing sends bodies
    // this large, and accepting them is free memory pressure for an attacker.
    bodyLimit: 64 * 1024,
    // Only the proxies the configuration names may say who a client is; by default none may,
    // so a client's X-Forwarded-For cannot dodge a rate limit or pass for somebody else.
    trustProxy: proxyTrust(config.trustProxy),
    ajv: {
      customOptions: {
        // Fastify's default is to quietly delete properties a schema does not
        // mention. Stripping is safe, but it hides the fact that a client sent
        // something nobody designed for, and this is exactly the service where
        // an unexpected field arriving is worth hearing about. Refuse instead.
        removeAdditional: false,
        // Likewise off by choice: the default turns the string "5" into the
        // number 5. Somewhere that decides what a player owns should be told
        // amounts as numbers, not talked into reading them that way.
        coerceTypes: false,
      },
    },
  });

  app.addHook('onSend', async (request, reply, payload) => {
    reply.header('x-request-id', request.id);
    return payload;
  });

  // A build older than the server serves is refused before anything is done for it (decision
  // 0061), so it is told it needs a newer build rather than failing on whatever changed.
  registerClientBuildCheck(app, {
    minimum: config.minClientBuild,
    downloadUrl: config.clientDownloadUrl,
  });

  await app.register(rateLimit, {
    // Every route has a ceiling, three hundred a minute unless it names a tighter one: a route
    // with none at all, as most reads had, could be asked as fast as one account could send.
    global: true,
    max: 300,
    timeWindow: '1 minute',
    // Counted once the route has read the session, after its own preHandler, so the key below
    // can see the account. Counted at onRequest, the default, it never could, and every player
    // behind one address shared one allowance.
    hook: 'preHandler',
    // Keyed per account once there is a session, and per address before there
    // is one. Without the account key, everyone behind one NAT shares a bucket.
    keyGenerator: (request) => request.accountId ?? request.ip,
    redis: cache,
    nameSpace: 'ratelimit:',
  });

  /**
   * One shape for every failure.
   *
   * Validation errors are answered with what was wrong, because that is a
   * client bug and hiding it helps nobody. Everything else is answered with
   * "internal", because an exception's message is written for a developer and
   * routinely names tables, columns and constraints.
   */
  app.setErrorHandler(async (error: unknown, request, reply) => {
    const failure = error as {
      validation?: unknown;
      statusCode?: number;
      code?: string;
      message?: string;
    };
    if (failure.validation !== undefined) {
      return reply.code(400).send({ error: 'invalid_request', detail: failure.message });
    }
    if (failure.statusCode !== undefined && failure.statusCode < 500) {
      return reply.code(failure.statusCode).send({ error: failure.code ?? 'request_failed' });
    }
    request.log.error({ err: error }, 'request failed');
    return reply.code(500).send({ error: 'internal' });
  });

  app.setNotFoundHandler(async (_request, reply) => reply.code(404).send({ error: 'not_found' }));

  registerObservability(app, {
    db,
    cache,
    environment: config.environment,
    metricsToken: config.metricsToken,
    auditCacheMs: options.auditCacheMs ?? AUDIT_CACHE_MS,
  });
  // Read-only, and absent locally unless a chain is named; decision 0047.
  const chain = connectChain(config);
  // With a vault the sinks' burns wait for the chain to burn them too; without one they burn at
  // once (decision 0050).
  settleBurnsOnChain(config.vaultAddress !== null);
  // A wallet is the only way in on testnet, and locally any account may play (decision 0014).
  const entry: EntryPolicy = {
    ...DEFAULT_POLICY,
    allowAccountsWithoutWallet: config.allowAccountsWithoutWallet,
  };
  // Who may play beyond signing in (decision 0064): read by every signed-in route.
  app.decorate('access', {
    inviteOnly: config.betaInviteOnly,
    termsVersion: config.termsVersion,
  });
  registerAuthRoutes(app, { db, cache, config });
  registerBetaRoutes(app, { db, cache, config });
  registerWalletRoutes(app, { db, cache, config, chain });
  registerUsernameRoutes(app, { db, cache });
  // Only from a game whose player said yes, under an id that is nobody's (decision 0063).
  registerTelemetryRoutes(app, { db });
  registerPartyRoutes(app, { db, cache });
  registerChatRoutes(app, { db, cache });
  registerEconomyRoutes(app, { db, cache, entry });

  // Read once at boot rather than per request. The content is checked into the
  // repository and the asset's decimals never change; re-reading either on every
  // claim would be a file read and a query in the hot path for nothing.
  const catalogue = options.catalogue ?? (await loadCatalogue());
  const decimals = await assetDecimals(db);
  const contracts = options.contracts ?? (await loadContractBook(catalogue));
  registerRunRoutes(app, {
    db,
    cache,
    catalogue,
    contracts,
    accountMarkKey: config.accountMarkKey,
    entry,
    chain,
    clientRuns: config.clientRuns,
  });
  registerSinkRoutes(app, { db, cache, catalogue, decimals });
  registerChainRoutes(app, { db, cache, config, decimals });
  registerWithdrawalRoutes(app, { db, cache, config, chain, decimals });
  registerGoldRoutes(app, { db, cache, catalogue });
  // A character, of a class, its kit minted into the stash once (decision 0069).
  registerCharacterRoutes(app, { db, cache, catalogue });
  registerCraftingRoutes(app, { db, cache, catalogue, decimals });
  registerMarketRoutes(app, {
    db,
    cache,
    catalogue,
    decimals,
    accountMarkKey: config.accountMarkKey,
  });
  registerContractRoutes(app, {
    db,
    cache,
    contracts,
    caps: config.contractTokenCaps,
    decimals,
  });
  await registerInstances(app, options, entry, chain, catalogue, contracts);

  return app;
}

/**
 * Playing online with others (decision 0054): the launcher this machine starts instance servers
 * with, unless a test hands over its own, and nothing at all while no ticket secret is set.
 */
async function registerInstances(
  app: FastifyInstance,
  options: BuildOptions,
  entry: EntryPolicy,
  chain: ReturnType<typeof connectChain>,
  catalogue: Catalogue,
  contracts: ContractBook | null,
): Promise<void> {
  const { config, db, cache } = options;
  const settings = config.instances;
  let launcher: Launcher | null = options.launcher ?? null;
  if (launcher === null && settings !== null && settings.launcher === 'local') {
    launcher = new LocalLauncher({
      godot: settings.godot,
      gamePath: settings.gamePath,
      publicHost: settings.publicHost,
      ports: settings.ports,
      ticketSecret: settings.ticketSecret,
      apiUrl: settings.apiUrl,
      testHooks: settings.testHooks === true,
      onFailure: (instanceId, reason, output) =>
        app.log.warn({ instanceId, reason, output }, 'an instance server did not start'),
    });
    // A launcher that has just started holds no instance: any left from before it are over.
    const orphaned = await endOrphanedInstances(db, catalogue);
    if (orphaned > 0) app.log.warn({ orphaned }, 'ended instances left from before');
  }
  if (launcher !== null) {
    const started = launcher;
    started.onEnded((instanceId) => {
      endInstance(db, catalogue, instanceId).catch((error: unknown) =>
        app.log.warn({ err: error, instanceId }, 'could not mark an instance ended'),
      );
    });
    app.addHook('onClose', async () => started.close());
  }
  registerInstanceRoutes(app, {
    db,
    cache,
    catalogue,
    contracts,
    entry,
    chain,
    accountMarkKey: config.accountMarkKey,
    launcher,
    rules:
      settings === null || launcher === null
        ? null
        : {
            windowSeconds: settings.joinWindowSeconds,
            maxParties: settings.maxParties,
            floor: 1,
            ticketSecret: settings.ticketSecret,
          },
  });
}
