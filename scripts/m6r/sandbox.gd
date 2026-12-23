class_name Sandbox
extends Node3D
## Prova artistica M6R-A: un settore, tre luci, Narem, mezzo, rifugio e verme. Nessuna missione.

const START := Vector3(-38.0, 0, -31.0)
const HELP := "WASD muovi   Mouse guarda   Shift corri   C passo irregolare   Spazio salta / freno   E interagisci   R raddrizza   H nascondi testo   Esc pausa"

var sector: Sector
var light: LightRig
var player: Narem
var rover: Rover
var worm: Creature
var eco: Ecology
var life: Life
var chapter: Chapter
var sound: M6RSound
var _menu: Control
var weather := "day"
var god := false                           # prove: danni disattivati
var safe_spot := START
var _safe_yaw := PI
var _calm := 0.0
var cam: OrbitCam
var args := {}
var limit := 236.0
var auto := false
var debug := false
var ready_done := false
var _storm: Array[CPUParticles3D] = []
var _hud: CanvasLayer
var _hint: Label
var _prompt: Label
var _pause: Control
var _black: ColorRect
var _hint_t := 16.0
var _msg := ""
var _msg_t := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	auto = ["shots", "suite", "bench", "film", "qa"].any(func(k: String) -> bool: return args.has(k))
	debug = args.has("debug")
	if auto:
		Settings.persist = false
	_inputs()
	_build_hud()
	for i in 2:
		await get_tree().process_frame
	Fx.mats.clear()
	sector = Sector.new()
	add_child(sector)
	light = LightRig.new()
	light.sector = sector
	add_child(light)
	var rf := Refuge.new()
	rf.position = Vector3(-42, 3.4, -52)
	add_child(rf)
	rf.setup(sector)
	rover = Rover.new()
	rover.box = self
	add_child(rover)
	player = Narem.new()
	player.box = self
	add_child(player)
	eco = Ecology.new()
	eco.box = self
	add_child(eco)
	worm = Creature.new()
	worm.box = self
	cam = OrbitCam.new()
	cam.box = self
	add_child(cam)
	add_child(worm)
	life = Life.new()
	life.box = self
	add_child(life)
	_storm_fx()
	quality(args.get("quality", "medium"))
	set_light(args.get("light", "day"))
	rover.place(sector.at(-24, -30, 0.3), deg_to_rad(-150))
	player.teleport(sector.at(START.x, START.z, 0.1), deg_to_rad(180))
	cam.snap(deg_to_rad(-160))
	_hint.text = HELP
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not DisplayServer.get_name() == "headless" else Input.MOUSE_MODE_VISIBLE
	var ms := AudioEffectHardLimiter.new()
	ms.ceiling_db = -1.5
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, ms)
	sound = M6RSound.new()
	sound.box = self
	add_child(sound)
	ready_done = true
	if args.has("chapter") or not auto or (args.has("qa") and _qa_file() in ["b2", "c1"]):
		chapter = Chapter.new()
		chapter.box = self
		if auto or args.has("chapter"):
			chapter.save_path = "user://m6r_prova_%s.json" % args.get("qa", "x")
		add_child(chapter)
		_hint.text = Loc.t("help_m6r")
		if not auto:
			_start_menu()
	if auto:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var s: Node = load("res://tests/m6r_%s.gd" % (_qa_file() if args.has("qa") else "shots" if args.has("shots") else (("film" if args["film"] == "1" else "film_" + String(args["film"])) if args.has("film") else "tests"))).new()
		s.set("box", self)
		add_child(s)


func _qa_file() -> String:
	var q: String = args["qa"]
	return "b0" if q in ["gait", "rover", "run10", "edge"] else ("b1" if q.begins_with("eco") or q in ["ride", "fauna", "npc"] else ("c1" if q == "snd" else "b2"))


