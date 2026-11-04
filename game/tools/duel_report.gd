extends SceneTree
## Fights every class against every other and writes what came of it (decision 0073): the share
## each wins against each, how long the duels take, the lopsided pairings and any class that beats
## all the rest, as `duels.md` and `duels.json`.
##
## Headless is fine: nothing is drawn.
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/duel_report.gd -- --output-dir=<folder> [--duels=200] [--seed=1]

var _output_dir: String = "user://duel_report"
var _duels: int = 200
var _seed: int = 1


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
		elif argument.begins_with("--duels="):
			_duels = maxi(2, argument.trim_prefix("--duels=").to_int())
		elif argument.begins_with("--seed="):
			_seed = argument.trim_prefix("--seed=").to_int()
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_output_dir)
	var started: int = Time.get_ticks_msec()
	var table: DuelTable = DuelTable.play(ClassRoster.shipped(), _duels, _seed)
	var seconds: float = float(Time.get_ticks_msec() - started) / 1000.0
	var lines: PackedStringArray = PackedStringArray()
	lines.append("# Duels, %d a pairing, seed %d" % [_duels, _seed])
	lines.append("")
	lines.append(table.to_markdown())
	lines.append("")
	lines.append("| pairing | seconds | draws |")
	lines.append("|---|---|---|")
	for first in table.classes:
		for second in table.classes:
			if first.id <= second.id:
				(
					lines
					. append(
						(
							"| %s v %s | %.1f | %d%% |"
							% [
								first.display_name,
								second.display_name,
								table.mean_seconds(first.id, second.id),
								roundi(table.draw_share(first.id, second.id) * 100.0),
							]
						)
					)
				)
	lines.append("")
	var dominant: Array[StringName] = table.dominant()
	lines.append("Dominant: %s" % ("none" if dominant.is_empty() else ", ".join(dominant)))
	for entry in table.lopsided():
		lines.append("Lopsided: %s beats %s %d%%" % [entry[0], entry[1], roundi(entry[2] * 100.0)])
	lines.append("")
	lines.append("Fought in %.1f s." % seconds)
	var report: String = "\n".join(lines)
	var markdown: FileAccess = FileAccess.open("%s/duels.md" % _output_dir, FileAccess.WRITE)
	markdown.store_string(report + "\n")
	markdown.close()
	var data: FileAccess = FileAccess.open("%s/duels.json" % _output_dir, FileAccess.WRITE)
	data.store_string(JSON.stringify(table.to_dictionary(), "  ", true))
	data.close()
	print(report)
	quit(0)
