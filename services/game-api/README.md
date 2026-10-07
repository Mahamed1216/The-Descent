# game-api

The authoritative backend for The Descent.

Phase 9 of the roadmap. This service owns what the client may not: identity,
the stash, the balance, the ledger, loot minting and extraction results. The
acceptance criterion for the phase is **the client cannot manufacture loot or
alter its own balance**.

## The rule everything else rests on

> **The account id comes from the session, never from the request.**

There is no field anywhere in this API through which a player can name another
account. `requireSession` in `src/auth/sessions.ts` is the only thing that ever
sets an account id on a request, and it reads it from Redis under a token that
would have to be stolen rather than guessed. Every query is scoped to it.

Two more, applied without exception:

- **The client proposes, the server disposes.** A client may say "I opened a
  container" or "put this at 3,4". It may never say what the container held or
  what anything is worth.
- **The ledger is append-only at the database privilege level**, so rewriting
  history is not something this service is capable of doing wrong. (9c.)

## Running it

```bash
docker compose up -d     # PostgreSQL on 55432, Redis on 56379
npm install
npm test                 # against those, not against fakes
npm run dev
```

Ports are offset from the defaults so this never fights a PostgreSQL or Redis
already on the machine.

Configuration comes from the environment; see `.env.example` at the repository
root for the names. There are no production defaults, and the process refuses
to start rather than guess. `DESCENT_ENV=mainnet` is not an accepted value: no
mainnet deployment is authorised, and refusing to boot is a better guard than a
comment saying so.

## Why these dependencies

`CLAUDE.md` asks for a reason per dependency.

| | |
|---|---|
| `fastify` | The "minimal API framework" the architecture document asks for. Its JSON Schema validation is the input boundary, not a convenience. |
| `@fastify/rate-limit` | Rate limiting sensitive endpoints is required by both the architecture and the token documents. |
| `pg` | The PostgreSQL driver. Plain SQL, no ORM: the security properties of this schema are database constraints, and a tool that generates schema from model classes hides the lines doing that work. |
| `ioredis` | Sessions and, from 9e, rate limit buckets. |
| `@prometheus-io/client` | `/metrics`. Observability is named in the phase. |
| `typescript`, `tsx`, `vitest`, `prettier`, `@types/*` | Build, run, test and format. |

No dotenv: Node reads `.env` itself.

## Layout

```
migrations/   plain SQL, forward only, applied in filename order
content/      content the service owns: contracts.json, the contract board's pool, and
              names.json, the words a username may not use (decision 0052)
src/
  config.ts       environment, validated loudly at boot
  db.ts           pool, and the transaction helper every write uses
  redis.ts        sessions
  migrate.ts      the runner, with an advisory lock
  server.ts       the app, built separately so tests can hold one
  auth/           tokens, sessions, and the three device endpoints
  accounts/       usernames (decision 0052) and related-account marks (decision 0044)
  instances/      PLAY, tickets, the instance launcher and what instances report (0054)
  economy/        the token ledger, entry, sinks, and gold
  runs/           runs, declared floors, claims, settlement, the stash
  contracts/      the daily and weekly board, progress, and payouts (decision 0037)
  crafting/       reagents, capped supplies, and the crucible's attempts (decision 0039)
  observability.ts  /health, /ready, /metrics
test/           integration tests against real PostgreSQL and Redis
```

## Testing

There is no mocking library, matching the Godot half of the repository, which
has none either. It matters more here: unique constraints, foreign keys and
table grants are a good half of what makes this service trustworthy, and a fake
database would wave every one of them through.