func _inputs() -> void:
	if InputMap.has_action("m6r_sneak"):
		return
	InputMap.add_action("m6r_sneak")
	var k := InputEventKey.new()
	k.physical_keycode = KEY_C
	InputMap.action_add_event("m6r_sneak", k)
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_B
	InputMap.action_add_event("m6r_sneak", b)
	InputMap.add_action("m6r_plant")
	var g := InputEventKey.new()
	g.physical_keycode = KEY_G
	InputMap.action_add_event("m6r_plant", g)
	var h := InputEventJoypadButton.new()
	h.button_index = JOY_BUTTON_DPAD_UP
	InputMap.action_add_event("m6r_plant", h)


func controls_free() -> bool:
	return ready_done and not get_tree().paused


func say(t: String, s := 2.5) -> void:
	_msg = Loc.t(t)
	_msg_t = s


func quality(q: String) -> void:
	var v := get_viewport()
	v.msaa_3d = Viewport.MSAA_DISABLED if q == "low" else Viewport.MSAA_2X
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == "low" else Viewport.SCREEN_SPACE_AA_DISABLED
	v.mesh_lod_threshold = 2.5 if q == "low" else 1.0
	v.scaling_3d_scale = 1.0
	RenderingServer.directional_shadow_atlas_set_size(2048 if q == "low" else 4096, true)
	light.sun.directional_shadow_max_distance = 90.0 if q == "low" else 170.0
	light.env.glow_enabled = q != "low"
	# La polvere fitta costa riempimento: sul preset basso meno cartelloni, un po' piu' densi.
	for i in _storm.size():
		_storm[i].amount = ([48, 20] if q == "low" else [110, 46])[i]
		_storm[i].color.a = 1.0


func set_light(k: String) -> void:
	weather = k
	light.apply(k)
	Fx.set_light(k)
	for p in _storm:
		p.emitting = k == "storm"
		p.visible = k == "storm"
	sector.set_param("wind_blow", {"day": 0.22, "sunset": 0.18, "storm": 1.0}[k])


func _storm_fx() -> void:
	for i in 2:
		var p := Fx.dust(110 if i == 0 else 46, 4.0, 5.0 if i == 0 else 14.0, 13.0 if i == 0 else 30.0, 0.42 if i == 0 else 0.45, 4.0)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(48, 5, 48) if i == 0 else Vector3(90, 14, 90)
		p.direction = Vector3(0.9135, 0.04, 0.4067)
		p.spread = 8.0
		p.initial_velocity_min = 13.0
		p.initial_velocity_max = 22.0
		p.gravity = Vector3.ZERO
		p.damping_min = 0.0
		p.damping_max = 0.0
		add_child(p)
		_storm.append(p)


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)
	_black = ColorRect.new()
	_black.color = Color(0.03, 0.02, 0.015, 0.0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_black)
	_hint = _label(17, Vector2(28, -74), Control.PRESET_BOTTOM_LEFT)
	_hint.text = "Caricamento del settore..."
	_prompt = _label(20, Vector2(-120, -140), Control.PRESET_CENTER_BOTTOM)
	_pause = PanelContainer.new()
	_pause.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_pause.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pause.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(340, 0)
	v.add_theme_constant_override("separation", 8)
	_pause.add_child(v)
	_fill_pause()
	_pause.visible = false
	_hud.add_child(_pause)


func _fill_pause() -> void:
	var v := _pause.get_child(0)
	for c in v.get_children():
		c.queue_free()
	var marks: bool = chapter == null or chapter.hud.marks
	for q: Array in [["m_resume", func() -> void: toggle_pause()], ["m_shelter", func() -> void: _home()], ["m_marks" if marks else "m_marks_off", func() -> void: _marks()],
			["m_medium", func() -> void: quality("medium")], ["m_low", func() -> void: quality("low")], ["m_full", func() -> void: _full()], ["m_lang", func() -> void: _lang()], ["m_quit", func() -> void: get_tree().quit()]]:
		var b := Button.new()
		b.text = Loc.t(q[0])
		b.custom_minimum_size.y = 40
		b.pressed.connect(q[1])
		v.add_child(b)


