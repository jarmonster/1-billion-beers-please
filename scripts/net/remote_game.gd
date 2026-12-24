# Host: stands for a minigame that runs on a friend's computer (Net.play). Looks like minigame.gd to the module that waits.
extends Node

signal finished(success: bool)

var id := ""
var ctx := {}
var result := {}
var overlay := true
var peer := 0
var number := 0
var threw := true
var _done := false
var _won := false

# Their result has arrived (or they are gone).
func over(ok: bool, r: Dictionary) -> void:
	if _done:
		return
	_done = true
	result = r
	Net.game_closed(number)
	Net.as_player(Net.player(peer), func() -> void: finished.emit(ok))
	queue_free()

func decided() -> bool:
	return false

func end(ok: bool) -> void:
	if not _done:
		Net.close_game(self, ok)

func give_up() -> void:
	end(false)
