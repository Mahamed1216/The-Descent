# Launching the closed beta

What is ready, what only the owner can do, and the steps from a rented server to invited players. Written 8 October 2026 with the beta track: builds (0061), hosting (0062), telemetry and crash reports (0063), and the door (0064). The whole of it was rehearsed on the development machine (decision 0065).

The closed beta has no token of any value and no real money anywhere. Nothing here authorises a mainnet deployment, a token sale or a liquidity launch.

## The launch date

**On 8 October 2026 the owner set a public launch for Friday 16 October 2026.** The launch trailer (`trailer/the_descent_launch_trailer.mp4`) announces it.

**The token has no launch date.** None is authorised (`CLAUDE.md`), and the token is not yet on testnet. The trailer says "Built for Robinhood Chain", which is no longer true: the token moved to Solana (decision 0075). Re-cut that line before showing it again.

A public launch, open to anyone, needs more than the closed beta did, and all of it by the 16th:
- **Everything in "What only the owner can do"** below.
- **A lawyer's reading of the terms and the privacy notice.** The Phase 12 plan requires it before any public test, and the owner chose a public launch knowing it.
- **`BETA_INVITE_ONLY=0`** in `deploy/beta.env`, if anyone may sign up rather than only those with a code. The door then asks only for the terms.
- **The age**, settled by counsel, and the other two choices in decision 0064.

## What only the owner can do

| | What | Why |
|---|---|---|
| 1 | Rent a server: 4 cores or more, 8 GB of memory, 60 GB of disk, Ubuntu 24.04, a public IPv4 address | One server runs the whole beta. Each instance server wants about a core under load (decision 0059) |
| 2 | Buy a domain, and point an `A` record at the server | Caddy gets its certificate for it |
| 3 | Open the firewall: TCP 22, 80 and 443; UDP `INSTANCE_PORT_FIRST`–`INSTANCE_PORT_LAST` (17100–17119) | 80 and 443 for HTTPS; the UDP range for instance servers, one port per instance at once |
| 4 | Fill in the two blanks in [`terms.html`](../services/game-api/public/beta/terms.html) and [`privacy.html`](../services/game-api/public/beta/privacy.html): a contact address, and the hosting company | Players must be able to reach the team, and know who stores their data |
| 5 | Choose where players download the game: a restricted itch.io page (free), or a Steam playtest (needs a Steamworks account) | The zips have to live somewhere |
| 6 | Optional: a code-signing certificate | Without one, Windows warns about an unknown publisher |
| 7 | Before anybody outside friends plays: a lawyer reads the terms and the privacy notice, and settles the age | Both are drafts by the team. The age is 18 until counsel says otherwise |
| 8 | Approve the three choices in decision 0064 | No wallet in the closed beta; the age; the drafts |

## The steps

### 1. Build the game, on the development machine

```powershell
.\scripts\build_client.ps1 -ApiUrl https://beta.example.com
```

This writes `exports/0.1.0-release/` with `TheDescent-0.1.0-windows.zip`, `TheDescent-0.1.0-linux.zip` and `SHA256SUMS.txt`. The Linux folder beside them is what the server runs instance servers from.

### 2. Put the repository and the Linux build on the server

```bash
git clone <the repository> descent && cd descent
# and copy exports/0.1.0-release/linux/ from the development machine into the same place:
scp -r exports/0.1.0-release/linux server:descent/exports/0.1.0-release/
```

Install Docker Engine with its compose plugin, from Docker's own instructions for Ubuntu.

### 3. Settings and secrets

```bash
cp deploy/beta.env.example deploy/beta.env
chmod 600 deploy/beta.env
openssl rand -hex 32   # once for each secret: POSTGRES_PASSWORD, INSTANCE_TICKET_SECRET,
                       # ACCOUNT_MARK_KEY, METRICS_TOKEN
```

Fill in `DESCENT_DOMAIN`, `PUBLIC_ORIGIN` (`https://` and the domain), `INSTANCE_PUBLIC_HOST` (the domain or the address), `CLIENT_DOWNLOAD_URL` and the secrets. Nothing in it goes into git, and no wallet key goes in it at all.

### 4. Start it

```bash
docker compose -f deploy/compose.yaml --env-file deploy/beta.env up -d --build
curl https://beta.example.com/ready        # {"status":"ready"}
curl https://beta.example.com/terms        # the terms page
```

The first start migrates the database, gets the certificate, and takes the first backup.

### 5. Invite players

```bash
docker compose -f deploy/compose.yaml --env-file deploy/beta.env exec api \
  node dist/admin.js invites:create --count 20 --uses 1 --days 30 --note "first wave"
```

The codes are printed once, and only their hashes are kept. Send each player the zip and a code. On first start the game asks them for:
1. the terms, with their age;
2. the code;
3. whether it may send crash reports.

## Running it

Every command below starts with `docker compose -f deploy/compose.yaml --env-file deploy/beta.env`.

| To | Run |
|---|---|
| See it is healthy | `ps`, and `curl https://<domain>/ready` |
| Read the service's log | `logs -f api` |
| Read reports, newest first | `exec api node dist/admin.js reports:list` (`reports:review <id>` once dealt with) |
| Suspend a player | `exec api node dist/admin.js account:suspend <name> --reason "..." --days 7` (`account:restore <name>` lifts it) |
| Read crashes players chose to send | `exec api node dist/admin.js crashes:list` |
| See codes, or withdraw one | `exec api node dist/admin.js invites:list` and `invites:withdraw <id>` |
| Read the metrics | `exec api sh -c 'wget -qO- --header "Authorization: Bearer $METRICS_TOKEN" http://127.0.0.1:8080/metrics'` |
| Take a backup now | `exec backup sh /backup.sh --once` |
| Copy backups off the server | `cp backup:/backups ./backups-copy`, then move them somewhere else |

### Restoring a backup

```bash
docker compose ... stop api
docker compose ... exec -T postgres pg_restore --clean --if-exists -U descent -d descent < descent-YYYYMMDD-HHMMSS.dump
docker compose ... start api
```

Migrations only move forward. Restoring a dump from before an upgrade means going back to that build's image too.

### A new build

1. Raise `config/version` in `game/project.godot` and `GameVersion.BUILD` together. `project_config_test` holds them equal.
2. Build with `build_client.ps1`, upload the zips, and copy the new Linux folder to the server.
3. Set `DESCENT_BUILD` to the new build, then `up -d --build`. The old image stays tagged `descent/beta-host:<old build>`, to go back to.
4. Once players have it, raise `MIN_CLIENT_BUILD`. Older builds are then told to update, with `CLIENT_DOWNLOAD_URL`.

### Before each release

On the development machine, with the stack running locally (`deploy/rehearsal.env`, `DESCENT_DOMAIN=localhost`):

```powershell
.\scripts\build_client.ps1 -ApiUrl https://localhost
.\scripts\build_client.ps1 -ApiUrl https://localhost -DebugBuild -Platforms Windows
node deploy/rehearse.mjs
```

It runs 25 checks across the whole beta and must end with "The rehearsal passed."

## What is not there yet

- **One server.** If it fails, the beta is down until it is rebuilt from a backup.
- **Backups on the same machine** until they are copied off.
- **No macOS build.** The voice library has no macOS binary.
- **No moderation policy:** what a report leads to, who decides, and how a player appeals. That is the owner's to write (decision 0057).
- **No wallet, deposits or withdrawals** in the closed beta. They need the testnet deployment (10b), which waits on the owner's wallet.
- **Headroom:** eighteen players an instance on four cores, with a thin margin. Enough for a closed beta, and 12j's to widen.
