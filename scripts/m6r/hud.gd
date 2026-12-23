class_name M6RHud
extends CanvasLayer
## Interfaccia minima: bussola, obiettivo, sottotitoli, presa in sella, rumore dei propri passi, mappa, titoli e bande.

const INK := Color(0.97, 0.94, 0.88)
const AMBER := Color(0.96, 0.72, 0.38)

var box: Node
var ch: Chapter
var goal := Vector3.INF
var side := Vector3.INF                    # attivita' facoltativa
var marks := true
var bars := 0.0
var _bars := 0.0
var _draw: Control
var _quest: Label
var _obj: Label
var _opt: Label
var _sub: Label
var _title: Label
var _title2: Label
var _skip: Label
var _dust: ColorRect
var _map: Control
var _tex: Texture2D
var _obj_t := 0.0


func _ready() -> void:
	layer = 5
	_dust = ColorRect.new()
	_dust.color = Color(0.62, 0.50, 0.37, 0.0)
	_dust.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dust)
	_draw = Control.new()
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_paint)
	add_child(_draw)
	_quest = _label(15, AMBER)
	_quest.position = Vector2(34, 28)
	_obj = _label(18, INK)
	_obj.position = Vector2(34, 50)
	_obj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_obj.size.x = 420
	_opt = _label(14, Color(INK, 0.75))
	_sub = _label(23, INK)
	_sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sub.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_sub.offset_left = -430
	_sub.offset_right = 430
	_sub.offset_bottom = -44
	_title = _label(52, INK)
	_title2 = _label(20, AMBER)
	for t: Array in [[_title2, -62], [_title, -30]]:
		var l: Label = t[0]
		l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.offset_left = -500
		l.offset_right = 500
		l.offset_top = t[1]
		l.modulate.a = 0.0
	_skip = _label(14, Color(INK, 0.6))
	_skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip.offset_left = -170
	_skip.offset_top = -40
	_skip.visible = false
	_tex = load("res://assets/m6r/sector/map.png")
	_map = Control.new()
	_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.draw.connect(_paint_map)
	_map.visible = false
	add_child(_map)


