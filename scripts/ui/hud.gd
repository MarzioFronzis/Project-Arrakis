class_name Hud
extends CanvasLayer
## HUD minimale: risorse, bussola, obiettivo, prompt, sottotitoli, mappa, pausa, titolo e conclusione.

var world: World
var _root: Control
var _gauge: Control
var _compass: Control
var _obj: Label
var _prompt: Label
var _sub: Label
var _sub_box: PanelContainer
var _toast: Label
var _toast_t := 0.0
var _saved: Label
var _fade: ColorRect
var _flash: ColorRect
var _dust: ColorRect
var _bars: Array[ColorRect] = []
var _title: Label
var _title2: Label
var _map: Control
var _map_tex: ImageTexture
var _panel: Control
var _obj_key := ""
var _speaker := ""
var _text := ""
var _low_warned := false


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_dust = _rect(Color(0.68, 0.49, 0.31, 0.0))
	_flash = _rect(Color(0.55, 0.12, 0.05, 0.0))
	for i in 2:
		var b := ColorRect.new()
		b.color = Color.BLACK
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.set_anchors_preset(Control.PRESET_TOP_WIDE if i == 0 else Control.PRESET_BOTTOM_WIDE)
		b.set_meta("k", 0.0)
		_root.add_child(b)
		_bars.append(b)
	_gauge = Control.new()
	_gauge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge.draw.connect(_draw_gauge)
	_root.add_child(_gauge)
	_compass = Control.new()
	_compass.set_anchors_preset(Control.PRESET_FULL_RECT)
	_compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass.draw.connect(_draw_compass)
	_root.add_child(_compass)
	_obj = _label(17, Control.PRESET_CENTER_TOP, Vector2(-350, 62), Vector2(700, 50))
	_prompt = _label(20, Control.PRESET_CENTER_BOTTOM, Vector2(-350, -230), Vector2(700, 36))
	_toast = _label(18, Control.PRESET_CENTER_TOP, Vector2(-350, 122), Vector2(700, 60))
	_toast.modulate = Color("#ffd9a0")
	_saved = _label(14, Control.PRESET_BOTTOM_RIGHT, Vector2(-240, -56), Vector2(200, 26))
	_saved.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_saved.modulate.a = 0.0
	_sub_box = PanelContainer.new()
	_sub_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sub_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sub_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_sub_box.offset_bottom = -92
	_sub_box.offset_top = -92
	_sub_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.04, 0.035, 0.66)
	sb.set_content_margin_all(12)
	sb.set_corner_radius_all(4)
	_sub_box.add_theme_stylebox_override("panel", sb)
	_sub = Label.new()
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.custom_minimum_size = Vector2(720, 0)
	_sub_box.add_child(_sub)
	_sub_box.visible = false
	_root.add_child(_sub_box)
	_title = _label(58, Control.PRESET_CENTER, Vector2(-600, -120), Vector2(1200, 80))
	_title2 = _label(24, Control.PRESET_CENTER, Vector2(-600, -40), Vector2(1200, 40))
	_title.modulate.a = 0.0
	_title2.modulate.a = 0.0
	_map = Control.new()
	_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map.visible = false
	_map.draw.connect(_draw_map)
	_root.add_child(_map)
	_fade = _rect(Color(0.04, 0.03, 0.025, 0.0))
	Settings.changed.connect(_relabel)
	_relabel()


func _rect(c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(r)
	return r


func _label(size: int, preset: int, pos: Vector2, sz: Vector2) -> Label:
	var l := Label.new()
	l.set_anchors_preset(preset as Control.LayoutPreset)
	l.offset_left = pos.x
	l.offset_top = pos.y
	l.offset_right = pos.x + sz.x
	l.offset_bottom = pos.y + sz.y
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color("#f7ecd9"))
	l.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.03, 0.85))
	l.add_theme_constant_override("outline_size", maxi(4, size / 4))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(l)
	return l


func _relabel() -> void:
	_obj.text = Loc.t(_obj_key) if _obj_key != "" else ""
	_sub.add_theme_font_size_override("font_size", int(20 * float(Settings.get_v("sub_size"))))


