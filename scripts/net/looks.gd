# The looks to choose from in the lobby: number -> template, the same on every computer (only the number is sent).
extends RefCounted

const Templates = preload("res://scripts/character/templates.gd")
const COUNT := 16
const SEEDS := 7301

static func look(i: int) -> Dictionary:
	return Templates.seeded_avatar(SEEDS + posmod(i, COUNT), i % 2 == 0)
