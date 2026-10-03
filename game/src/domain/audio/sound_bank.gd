class_name SoundBank
extends Resource
## Every sound the game can make, by name. The game asks for a cue by id and never names a
## file, so what anything sounds like is changed here alone.
##
## Creatures speak through their [member EnemyDefinition.voice]: a voice's cues are named
## [code]<voice>_alert[/code], [code]<voice>_attack[/code], [code]<voice>_hurt[/code] and
## [code]<voice>_death[/code]. See decision 0033.

const DEFAULT_PATH: String = "res://src/resources/audio/sound_bank.tres"

## What every voice must be able to say.
const VOICE_LINES: Array[StringName] = [&"alert", &"attack", &"hurt", &"death"]

@export var cues: Array[SoundCue] = []

var _by_id: Dictionary = {}


## The bank every scene plays from.
static func load_default() -> SoundBank:
	return load(DEFAULT_PATH) as SoundBank


## The cue called [param id], or null.
func cue(id: StringName) -> SoundCue:
	if _by_id.size() != cues.size():
		_by_id.clear()
		for each in cues:
			if each != null:
				_by_id[each.id] = each
	return _by_id.get(id, null)


## Whether it has a cue called [param id].
func has_cue(id: StringName) -> bool:
	return cue(id) != null


## The cue a creature with [param voice] makes for [param line], falling back to the generic
## creature when that voice has none.
func voice_cue(voice: StringName, line: StringName) -> SoundCue:
	var own: SoundCue = cue(StringName("%s_%s" % [voice, line]))
	return own if own != null else cue(StringName("creature_%s" % line))


## Problems that would leave something silent or play the wrong thing.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var seen: Dictionary = {}
	for each in cues:
		if each == null:
			problems.append("a cue is missing")
			continue
		problems.append_array(each.describe_problems())
		if seen.has(each.id):
			problems.append("two cues are called %s" % each.id)
		seen[each.id] = true
	for line in VOICE_LINES:
		if not seen.has(StringName("creature_%s" % line)):
			problems.append("no generic creature_%s to fall back on" % line)
	return problems