func _marks() -> void:
	if chapter:
		chapter.hud.marks = not chapter.hud.marks
		_fill_pause()


func _label(size: int, off: Vector2, preset: int) -> Label:
	var l := Label.new()
	l.set_anchors_and_offsets_preset(preset)
	l.position += off
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.97, 0.94, 0.88))
	l.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.03, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	_hud.add_child(l)
	return l


func _full() -> void:
	var f := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if f else DisplayServer.WINDOW_MODE_FULLSCREEN)


func _home() -> void:
	toggle_pause()
	if player.driving:
		rover.speed = 0.0
		rover.occupied = false
	respawn()


func toggle_pause() -> void:
	var p := not get_tree().paused
	get_tree().paused = p
	_pause.visible = p
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p else Input.MOUSE_MODE_CAPTURED
	if p:
		_fill_pause()
		(_pause.get_child(0).get_child(-8) as Button).grab_focus()


func _unhandled_input(e: InputEvent) -> void:
	if not ready_done:
		return
	if _menu or (chapter and chapter.cine):
		return
	if e.is_action_pressed("pause"):
		toggle_pause()
	elif e.is_action_pressed("interact") and controls_free():
		interact()
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_1: if debug: set_light("day")
			KEY_2: if debug: set_light("sunset")
			KEY_3: if debug: set_light("storm")
			KEY_N: if debug: eco.heat = 1.0
			KEY_H:
				_hint.visible = not _hint.visible
				_hint.modulate.a = 1.0
				_hint_t = 1e9


## --- Danni e ripresa -------------------------------------------------------------------

func struck_by_worm(o: Node3D, dir: Vector3) -> void:
	cam.shake(1.0)
	if o == rover:
		rover.toss(dir)
		hurt(0.42, Vector3.ZERO)
	else:
		hurt(0.70, dir * 10.0, 6.0)


func hurt(k: float, push: Vector3, up := 3.0) -> void:
	if player.state in [Narem.S.CUTSCENE, Narem.S.DEAD]:
		return
	_calm = 0.0
	cam.shake(0.7)
	if push != Vector3.ZERO:
		player.knock(push, up)
	if god:
		return
	player.hp -= k
	if player.hp <= 0.0:
		caught()


## Nessuna morte mostrata: dissolvenza e ritorno all'ultimo riparo.
func caught() -> void:
	if player.state == Narem.S.DEAD:
		return
	player.set_state(Narem.S.DEAD)
	_fade(1.0, 0.7)
	await get_tree().create_timer(1.3).timeout
	respawn()
	say("Ripreso dall'ultimo riparo", 3.0)
	_fade(0.0, 0.9)


func respawn() -> void:
	player.hp = 1.0
	eco.heat = 0.0
	eco.thump = Vector3.INF
	var p := safe_spot
	player.teleport(sector.at(p.x, p.z, 0.1), _safe_yaw)
	cam.snap(_safe_yaw)
	worm.place(worm._roam(), 0.0)
	# Il mezzo torna accanto al riparo: nessun blocco se era rimasto lontano o rovesciato.
	if rover.global_position.distance_to(p) > 45.0 or not rover.upright():
		rover.place(_park(p), _safe_yaw)


func _park(p: Vector3) -> Vector3:
	for r: float in [7.0, 11.0, 15.0, 20.0, 26.0]:
		for i in 12:
			var a := i * TAU / 12.0
			var q := p + Vector3(cos(a), 0, sin(a)) * r
			if sector.normal(q.x, q.z, 2.0).y > 0.93 and _clear(q, 2.1):
				return sector.at(q.x, q.z, 0.4)
	return sector.at(p.x + 6.0, p.z, 0.4)


