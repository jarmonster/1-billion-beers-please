# Not a job: hotspots that put a beer, long drink or cigarette into the player's hand (drinks right, cigarette left).
# Beer in every hall fridge, beer / long drink at the bar's "TakeBeer" / "TakeLong" nodes, cigarettes from the pack.
# With that hand already full (the kitchen key fills the left one), a beer or cigarette goes into the inventory (inventory.gd).
extends Node

const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Character = preload("res://scripts/character/character.gd")
const Props = preload("res://scripts/props/jobs.gd")

var random := false
var jobs: Node
var _t := 0.0

func setup(j: Node) -> void:
	jobs = j

func can_start(_id: String) -> bool:
	return false

func start(_id: String) -> void:
	pass

func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = 1.0
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if not is_instance_valid(n) or n.has_meta("pickups"):
			continue
		match n.get_meta("type", ""):
			"hall_fridge":   # a bit bigger than the fridge, so the ray finds it before the collider
				_spot(n, Vector3(0.74, 1.7, 0.75), Vector3(0, 0.95, 0.03), "beer", "Take a beer")
			"cig_pack":
				_spot(n, Vector3(0.22, 0.2, 0.22), Vector3(0, 0.08, 0), "cig", "Take a cigarette")
			"bar_l":
				var beer := n.find_child("TakeBeer", true, false) as Node3D
				var long := n.find_child("TakeLong", true, false) as Node3D
				if beer != null:
					_spot(beer, Vector3.ONE * 0.3, Vector3.ZERO, "beer", "Take a beer", true)
				if long != null:
					_spot(long, Vector3.ONE * 0.3, Vector3.ZERO, "long", "Take a long drink", true)
		n.set_meta("pickups", true)

func _spot(parent: Node3D, size: Vector3, offset: Vector3, kind: String, hint: String, bar := false) -> void:
	Hotspot.make(parent, size, offset, _take.bind(kind, bar), hint)

func _take(kind: String, bar := false) -> void:
	var player := Net.who()
	if player == null or jobs.busy:
		return
	if str(player.get("_mode")) == "two":
		_flash("Your hands are full")
		return
	var dry: Node = jobs.modules.get("restock_bar")
	if bar and dry != null and dry.is_dry(kind):
		_flash("The bar is empty")
		return
	var fridge := jobs.get_node_or_null("fridge_job")
	if kind == "beer" and not bar and fridge != null and fridge.get("empty") == true:
		_flash("The fridge is empty")
		return
	var full: bool = not player.can_smoke() if kind == "cig" else player.held != null
	if full:
		var inv := jobs.get_node_or_null("inventory")   # (for a friend it passes the word on to their computer)
		if kind != "long" and inv != null:
			if inv.pack(kind) and kind == "cig" and player.keys.has("kitchen"):
				_flash("Cigarette pocketed. " + player.no_smoke_why())
		else:
			_flash("Your hands are full")
		return
	var n: Node3D
	if kind == "cig":
		n = Character.make_item("cigarette")
	else:
		n = Catalog.make("beer_bottle") if kind == "beer" else Catalog.make("long_drink", [Props.COLA, Props.CLEAR].pick_random())
	n.set_meta("item", kind)
	player.hold(n)

func _flash(text: String) -> void:
	Net.flash(Net.who(), text, 1.5)