func objective(key: String) -> void:
	_obj_key = key
	_relabel()
	if key != "":
		_obj.modulate = Color("#ffcf8a")
		create_tween().tween_property(_obj, "modulate", Color(1, 1, 1, 0.9), 2.5)


func subtitle(who: String, text: String) -> void:
	_speaker = who
	_text = text
	_sub.text = ("%s — %s" % [who, text]) if who != "" else text


func toast(key: String) -> void:
	_toast.text = Loc.t(key)
	_toast_t = 4.0


func saved() -> void:
	_saved.text = Loc.t("saved")
	_saved.modulate.a = 1.0


func flash() -> void:
	_flash.color.a = 0.35


func fade(to: float, time: float) -> void:
	if time <= 0.0:
		_fade.color.a = to
		return
	create_tween().tween_property(_fade, "color:a", to, time)


func letterbox(on: bool) -> void:
	for b in _bars:
		create_tween().tween_method(func(v: float) -> void: b.set_meta("k", v), b.get_meta("k"), 1.0 if on else 0.0, 0.5)


## Titolo in sovrimpressione: non prende il controllo al giocatore.
func title_card() -> void:
	_title.text = "BEFORE THE EMPIRE"
	_title2.text = Loc.t("title_sub")
	Audio.play("title", -2.0)
	for l: Label in [_title, _title2]:
		var tw := create_tween()
		tw.tween_property(l, "modulate:a", 1.0, 2.5)
		tw.tween_interval(5.0)
		tw.tween_property(l, "modulate:a", 0.0, 3.0)


func modal() -> bool:
	return _map.visible or _panel != null


func toggle_map() -> void:
	if _panel or world.camera.cinematic:
		return
	_map.visible = not _map.visible
	if _map.visible and _map_tex == null:
		_build_map()
	_map.queue_redraw()


