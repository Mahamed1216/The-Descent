# 0062: Hosting the beta

Date: 2026-10-08
Status: Accepted. Milestone B2 of the beta track.
- **Rehearsed** on this machine in Docker: the whole stack, HTTPS, and an instance server started inside it.
- **Waiting on the owner:** the real server, its domain and its payment.

## Context

The service ran on a developer's machine, beside the game's own engine, which it started instance servers with. Nothing was deployed:
- no server, domain or HTTPS;
- no database or backups to trust;
- no secret store;
- no way to start instance servers anywhere but a checkout of the repository.

A closed beta needs one server that strangers can reach, held to every rule that guards players.

## Decision

### One server, five containers

[`deploy/compose.yaml`](../../deploy/compose.yaml) runs the whole beta on one machine:

| Container | What it is |
|---|---|
| `caddy` | HTTPS for the domain, with a certificate from Let's Encrypt it renews itself. It answers `/metrics` with 404 from outside, and adds HSTS, `nosniff` and `no-referrer` |
| `api` | The service, built with the game exported for Linux, from which its launcher starts an instance server for each instance |
| `postgres` | What players own; only the API reaches it |
| `redis` | Sessions and rate limits, kept on disk so a restart signs nobody out |
| `backup` | A `pg_dump` every day, written whole or not at all, kept fourteen days |

**Players reach two things:** HTTPS on 443 through Caddy, and the instance servers' UDP ports, which go straight to the API's container. Nothing else is published.

**Settings:**
- They come from `deploy/beta.env`, which git ignores. [`deploy/beta.env.example`](../../deploy/beta.env.example) lists them.
- The owner makes each secret on the server with `openssl rand -hex 32`.
- No wallet key goes anywhere near it: the beta runs no chain.

### The host image

[`deploy/host/Dockerfile`](../../deploy/host/Dockerfile) builds the service on Debian, not Alpine, because Godot's Linux builds need glibc. Into it goes the Linux build from `exports/<version>-release/linux`, which `scripts/build_client.ps1` makes (decision 0061).

The service's own Dockerfile carries neither its `content/` nor the item schemas in `shared/`. CI builds that image but never runs it, so the gap went unnoticed. The host image carries both, and it is the one to deploy.

### Running the game exported, headless

Three things stood between an exported build and an instance server, and the rehearsal found each one:
1. **No scene from the command line.** Godot's release builds refuse a scene named there ("compiled without support for path overrides"). The host image makes the instance server its copy's main scene in `override.cfg`, and the launcher names no scene to an exported build (`INSTANCE_GAME_PATH=none`).
2. **Lines held back.** A release build keeps what it prints in a buffer until it fills, when nothing is watching a terminal. The launcher waits to read `INSTANCE READY`, and never did. The same `override.cfg` sets `run/flush_stdout_on_print`.
3. **Every instance server signed in as a player.** The launcher hands each server the service's address for its reports, and the game's own `GameApi` took that address as its server. Each instance therefore registered a device account of its own as it started, and spent the sign-up rate limit. That was true before the beta too. A process holding an instance credential now never signs in (`GameApi.INSTANCE_TOKEN_VARIABLE`).

The launcher was also changed:
- **It reports a failed start.** It tells the service why a server never started, with the last of what it printed. The log says "an instance server did not start". Before, the service only answered `unavailable`, and why was lost.
- **A missing binary can no longer crash the service.** One that could not be run raised an error nothing heard, which would have brought the whole service down.

### `beta`, a public environment without a chain

`DESCENT_ENV=beta` is a new environment. It is **as strict as testnet** in everything that guards players:
- a mark key of its own;
- `https` for where players sign in;
- no test hooks;
- no players declaring their own floors;
- no `/metrics` without its token;
- a download address that is https.

It needs no chain. A wallet, if one is linked, is a testnet wallet.

**For the owner:** with no token deployed for anybody to hold, the beta admits the accounts it invites without a wallet. That is decision 0064. Testnet still needs a wallet.

Proxies are trusted one hop: only Caddy's word on a player's address is taken.

## Rehearsal

The stack was built and run locally with throwaway secrets, `DESCENT_DOMAIN=localhost`, and Caddy's own local certificate:
- Migrations ran, and the content, schemas and pages loaded.
- `https://localhost/ready` answered through Caddy; `/metrics` from outside was 404; the security headers were there.
- The backup container wrote `descent-20261008-131441.dump` on start.
- The Linux game ran in the image.
- **The end-to-end check:** a device registered, chose a name, and asked to play. The service started an instance server inside the container, on UDP 17100, and handed back a seat and a ticket.

The game joining that seat is the dress rehearsal's (B4).

## Tests

| Suite | What it covers |
|---|---|
| `config.test.ts` (10) | **A beta server:** starts with what it needs and no chain, on the testnet's chain id, with an exported game and no project; refuses to start without its own mark key, or an https origin; refuses test hooks and client runs, mainnet and any chain but the testnet, a non-https download address, and a minimum that is no build; admits invited accounts without a wallet, which testnet does not. **The environment itself:** refuses `mainnet` and anything unknown; only beta and testnet are public |
| `launcher.test.ts` (4) | An exported build is named no project and no scene; a checkout gets both; the secret and the credential never go on the command line; a server that cannot start is reported with why, its port is given back, and the service lives on |
| `client_build_test.gd` (+1) | An instance server never signs in as a player |

**Deliberate breaks:** two were made, and each was caught:
- the launcher's error unheard: the test failed, with Vitest reporting the very unhandled error that would have stopped the service;
- a beta server allowed test hooks.

## Consequences

- **One machine is the whole beta.** If it goes down, so does the beta. The backups are on that same machine until the owner copies them off.
- **Instance servers run as fast as they can between ticks.** They ran at about 145 frames a second when empty. Capping that is 12j's to measure, beside the rest of the headroom work.
- **Moving the server means rebuilding nothing.** Change the DNS, `PUBLIC_ORIGIN` and `INSTANCE_PUBLIC_HOST`, and edit `override.cfg` in the build.
- **For the owner:**
  - a server, with four or more cores and 8 GB, and a public address;
  - a domain;
  - a firewall open on 80, 443 and the UDP range.

  `docs/BETA_LAUNCH.md` walks through it.