func _label(size: int, c: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.02, 0.85))
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.add_theme_constant_override("shadow_outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func objective(q: String, o: String, opt := "") -> void:
	var a := Loc.t(q)
	var b := Loc.t(o)
	if _obj.text != b:
		_obj_t = 9.0
	_quest.text = a
	_obj.text = b
	_opt.text = Loc.t(opt) if opt != "" else ""


func subtitle(who: String, t: String) -> void:
	_sub.text = "%s:  %s" % [who, t] if t != "" and Settings.get_v("subtitles") else ""


func title(big: String, small: String, s := 5.0) -> void:
	_title.text = big
	_title2.text = small
	for l: Label in [_title2, _title]:
		var tw := create_tween()
		tw.tween_property(l, "modulate:a", 1.0, 1.4)
		tw.tween_interval(s)
		tw.tween_property(l, "modulate:a", 0.0, 1.6)


## Fronte di polvere: copre il cambio di tempo.
func dust(up: float, down: float) -> void:
	var tw := create_tween()
	tw.tween_property(_dust, "color:a", 0.94, up).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(0.35)
	tw.tween_property(_dust, "color:a", 0.0, down).set_trans(Tween.TRANS_SINE)


func toggle_map() -> void:
	_map.visible = not _map.visible


func _process(dt: float) -> void:
	_bars = move_toward(_bars, bars, dt * 1.6)
	_obj_t -= dt
	var cine := bars > 0.0
	_skip.visible = cine
	_skip.text = Loc.t("skip")
	# L'obiettivo si attenua dopo qualche secondo; torna pieno con la mappa aperta.
	var a := 0.0 if cine else (1.0 if _obj_t > 0.0 or _map.visible else 0.55)
	for l: Label in [_quest, _obj, _opt]:
		l.modulate.a = move_toward(l.modulate.a, a, dt * 1.5)
	_opt.position = Vector2(34, 56 + _obj.size.y)
	_draw.queue_redraw()
	if _map.visible:
		_map.queue_redraw()


func _paint() -> void:
	var s := _draw.size
	var f := ThemeDB.fallback_font
	if _bars > 0.0:
		var h := s.y * 0.105 * _bars
		_draw.draw_rect(Rect2(0, 0, s.x, h), Color(0.01, 0.008, 0.006))
		_draw.draw_rect(Rect2(0, s.y - h, s.x, h), Color(0.01, 0.008, 0.006))
	if bars > 0.0 or ch == null or not ch.running:
		return
	var pl: Narem = box.player
	# Ferite: bordo scuro, nessuna barra.
	var hurt := clampf(1.0 - pl.hp, 0.0, 1.0)
	if hurt > 0.02:
		for i in 5:
			_draw.draw_rect(Rect2(i * 12, i * 12, s.x - i * 24, s.y - i * 24), Color(0.25, 0.04, 0.02, hurt * 0.32 * (1.0 - i / 5.0)), false, 14.0)
	# Bussola: 120 gradi in 420 pixel.
	var c := Vector2(s.x * 0.5, 30)
	var yaw: float = box.cam.yaw
	for i in 24:
		var az := i * TAU / 24.0             # 0 = nord (-Z), orario
		var r := wrapf(az + yaw, -PI, PI)
		if absf(r) > 1.05:
			continue
		var x := c.x + r * 200.0
		var al := 0.85 * (1.0 - smoothstep(0.6, 1.05, absf(r)))
		if i % 6 == 0:
			var t: String = ["N", "E", "S", "O" if Loc.lang() == "it" else "W"][i / 6]
			_draw.draw_string(f, Vector2(x - 6, c.y + 7), t, HORIZONTAL_ALIGNMENT_CENTER, 14, 17, Color(INK, al))
		else:
			_draw.draw_line(Vector2(x, c.y - 3), Vector2(x, c.y + 3), Color(INK, al * 0.6), 1.5, true)
	if marks:
		_pin(c, goal, AMBER, f)
		_pin(c, side, Color(0.62, 0.80, 0.86), f)
	# Rumore prodotto dal giocatore. Non dice nulla sulla posizione del verme.
	if pl.state in [Narem.S.FOOT, Narem.S.DRIVING] and not box.eco.on_rock:
		var n: float = clampf(box.eco.noise, 0.0, 1.0)
		var base := Vector2(s.x * 0.5, s.y - 22)
		var k := 17
		for i in k:
			var u := (i - k / 2) / float(k / 2)
			var a := (0.10 + n) * exp(-u * u * 3.0)
			var h := 1.5 + 13.0 * a * absf(sin(Time.get_ticks_msec() * 0.006 * (1.0 + n) + i * 1.7))
			_draw.draw_line(base + Vector2(u * 54, -h), base + Vector2(u * 54, h * 0.35), Color(INK.lerp(AMBER, clampf(n * 1.6, 0, 1)), 0.25 + 0.6 * n), 2.0, true)
	if pl.state == Narem.S.RIDING:
		var o := Vector2(s.x * 0.5, s.y - 64)
		var st: float = pl.stability
		_draw.draw_arc(o, 30, PI * 1.12, PI * 1.88, 26, Color(INK, 0.22), 4.0, true)
		_draw.draw_arc(o, 30, PI * 1.12, PI * (1.12 + 0.76 * maxf(st, 0.01)), 26, AMBER.lerp(Color(0.85, 0.25, 0.12), 1.0 - st), 4.0, true)


func _pin(c: Vector2, g: Vector3, col: Color, f: Font) -> void:
	if g == Vector3.INF:
		return
	var o: Vector3 = box.player.global_position
	var d := Vector2(g.x - o.x, g.z - o.z)
	var r := wrapf(atan2(d.x, -d.y) + float(box.cam.yaw), -PI, PI)
	var x := c.x + clampf(r, -1.0, 1.0) * 200.0
	var p := Vector2(x, c.y + 14)
	_draw.draw_colored_polygon(PackedVector2Array([p, p + Vector2(-6, 9), p + Vector2(6, 9)]), col)
	_draw.draw_string(f, p + Vector2(-24, 24), "%d m" % (roundi(d.length() / 5.0) * 5), HORIZONTAL_ALIGNMENT_CENTER, 48, 13, Color(col, 0.9))


func _paint_map() -> void:
	var s := _map.size
	var k := minf(s.x, s.y) * 0.80
	var o := (s - Vector2(k, k)) * 0.5
	_map.draw_rect(Rect2(Vector2.ZERO, s), Color(0.02, 0.015, 0.01, 0.55))
	_map.draw_rect(Rect2(o - Vector2(6, 6), Vector2(k + 12, k + 12)), Color(0.16, 0.10, 0.06))
	_map.draw_texture_rect(_tex, Rect2(o, Vector2(k, k)), false)
	var to := func(p: Vector3) -> Vector2: return o + Vector2(p.x + 256.0, p.z + 256.0) / 512.0 * k
	var f := ThemeDB.fallback_font
	var it := Loc.lang() == "it"
	for e: Array in [["Rifugio del Vento" if it else "Wind Refuge", Vector3(-42, 0, -58)], ["Pietra Rossa" if it else "Red Stone", Vector3(-70, 0, 168)], ["Roccia del Passo" if it else "Pass Rock", Vector3(77, 0, 22)],
			["Soglia" if it else "Threshold", Vector3(150, 0, 118)], ["Pietre d'ovest" if it else "West Stones", Vector3(-118, 0, 12)]]:
		_map.draw_string(f, to.call(e[1]) + Vector2(-70, -14), e[0], HORIZONTAL_ALIGNMENT_CENTER, 140, 15, Color(0.13, 0.07, 0.04))
	if marks:
		for e: Array in [[goal, Color(0.72, 0.22, 0.05)], [side, Color(0.10, 0.36, 0.45)]]:
			if e[0] != Vector3.INF:
				_map.draw_circle(to.call(e[0]), 7, e[1])
				_map.draw_arc(to.call(e[0]), 12, 0, TAU, 24, e[1], 2.0, true)
	var pl: Node3D = box.player
	var a: float = -pl.global_rotation.y if box.player.state != Narem.S.RIDING else PI - box.worm.yaw
	var pts := PackedVector2Array()
	for v: Vector2 in [Vector2(0, -11), Vector2(7, 8), Vector2(0, 4), Vector2(-7, 8)]:
		pts.append(to.call(pl.global_position) + v.rotated(a))
	_map.draw_colored_polygon(pts, Color(0.10, 0.05, 0.03))