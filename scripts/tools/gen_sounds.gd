# Writes the sounds made by code to sounds/gen/<name>.wav, so that the game only has to read them (see sfx.gd).
# usage: godot --headless --path . -s res://scripts/tools/gen_sounds.gd [-- <name> ...]   (no names: all)
extends SceneTree

func _process(_dt: float) -> bool:   # first frame: the autoloads exist by now
	var sfx: GDScript = load("res://scripts/sfx.gd")
	var item: GDScript = load("res://scripts/jobs/item_get.gd")
	var make := {"thud": sfx._make_thud.bind(false), "thud_soft": sfx._make_thud.bind(true), "smash": sfx._make_smash,
		"water": sfx._make_water, "sob": sfx._make_sob, "sniff": sfx._make_sniff, "heart": sfx._make_heart,
		"siren": load("res://scripts/party/police.gd")._make_siren,
		"siren_ambulance": load("res://scripts/party/ambulance.gd")._make_siren}
	for which: String in ["full", "short", "back"]:
		make["fanfare_" + which] = item._synth.bind(which)
	for i in 3:
		make["thunder_%d" % (i + 1)] = sfx._make_thunder.bind(i + 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://sounds/gen"))
	var names := OS.get_cmdline_user_args()
	for n: String in make:
		if names.is_empty() or n in names:
			var made: AudioStreamWAV = make[n].call()
			var err := made.save_to_wav("res://sounds/gen/%s.wav" % n)
			var back: AudioStreamWAV = sfx._read_gen(n)
			print(n, " ", error_string(err), " ", made.data.size(), " same: ", back.data == made.data and back.mix_rate == made.mix_rate and back.format == made.format and back.stereo == made.stereo)
	return true