func show_pause() -> void:
	if _panel:
		return
	_map.visible = false
	get_tree().paused = true
	Audio.set_voice_paused(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var m := Menus.new()
	m.kind = "pause"
	m.closed.connect(resume)
	m.action.connect(_on_menu)
	_panel = m
	_root.add_child(m)


func show_conclusion() -> void:
	if _panel:
		return
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var m := Menus.new()
	m.kind = "end"
	m.closed.connect(resume)
	m.action.connect(_on_menu)
	_panel = m
	_root.add_child(m)


func resume() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
	get_tree().paused = false
	Audio.set_voice_paused(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_menu(a: String) -> void:
	match a:
		"resume": resume()
		"checkpoint":
			resume()
			world.mission.respawn()
		"quit":
			resume()
			world.quit_to_menu.emit()


func _notification(what: int) -> void:
	# Perdita di focus: pausa automatica, nessun input incastrato.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and world and is_inside_tree() and not get_tree().paused and not world.has_meta("autopilot"):
		for a: String in Settings.ACTIONS:
			Input.action_release(a)
		show_pause()


func _input(e: InputEvent) -> void:
	if e.is_action_pressed("pause") and _panel == null:
		if _map.visible:
			_map.visible = false
		else:
			show_pause()
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("map") and _panel == null:
		toggle_map()


func _process(dt: float) -> void:
	if get_tree().paused:
		return
	var p := world.player
	_flash.color.a = move_toward(_flash.color.a, 0.0, dt * 0.6)
	_dust.color.a = world.atmosphere.storm * 0.10
	_saved.modulate.a = move_toward(_saved.modulate.a, 0.0, dt * 0.45)
	_toast_t = maxf(0.0, _toast_t - dt)
	_toast.modulate.a = clampf(_toast_t, 0, 1)
	var h := _root.size.y * 0.105
	for i in 2:
		var k: float = _bars[i].get_meta("k")
		if i == 0:
			_bars[i].offset_bottom = h * k
		else:
			_bars[i].offset_top = -h * k
	var cine := world.camera.cinematic
	_sub_box.visible = _text != "" and bool(Settings.get_v("subtitles"))
	_gauge.visible = not cine
	_compass.visible = not cine and not _map.visible
	_obj.visible = not cine and not _map.visible
	if cine:
		_prompt.text = Loc.t("prompt_skip") % Settings.hint("skip")
	else:
		var pr := world.prompt()
		_prompt.text = (Loc.t(pr) % Settings.hint("reset" if pr == "prompt_flip" else "interact")) if pr != "" else ""
	if p.water < 22.0 and not _low_warned:
		_low_warned = true
		toast("toast_water")
	elif p.water > 40.0:
		_low_warned = false
	_gauge.queue_redraw()
	_compass.queue_redraw()
	if _map.visible:
		_map.queue_redraw()


func _bar(p: Vector2, w: float, k: float, c: Color, text: String) -> void:
	var f := ThemeDB.fallback_font
	_gauge.draw_rect(Rect2(p, Vector2(w, 9)), Color(0.06, 0.05, 0.04, 0.62))
	_gauge.draw_rect(Rect2(p + Vector2(1, 1), Vector2((w - 2) * clampf(k, 0, 1), 7)), c)
	_gauge.draw_string_outline(f, p + Vector2(0, -5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color(0.08, 0.05, 0.03, 0.85))
	_gauge.draw_string(f, p + Vector2(0, -5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#f7ecd9"))


func _draw_gauge() -> void:
	var s := _root.size
	var p := world.player
	var x := 44.0
	_bar(Vector2(x, s.y - 88), 190, p.health / 100.0, Color("#c4573a"), Loc.t("health"))
	_bar(Vector2(x, s.y - 52), 190, p.water / 100.0, Color("#6fa3b8"), Loc.t("water"))
	if p.mode == Player.Mode.FOOT and p.stamina < 99.0:
		_bar(Vector2(x, s.y - 124), 120, p.stamina / 100.0, Color("#d9b36a"), Loc.t("breath"))
	if p.mode == Player.Mode.RIDING or p.mode == Player.Mode.MOUNTING:
		var w := world.worm
		var c := Color("#d9b36a").lerp(Color("#d0452a"), 1.0 - smoothstep(15.0, 55.0, w.stability))
		var cx := s.x / 2 - 150
		_bar(Vector2(cx, s.y - 56), 300, w.stability / 100.0, c, Loc.t("stability"))
		_bar(Vector2(cx, s.y - 26), 300, (w.speed - 4.0) / (Worm.RIDE_MAX - 4.0), Color("#a9a08c"), Loc.t("pace"))
		var g := Loc.t("grip") % Settings.hint("jump") if w.grip_cd <= 0.0 else "%d s" % ceili(w.grip_cd)
		_gauge.draw_string_outline(ThemeDB.fallback_font, Vector2(cx + 314, s.y - 47), g, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color(0.08, 0.05, 0.03, 0.85))
		_gauge.draw_string(ThemeDB.fallback_font, Vector2(cx + 314, s.y - 47), g, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#f7ecd9"))


func _draw_compass() -> void:
	var f := ThemeDB.fallback_font
	var cx := _root.size.x / 2
	var w := 230.0
	var y := 34.0
	_compass.draw_line(Vector2(cx - w, y), Vector2(cx + w, y), Color(0.97, 0.92, 0.85, 0.45), 1.5)
	var yaw := world.camera.yaw
	# Yaw 0 = nord (-Z); i valori crescono in senso antiorario.
	for i in 24:
		var a := i * TAU / 24.0
		var d := angle_difference(-yaw, a)
		if absf(d) > 1.15:
			continue
		var x := cx + d / 1.15 * w
		var fade_a := 1.0 - pow(absf(d) / 1.15, 3.0)
		var big := i % 6 == 0
		_compass.draw_line(Vector2(x, y), Vector2(x, y + (9 if big else 5)), Color(0.97, 0.92, 0.85, 0.7 * fade_a), 1.5)
		if big:
			var t: String = Loc.t("compass").split(",")[i / 6]
			_compass.draw_string_outline(f, Vector2(x - 10, y - 5), t, HORIZONTAL_ALIGNMENT_CENTER, 20, 15, 5, Color(0.08, 0.05, 0.03, 0.8 * fade_a))
			_compass.draw_string(f, Vector2(x - 10, y - 5), t, HORIZONTAL_ALIGNMENT_CENTER, 20, 15, Color(0.97, 0.92, 0.85, fade_a))
	var tg := world.mission.target()
	if tg != Vector3.INF:
		var o := tg - world.target_pos()
		var d := clampf(angle_difference(-yaw, atan2(o.x, -o.z)), -1.15, 1.15)
		var x := cx + d / 1.15 * w
		_compass.draw_colored_polygon(PackedVector2Array([Vector2(x - 7, y + 12), Vector2(x + 7, y + 12), Vector2(x, y + 1)]), Color("#ffb35a"))
		var t := "%d m" % int(Vector2(o.x, o.z).length())
		_compass.draw_string_outline(f, Vector2(x - 40, y + 27), t, HORIZONTAL_ALIGNMENT_CENTER, 80, 13, 5, Color(0.08, 0.05, 0.03, 0.85))
		_compass.draw_string(f, Vector2(x - 40, y + 27), t, HORIZONTAL_ALIGNMENT_CENTER, 80, 13, Color("#ffd9a0"))


## Mappa schematica campionata dal campo terreno a bassa risoluzione.
func _build_map() -> void:
	var n := 200
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var st := 2.0 * TerrainField.HALF / n
	for j in n:
		for i in n:
			var x := -TerrainField.HALF + (i + 0.5) * st
			var z := -TerrainField.HALF + (j + 0.5) * st
			var sl := world.field.height(x + 6, z + 6) - world.field.height(x - 6, z - 6)
			if maxf(absf(x), absf(z)) > TerrainField.EDGE:
				sl = 0.0
			var c := Color("#d9ba8b").lerp(Color("#7a5a42"), world.field.rock(x, z))
			img.set_pixel(i, j, c.lightened(clampf(sl * 0.05, 0, 0.3)).darkened(clampf(-sl * 0.05, 0, 0.35)))
	_map_tex = ImageTexture.create_from_image(img)


func _draw_map() -> void:
	var f := ThemeDB.fallback_font
	var s := _root.size
	_map.draw_rect(Rect2(Vector2.ZERO, s), Color(0.05, 0.04, 0.03, 0.80))
	var side := minf(s.x, s.y) * 0.84
	var o := (s - Vector2(side, side)) / 2
	_map.draw_texture_rect(_map_tex, Rect2(o, Vector2(side, side)), false)
	var conv := func(p: Vector3) -> Vector2:
		return o + Vector2(p.x + TerrainField.HALF, p.z + TerrainField.HALF) / (2.0 * TerrainField.HALF) * side
	var ink := Color("#2b1c14")
	for k: String in ["refuge", "crest1", "crest2", "crest3", "ash", "pass", "threshold"]:
		var q: Vector2 = conv.call(world.field.place(k))
		_map.draw_circle(q, 4.0, ink)
		var t := Loc.t("poi_" + k)
		_map.draw_string_outline(f, q + Vector2(-100, 20), t, HORIZONTAL_ALIGNMENT_CENTER, 200, 14, 5, Color(0.93, 0.85, 0.7, 0.8))
		_map.draw_string(f, q + Vector2(-100, 20), t, HORIZONTAL_ALIGNMENT_CENTER, 200, 14, ink)
	var tg := world.mission.target()
	if tg != Vector3.INF:
		_map.draw_arc(conv.call(tg), 11.0, 0, TAU, 24, Color("#c1441f"), 3.0)
	var vq: Vector2 = conv.call(world.vehicle.global_position)
	_map.draw_rect(Rect2(vq - Vector2(4, 4), Vector2(8, 8)), Color("#3f5f6b"))
	var pq: Vector2 = conv.call(world.target_pos())
	var d := Vector2(-sin(world.camera.yaw), -cos(world.camera.yaw))
	var r := d.orthogonal()
	_map.draw_colored_polygon(PackedVector2Array([pq + d * 13, pq - d * 7 + r * 7, pq - d * 7 - r * 7]), Color("#c1441f"))
	_map.draw_string(f, Vector2(0, s.y - 14), Loc.t("map_close") % Settings.hint("map"), HORIZONTAL_ALIGNMENT_CENTER, s.x, 15, Color("#f7ecd9"))
