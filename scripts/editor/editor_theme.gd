# Code-built UI theme for the editor: dark translucent panels, rounded corners, one warm accent.
extends RefCounted

const ACCENT := Color(0.98, 0.69, 0.28)
const ACCENT_DIM := Color(0.98, 0.69, 0.28, 0.2)
const BG := Color(0.07, 0.075, 0.09, 0.9)
const BG_FIELD := Color(0.04, 0.045, 0.055, 0.85)
const BG_BTN := Color(0.17, 0.175, 0.2, 1.0)
const BG_HOVER := Color(0.24, 0.245, 0.28, 1.0)
const TEXT := Color(0.9, 0.9, 0.93)
const TEXT_DIM := Color(0.6, 0.61, 0.67)
const BORDER := Color(1, 1, 1, 0.09)
const DARK := Color(0.1, 0.07, 0.02)

static func box(bg: Color, radius := 8, border := Color(0, 0, 0, 0), bw := 0, mx := 10, my := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(bw)
	s.border_color = border
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	s.anti_aliasing = true
	return s

static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	var empty := StyleBoxEmpty.new()
	# Labels
	t.set_color("font_color", "Label", TEXT)
	t.set_type_variation("HeadingLabel", "Label")
	t.set_color("font_color", "HeadingLabel", ACCENT)
	t.set_font_size("font_size", "HeadingLabel", 14)
	t.set_type_variation("DimLabel", "Label")
	t.set_color("font_color", "DimLabel", TEXT_DIM)
	t.set_font_size("font_size", "DimLabel", 14)
	t.set_type_variation("TitleLabel", "Label")
	t.set_color("font_color", "TitleLabel", ACCENT)
	t.set_font_size("font_size", "TitleLabel", 20)
	# Panels
	t.set_stylebox("panel", "PanelContainer", box(BG, 12, BORDER, 1, 12, 10))
	t.set_stylebox("panel", "Panel", box(BG, 12, BORDER, 1))
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", box(Color(1, 1, 1, 0.045), 8, BORDER, 1, 10, 8))
	t.set_stylebox("panel", "PopupPanel", box(Color(0.09, 0.095, 0.115, 1.0), 10, BORDER, 1, 10, 10))
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 8)
	t.set_constant("h_separation", "GridContainer", 10)
	t.set_constant("v_separation", "GridContainer", 8)
	# Buttons
	for ty in ["Button", "OptionButton", "ColorPickerButton"]:
		t.set_stylebox("normal", ty, box(BG_BTN, 7, BORDER, 1, 12, 7))
		t.set_stylebox("hover", ty, box(BG_HOVER, 7, Color(1, 1, 1, 0.18), 1, 12, 7))
		t.set_stylebox("pressed", ty, box(ACCENT_DIM, 7, ACCENT, 1, 12, 7))
		t.set_stylebox("hover_pressed", ty, box(Color(0.98, 0.69, 0.28, 0.3), 7, ACCENT, 1, 12, 7))
		t.set_stylebox("disabled", ty, box(Color(0.12, 0.12, 0.14, 0.7), 7, BORDER, 1, 12, 7))
		t.set_stylebox("focus", ty, empty)
		t.set_color("font_color", ty, TEXT)
		t.set_color("font_hover_color", ty, Color.WHITE)
		t.set_color("font_pressed_color", ty, ACCENT)
		t.set_color("font_hover_pressed_color", ty, ACCENT)
		t.set_color("font_disabled_color", ty, Color(0.45, 0.46, 0.5))
	t.set_type_variation("AccentButton", "Button")
	t.set_stylebox("normal", "AccentButton", box(ACCENT, 7, ACCENT, 1, 16, 7))
	t.set_stylebox("hover", "AccentButton", box(Color(1.0, 0.78, 0.42), 7, Color.WHITE, 1, 16, 7))
	t.set_stylebox("pressed", "AccentButton", box(Color(0.85, 0.57, 0.18), 7, ACCENT, 1, 16, 7))
	t.set_stylebox("disabled", "AccentButton", box(Color(0.4, 0.3, 0.15, 0.6), 7, BORDER, 1, 16, 7))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, "AccentButton", DARK)
	# Check boxes
	for ty in ["CheckBox", "CheckButton"]:
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			t.set_stylebox(st, ty, empty)
		t.set_color("font_color", ty, TEXT)
		t.set_color("font_hover_color", ty, Color.WHITE)
		t.set_color("font_pressed_color", ty, TEXT)
		t.set_color("font_hover_pressed_color", ty, Color.WHITE)
		t.set_constant("h_separation", ty, 10)
	# Text fields (SpinBox uses LineEdit)
	t.set_stylebox("normal", "LineEdit", box(BG_FIELD, 6, BORDER, 1, 8, 6))
	t.set_stylebox("focus", "LineEdit", box(BG_FIELD, 6, ACCENT, 1, 8, 6))
	t.set_stylebox("read_only", "LineEdit", box(BG_FIELD, 6, BORDER, 1, 8, 6))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(0.98, 0.69, 0.28, 0.35))
	# Tabs
	t.set_stylebox("panel", "TabContainer", empty)
	t.set_stylebox("tabbar_background", "TabContainer", empty)
	t.set_stylebox("tab_selected", "TabContainer", box(ACCENT, 7, ACCENT, 0, 14, 6))
	t.set_stylebox("tab_unselected", "TabContainer", box(Color(1, 1, 1, 0.05), 7, BORDER, 0, 14, 6))
	t.set_stylebox("tab_hovered", "TabContainer", box(Color(1, 1, 1, 0.14), 7, BORDER, 0, 14, 6))
	t.set_stylebox("tab_disabled", "TabContainer", box(Color(1, 1, 1, 0.02), 7, BORDER, 0, 14, 6))
	t.set_stylebox("tab_focus", "TabContainer", empty)
	t.set_color("font_selected_color", "TabContainer", DARK)
	t.set_color("font_unselected_color", "TabContainer", TEXT_DIM)
	t.set_color("font_hovered_color", "TabContainer", Color.WHITE)
	t.set_constant("side_margin", "TabContainer", 0)
	t.set_constant("h_separation", "TabBar", 6)
	for st in ["tab_selected", "tab_unselected", "tab_hovered", "tab_disabled", "tab_focus", "button_pressed", "button_highlight"]:
		t.set_stylebox(st, "TabBar", t.get_stylebox(st, "TabContainer") if t.has_stylebox(st, "TabContainer") else empty)
	t.set_color("font_selected_color", "TabBar", DARK)
	t.set_color("font_unselected_color", "TabBar", TEXT_DIM)
	t.set_color("font_hovered_color", "TabBar", Color.WHITE)
	# Tree
	t.set_stylebox("panel", "Tree", box(BG_FIELD, 8, BORDER, 1, 4, 4))
	t.set_stylebox("focus", "Tree", empty)
	var sel := box(ACCENT_DIM, 6, Color(0.98, 0.69, 0.28, 0.5), 1, 4, 3)
	t.set_stylebox("selected", "Tree", sel)
	t.set_stylebox("selected_focus", "Tree", sel)
	t.set_stylebox("hovered", "Tree", box(Color(1, 1, 1, 0.07), 6, Color(0, 0, 0, 0), 0, 4, 3))
	t.set_stylebox("hovered_selected", "Tree", sel)
	t.set_stylebox("hovered_selected_focus", "Tree", sel)
	t.set_stylebox("cursor", "Tree", empty)
	t.set_stylebox("cursor_unfocused", "Tree", empty)
	t.set_color("font_color", "Tree", TEXT)
	t.set_color("font_selected_color", "Tree", ACCENT)
	t.set_color("font_hovered_color", "Tree", Color.WHITE)
	t.set_color("guide_color", "Tree", Color(1, 1, 1, 0.05))
	t.set_constant("v_separation", "Tree", 5)
	t.set_constant("item_margin", "Tree", 14)
	# Separators and scrollbars
	var line := StyleBoxLine.new()
	line.color = BORDER
	line.thickness = 1
	t.set_stylebox("separator", "HSeparator", line)
	t.set_constant("separation", "HSeparator", 12)
	for sb in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb, box(Color(0, 0, 0, 0.25), 4, Color(0, 0, 0, 0), 0, 0, 0))
		t.set_stylebox("grabber", sb, box(Color(1, 1, 1, 0.22), 4, Color(0, 0, 0, 0), 0, 0, 0))
		t.set_stylebox("grabber_highlight", sb, box(Color(0.98, 0.69, 0.28, 0.6), 4, Color(0, 0, 0, 0), 0, 0, 0))
		t.set_stylebox("grabber_pressed", sb, box(ACCENT, 4, Color(0, 0, 0, 0), 0, 0, 0))
	return t
