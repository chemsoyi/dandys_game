extends RefCounted
## Compact, resolution-independent blessing illustrations and labels.
const TONES := {
	"weapon": "6d3999", "stomp": "ab4e22", "pound": "ad3e37",
	"max_hp": "a53559", "heal": "19775a", "magnet": "3859b0",
	"speed": "146e76", "dash": "196683", "jump": "296a42",
}


var active := false
var shown := {}


func hint(t: float, touch: bool, stomps: int, dashes: int, charge: float, casts: int) -> String:
	var tip := ""
	if casts > 0:
		active = false
	elif charge >= 100:
		tip = "Power ready! Tap CAST near enemies." if touch else "Power ready! Press F or Y near enemies."
	elif t < 4:
		tip = "Drag left to move. Attacks fire automatically." if touch else "Move with WASD or the stick. Attacks fire automatically."
	elif t < 9 and stomps == 0:
		tip = "Tap JUMP and land on a foe to stomp." if touch else "Jump with Space or A. Land on a foe to stomp."
	elif t >= 9 and t < 15 and dashes == 0:
		tip = "Tap DASH to evade a hit." if touch else "Dash with Shift or B to evade a hit."
	if shown.has(tip):
		return ""
	shown[tip] = true
	return tip


class Badge extends Control:
	var kind: String
	var ink: Color

	func _draw() -> void:
		var c := size * 0.5
		var cream := Color("fff6dc")
		var gold := Color("ffdc6a")
		draw_circle(c + Vector2.DOWN * 3, 31, ink.darkened(0.35), true, -1.0, true)
		draw_circle(c, 30, ink, true, -1.0, true)
		draw_arc(c, 26, 0.0, TAU, 48, Color(cream, 0.42), 1.6, true)
		draw_set_transform(c)
		match kind:
			"max_hp", "heal":
				draw_circle(Vector2(-8, -6), 9, cream)
				draw_circle(Vector2(8, -6), 9, cream)
				draw_colored_polygon(PackedVector2Array([Vector2(-16,-2), Vector2(16,-2), Vector2(0,17)]), cream)
				draw_line(Vector2(-7,-2), Vector2(7,-2), ink, 4)
				draw_line(Vector2(0,-9), Vector2(0,5), ink, 4)
			"magnet":
				draw_arc(Vector2.ZERO, 12, 0, PI, 24, cream, 8, true)
				for side in [-12,12]:
					draw_rect(Rect2(side - 4, -7, 8, 8), cream)
					draw_rect(Rect2(side - 4, -15, 8, 6), gold)
			"dash", "speed":
				for offset in [-9, 5]:
					draw_polyline(PackedVector2Array([Vector2(offset,-13),Vector2(offset+10,0),Vector2(offset,13)]), cream if offset == 5 else gold, 6, true)
			"stomp", "pound", "jump":
				var up := kind == "jump"
				draw_set_transform(c, PI if up else 0.0)
				draw_line(Vector2(0,-18), Vector2(0,4), cream, 7)
				draw_colored_polygon(PackedVector2Array([Vector2(-13,-3), Vector2(13,-3), Vector2(0,11)]), cream)
				draw_line(Vector2(-14,15), Vector2(14,15), gold, 4)
				if kind == "pound":
					for side in [-1,1]:
						draw_line(Vector2(14 * side,7), Vector2(19 * side,2), gold, 3)
			_:
				for i in 8:
					draw_circle(Vector2.UP.rotated(i * TAU / 8) * 12, 5, cream, true, -1.0, true)
				draw_circle(Vector2.ZERO, 8, gold)


static func blessing(ui, option: Dictionary, index: int) -> Button:
	var id: String = option["id"]
	var accent := Color(TONES[id])
	var title := String(option["title"]).replace("EVOLVE!\n", "")
	var desc: String = option["desc"]
	var category := "BLESSING"
	if id == "weapon":
		category = "EVOLUTION" if title != option["title"] else "WEAPON"
	elif desc.contains(":"):
		category = "PAIR BONUS"
	elif id == "heal":
		category = "RECOVERY"
	var b := Button.new()
	b.custom_minimum_size = Vector2(292, 264)
	b.accessibility_name = "%s. %s. %s" % [category, title, desc]
	b.add_theme_stylebox_override("normal", ui._box(accent.lerp(Color.WHITE, 0.92), accent))
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	var badge := Badge.new()
	badge.kind = id
	badge.ink = accent
	badge.custom_minimum_size.y = 70
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(badge)
	var key := "" if ui.touch_mode else "[%d]  " % (index + 1)
	for line in [ui._label(key + category, 16, accent, 0), ui._label(title, 24, accent, 0),
			ui._label(desc, 18 if desc.length() > 48 else 19, ui.INK, 0)]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(line)
	b.pressed.connect(ui._click)
	b.pressed.connect(ui._choose.bind(id))
	return b


static func results(ui, v: VBoxContainer, fresh: Array, goals: Array) -> void:
	if not fresh.is_empty():
		var notice := "Unlocked!   " + "  ·  ".join(fresh)
		if fresh[0] == "Progress could not be saved":
			notice = fresh[0]
		v.add_child(ui._label(notice, 24, ui.GOLD))
	if goals.is_empty():
		return
	var row: HBoxContainer = ui._row(v, 28)
	for item in goals:
		var column := VBoxContainer.new()
		row.add_child(column)
		column.add_child(ui._label("%s    %s" % [item.name, item.progress], 19))
		column.add_child(ui._label(item.label, 17, Color("c7f8de")))
		var bar: ProgressBar = ui._bar(Color("83e5ae"))
		bar.custom_minimum_size = Vector2(260, 10)
		bar.max_value = 1.0
		bar.value = item.fraction
		column.add_child(bar)
