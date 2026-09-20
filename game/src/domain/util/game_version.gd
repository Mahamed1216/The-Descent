class_name GameVersion
extends RefCounted
## Central version constants.
##
## [constant SAVE_FORMAT_VERSION] is independent of the build version. Raise it
## only when the on disk save layout changes, and add a matching migration step
## in [code]SaveService[/code]. Saves are never silently discarded.

## Build version, mirrored from the [code]application/config/version[/code]
## project setting.
const BUILD: String = "0.0.1"

## Current on disk save format. Raise together with a migration.
##
## v2 added the persistent profile: the stash, the local currency balance, the
## insurance policies in force, and the ids of runs already settled. A v1 file
## predates all of it and is migrated forward with an empty profile rather than
## being rejected, because a v1 build could not save anything a player would
## miss losing.
##
## v3 added the immutable currency ledger and the opening balance it starts
## from. A v2 file has a real balance and no history explaining it, so migration
## records that balance as the opening one rather than inventing entries: the
## audit then holds from the first Phase 8 transaction onward, which is the most
## that can honestly be claimed about currency earned before there was a ledger
## to write it in.
const SAVE_FORMAT_VERSION: int = 3

## Oldest save format this build can still migrate forward.
const MIN_SUPPORTED_SAVE_VERSION: int = 1
