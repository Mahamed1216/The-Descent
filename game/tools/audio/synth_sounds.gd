extends SceneTree
## Writes the sounds made in code ([SoundSynth]) to assets/audio/synth, where the sound bank
## finds them. Re-run after changing how one is made:
##
##     Godot --headless --path game --script res://tools/audio/synth_sounds.gd

const OUT: String = "res://assets/audio/synth/"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_save("fire_loop", SoundSynth.fire_loop(), true)
	_save("rift_hum", SoundSynth.rift_hum(), true)
	_save("gas_hiss", SoundSynth.gas_hiss(), false)
	quit()


func _save(name: String, samples: PackedFloat32Array, loops: bool) -> void:
	var path: String = ProjectSettings.globalize_path(OUT + name + ".wav")
	var error: Error = SoundSynth.to_stream(samples, loops).save_to_wav(path)
	print("wrote %s (%s)" % [path, error_string(error)])
