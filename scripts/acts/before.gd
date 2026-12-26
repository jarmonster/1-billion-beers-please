# Act "before": its tasks besides the furniture (see acts.gd). STUB, wave 2 writes it.
extends Node

var acts: Node

func setup(a: Node) -> void:
	acts = a

func todo() -> Array:
	var all: Array = acts.haul.pieces.values()
	return [{"id": "furniture", "text": "Furniture", "n": all.filter(func(p: Dictionary) -> bool: return p.done).size(), "of": all.size()}]

func done() -> float:
	return float(todo()[0].n) / float(todo()[0].of)

func finish() -> void:
	acts.to_party(done(), {"beer": true, "long": true})
