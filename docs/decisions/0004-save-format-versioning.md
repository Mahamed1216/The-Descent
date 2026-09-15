# 0004: Versioned, atomic saves from the first commit

Date: 2026-09-15
Status: Accepted

## Context

The roadmap requires save versioning and recovery from interrupted saves in
Phase 6, and `CLAUDE.md` lists save migration among the systems that must have
automated tests. Retrofitting a version field onto an existing save format
means the first generation of saves cannot be identified or migrated.

## Decision

Stamp `save_version`, `build` and `saved_at_unix` into every save from the
first commit, and route all loads through a migration step, even while there is
only one version and nothing to migrate.

Write saves atomically: serialise to a temporary file, close it, then replace
the real slot. A crash during a write leaves the previous save intact rather
than a truncated file.

Refuse rather than guess:

| Situation | Result |
|---|---|
| File written by a newer build | `VERSION_TOO_NEW`, no data returned |
| Version older than the migration floor | `VERSION_UNSUPPORTED` |
| Unparseable, or no `save_version` | `CORRUPT` |

## Consequences

- A future format change adds one migration step and never edits earlier steps.
- A player who downgrades the game gets a clear refusal instead of a silently
  misread stash.
- This covers local convenience data only. Once the authoritative backend
  exists it owns stash, balances and extraction results, and a local file is
  never evidence of ownership or currency.
