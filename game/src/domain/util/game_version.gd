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
const SAVE_FORMAT_VERSION: int = 1

## Oldest save format this build can still migrate forward.
const MIN_SUPPORTED_SAVE_VERSION: int = 1