func _clear(p: Vector3, r: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	q.shape = s
	q.transform.origin = sector.at(p.x, p.z, r + 0.35)
	q.collision_mask = 1 | 16
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _fade(a: float, s: float) -> void:
	create_tween().tween_property(_black, "color:a", a, s)


func _physics_process(dt: float) -> void:
	if not ready_done:
		return
	_calm += dt
	if _calm > 7.0:
		player.hp = minf(1.0, player.hp + 0.05 * dt)
	# Lettura diretta: un riposizionamento non deve lasciare un riparo sulla sabbia.
	if player.state == Narem.S.FOOT and sector.rock_dist(player.global_position.x, player.global_position.z) <= 0.5 and player.is_on_floor() and player.speed < 5.0:
		safe_spot = player.global_position
		_safe_yaw = player.rotation.y


func _what() -> String:
	if chapter:
		var s := chapter.prompt()
		if s != "":
			return s
	return "%s  %s" % [Settings.hint("interact"), Loc.t("Sali sul mezzo")] if near_rover() else ""


## Menu iniziale sopra la scena viva.
func _start_menu() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.set_state(Narem.S.CUTSCENE)
	_hint.visible = false
	_menu = VBoxContainer.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_menu.offset_left = 90
	_menu.offset_top = -170
	_menu.add_theme_constant_override("separation", 10)
	_hud.add_child(_menu)
	var t := Label.new()
	t.text = Loc.t(chapter.data.chapter)
	t.add_theme_font_size_override("font_size", 46)
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	_menu.add_child(t)
	var items := [["m_new", func() -> void: _go("new")], ["m_free", func() -> void: _go("free")], ["m_lang", func() -> void: _lang()], ["m_quit", func() -> void: get_tree().quit()]]
	if Save.exists():
		items.push_front(["m_continue", func() -> void: _go("continue")])
	for q: Array in items:
		var b := Button.new()
		b.text = Loc.t(q[0])
		b.custom_minimum_size = Vector2(300, 42)
		b.pressed.connect(q[1])
		_menu.add_child(b)
	(_menu.get_child(1) as Button).grab_focus()


func _lang() -> void:
	Settings.set_v("lang", "en" if Loc.lang() == "it" else "it")
	_hint.text = Loc.t("help_m6r")
	if _menu:
		_menu.queue_free()
		_start_menu()
	else:
		_fill_pause()


func _go(k: String) -> void:
	_menu.queue_free()
	_menu = null
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_hint.visible = true
	_hint_t = 16.0
	player.teleport(player.global_position, player.rotation.y)
	if k == "continue" and chapter.resume():
		return
	if k == "free":
		chapter.explore()
	else:
		Save.wipe()
		chapter.begin()


func near_rover() -> bool:
	return player.state == Narem.S.FOOT and player.global_position.distance_to(rover.global_position) < 3.6


func interact() -> void:
	match player.state:
		Narem.S.DRIVING:
			if absf(rover.speed) > 1.2:
				say("Ferma il mezzo prima di scendere")
			elif not player.leave():
				say("Nessuno spazio per scendere: sposta il mezzo")
		Narem.S.ENTERING:
			player.cancel()
		Narem.S.RIDING:
			player.dismount()
		Narem.S.FOOT:
			if chapter and chapter.current() != "":
				chapter.use()
			elif near_rover():
				if player.can_enter(rover):
					player.enter(rover)
				else:
					say("Da qui non si riesce a salire")


func _notification(w: int) -> void:
	if w == NOTIFICATION_APPLICATION_FOCUS_OUT and ready_done and not get_tree().paused and not auto and not _menu:
		toggle_pause()


func _process(dt: float) -> void:
	if not ready_done:
		return
	_msg_t -= dt
	_prompt.text = _msg if _msg_t > 0.0 else _what()
	_prompt.visible = chapter == null or not chapter.cine
	_hint_t -= dt
	if _hint_t < 0.0:
		_hint.modulate.a = move_toward(_hint.modulate.a, 0.0, dt)
	if chapter and _menu == null:
		_hint.visible = not chapter.cine and not chapter.talking()
	for p in _storm:
		var c := get_viewport().get_camera_3d().global_position
		p.global_position = Vector3(c.x - 26.0, sector.height(c.x, c.z) + 5.0, c.z - 12.0)