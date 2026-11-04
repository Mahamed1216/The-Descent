class_name GameVersion
extends RefCounted
## Central version constants.
##
## [constant SAVE_FORMAT_VERSION] is independent of the build version. Raise it
## only when the on disk save layout changes, and add a matching migration step
## in [code]SaveService[/code]. Saves are never silently discarded.

## Build version, mirrored from the [code]application/config/version[/code]
## project setting.
const BUILD: String = "0.1.0"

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
##
## v4 gave items identity. Before it two items with the same roll were
## indistinguishable, which cost an insurance policy its binding the moment the
## game restarted. An id cannot be recovered from a file that never held one, so
## a v3 item is minted a fresh one as it loads: the item is the same item, it
## simply starts being able to say which one it is.
##
## v5 added the re-roll count, so the two-per-item cap survives a save. A v4
## item has spent none, which is the only thing that can honestly be assumed
## about an item from before re-rolls existed.
##
## v6 added gold, banked on the profile and carried by a run, and marked the items a
## run is issued rather than finds. A v5 profile has no gold, because there was none
## to earn, and none of its items was issued, because nothing was.
##
## v7 added the character (decision 0069): its class, and the kit marked with it. A v6
## profile has no character, and the camp asks for one; none of its items is a kit.
const SAVE_FORMAT_VERSION: int = 8

## Oldest save format this build can still migrate forward.
const MIN_SUPPORTED_SAVE_VERSION: int = 1
