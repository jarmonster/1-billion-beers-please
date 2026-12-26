# FLATTASTIC: the flat's chore app, what the phone shows instead of Nico's chat to somebody who skipped the tutorial's
# lesson. Drawing only: the rows are the coach's (rows with "done" are chores, the others buttons), input stays in
# phone.gd. White and coral, on purpose nothing like the chat.
extends RefCounted

const CORAL := Color(1.0, 0.40, 0.36)
const BLUSH := Color(1.0, 0.91, 0.89)
const CARD := Color(0.955, 0.955, 0.965)
const EDGE := Color(0.84, 0.84, 0.87)
const INK := Color(0.16, 0.15, 0.20)
const GREY := Color(0.50, 0.50, 0.55)
const SAID := 4          # lines of Nico in the strip at most
const FOOT := 10.0       # phone.gd's footer

static func draw(phone: Node, on: Control, screen: Rect2, rows: Array, pick: int) -> void:
	var o := screen.position
	var w := screen.size.x
	var f := ThemeDB.fallback_font
	on.draw_rect(screen, Color.WHITE)
	# header and progress
	var done := 0
	var total := 0
	for r: Dictionary in rows:
		if r.has("done"):
			total += 1
			done += int(r.done)
	for dx in 2:   # twice, a pixel apart: bold
		on.draw_string(f, o + Vector2(5 + dx, 12), "FLATTASTIC", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CORAL)
	if total > 0:   # the quick lobby's list has no chores
		var count := "%d/%d done" % [done, total]
		phone._put(on, o.x + w - phone._width(count) - 4, o.y + 11, count, GREY)
		phone._box(on, Rect2(o.x + 5, o.y + 16, w - 10, 4), BLUSH, 2)
	if done > 0:
		phone._box(on, Rect2(o.x + 5, o.y + 16, maxf(4.0, (w - 10) * done / total), 4), CORAL, 2)
	# Nico's last line, along the bottom
	var said := ""
	var list: Array = phone._chats[phone._pinned].msgs
	for i in range(list.size() - 1, -1, -1):
		if not list[i].me:
			said = str(list[i].text)
			break
	var typing: bool = phone._typing == phone._pinned
	var tw := w - 29.0
	var high := 0.0 if said == "" else f.get_multiline_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, tw, 8).y
	var strip_h := maxf(22.0, minf(high, f.get_height(8) * SAID) + 5.0)
	if said == "" and not typing:
		strip_h = 0.0   # nobody to quote
	var strip := Rect2(o.x, screen.end.y - FOOT - strip_h, w, strip_h)
	if strip_h > 0.0:
		on.draw_rect(strip, BLUSH)
		on.draw_rect(Rect2(strip.position, Vector2(w, 1)), CORAL)
		phone._portrait(on, strip.position + Vector2(4, 3), phone._pinned)
		if typing:
			phone._dots(on, strip.position + Vector2(27, 11))
		else:
			on.draw_multiline_string(f, strip.position + Vector2(24, 11), said, HORIZONTAL_ALIGNMENT_LEFT, tw, 8, SAID, INK)
	# the cards
	var top := o.y + (24.0 if total > 0 else 18.0)
	var room := strip.position.y - top - 2.0
	var at: Array[float] = []
	var sum := 0.0
	for r: Dictionary in rows:
		sum += 10.0 if r.has("section") else 0.0
		at.append(sum)
		sum += 14.0
	if rows.is_empty():
		return
	var scroll := clampf(at[pick] - room * 0.5, 0.0, maxf(sum - room, 0.0))
	for i in rows.size():
		var r: Dictionary = rows[i]
		var y := roundf(top + at[i] - scroll)
		if r.has("section") and y - 10.0 >= top - 1.0 and y <= top + room:
			phone._put(on, o.x + 5, y - 2, str(r.section).to_upper(), CORAL, w - 16)
		if y < top - 1.0 or y + 13.0 > top + room + 1.0:
			continue
		var chosen := i == pick
		var card := Rect2(o.x + 4, y, w - 12, 12)
		phone._box(on, card.grow(1), CORAL if chosen else EDGE, 4)
		phone._box(on, card, BLUSH if chosen else (CARD if r.has("done") else Color.WHITE), 3)
		if r.has("done"):
			var tick := Rect2(card.position + Vector2(3, 2), Vector2(8, 8))
			on.draw_rect(tick, CORAL if r.done else GREY)
			if r.done:
				on.draw_polyline(PackedVector2Array([tick.position + Vector2(1.5, 4), tick.position + Vector2(3.5, 6), tick.position + Vector2(6.5, 2)]), Color.WHITE, 1.0)
			else:
				on.draw_rect(tick.grow(-1), Color.WHITE)
			phone._put(on, card.position.x + 15, y + 9, str(r.label), GREY if r.done else INK, card.size.x - 18)
		else:
			phone._put(on, card.position.x + 4, y + 9, str(r.text), GREY if r.get("off", false) else (CORAL if not chosen else INK), card.size.x - 8)
	# more above / below
	if scroll > 0.0:
		phone._put(on, o.x + w - 6, top + 7, "^", GREY)
	if scroll < sum - room:
		phone._put(on, o.x + w - 6, top + room, "v", GREY)
