# Player side of rage_cage; everything shared is in table_minigame.gd. Nobody wins or loses: leaving is always fine.
extends "res://scripts/minigames/table_minigame.gd"

func _init() -> void:
	super()
	prop_type = "rage_cage"
	game_script = "res://scripts/games/cage_game.gd"
	title = "RAGE CAGE"
	rules = "Bounce it into your cup, then it moves left"

func status() -> String:
	return "Middle cups: %d   you got stacked: %d" % [game.middle_left(), game.stacked[game.mine]]

func can_throw() -> bool:
	return game.can_human_throw()

func over_text(_won_: bool) -> String:
	return "LAST CUP GONE!"

# However it ends: true if the player has thrown at all. The fun of the round shows up over the meter in one go.
func end(_success: bool) -> void:
	if _done:
		return
	var took_part := false
	if _seat >= 0 and is_instance_valid(game):
		took_part = game.played
		result["fun"] = game.fun_got   # leaving the table clears it (night_log.gd)
		var party := get_tree().get_first_node_in_group("party")
		if party != null and not took_part and not Net.client():   # got up before the first throw: the stacks of that time cost nothing
			party.aura = minf(party.aura + party.AURA_LOSS.stacked * game.stacked[game.mine], 100.0)
		if party != null and game.fun_got >= 0.5:
			party.changed.emit("fun", game.fun_got)
	super.end(took_part)
