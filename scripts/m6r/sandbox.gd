class_name Sandbox
extends Node3D
## Prova artistica M6R-A: un settore, tre luci, Narem, mezzo, rifugio e verme. Nessuna missione.

const START := Vector3(-38.0, 0, -31.0)
const HELP := "WASD muovi   Mouse guarda   Shift corri   C andatura irregolare   Spazio salta / freno   E sali o scendi dal mezzo   R raddrizza\n1 giorno   2 tramonto   3 tempesta   N richiama il passaggio del verme   H nascondi testo   Esc pausa"

var sector: Sector
var light: LightRig
var player: Narem
var rover: Rover
var worm: Creature
var cam: OrbitCam
var args := {}
var limit := 236.0
var auto := false
var ready_done := false
var _storm: Array[CPUParticles3D] = []
var _hud: CanvasLayer
var _hint: Label
var _prompt: Label
var _pause: Control
var _hint_t := 16.0
var _msg := ""
var _msg_t := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	auto = ["shots", "suite", "bench", "film", "qa"].any(func(k: String) -> bool: return args.has(k))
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
	worm = Creature.new()
	worm.box = self
	cam = OrbitCam.new()
	cam.box = self
	add_child(cam)
	add_child(worm)
	_storm_fx()
	quality(args.get("quality", "medium"))
	set_light(args.get("light", "day"))
	rover.place(sector.at(-24, -30, 0.3), deg_to_rad(-150))
	player.teleport(sector.at(START.x, START.z, 0.1), deg_to_rad(180))
	cam.snap(deg_to_rad(-160))
	_hint.text = HELP
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not DisplayServer.get_name() == "headless" else Input.MOUSE_MODE_VISIBLE
	ready_done = true
	if auto:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var s: Node = load("res://tests/m6r_%s.gd" % ("b0" if args.has("qa") else "shots" if args.has("shots") else (("film" if args["film"] == "1" else "film_" + String(args["film"])) if args.has("film") else "tests"))).new()
		s.set("box", self)
		add_child(s)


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


func controls_free() -> bool:
	return ready_done and not get_tree().paused


func say(t: String, s := 2.5) -> void:
	_msg = t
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


func set_light(k: String) -> void:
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
	for q: Array in [["Riprendi", func() -> void: toggle_pause()], ["Qualita' media", func() -> void: quality("medium")], ["Qualita' bassa", func() -> void: quality("low")],
			["Schermo intero", func() -> void: _full()], ["Torna al rifugio", func() -> void: _home()], ["Esci", func() -> void: get_tree().quit()]]:
		var b := Button.new()
		b.text = q[0]
		b.custom_minimum_size.y = 40
		b.pressed.connect(q[1])
		v.add_child(b)
	_pause.visible = false
	_hud.add_child(_pause)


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
	if player.driving:
		rover.speed = 0.0
		rover.occupied = false
	rover.place(sector.at(-24, -30, 0.3), deg_to_rad(-150))
	player.teleport(sector.at(START.x, START.z, 0.1), PI)
	toggle_pause()


func toggle_pause() -> void:
	var p := not get_tree().paused
	get_tree().paused = p
	_pause.visible = p
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p else Input.MOUSE_MODE_CAPTURED
	if p:
		(_pause.get_child(0).get_child(0) as Button).grab_focus()


func _unhandled_input(e: InputEvent) -> void:
	if not ready_done:
		return
	if e.is_action_pressed("pause"):
		toggle_pause()
	elif e.is_action_pressed("interact") and controls_free():
		interact()
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_1: set_light("day")
			KEY_2: set_light("sunset")
			KEY_3: set_light("storm")
			KEY_N: worm.call_pass()
			KEY_H:
				_hint.visible = not _hint.visible
				_hint.modulate.a = 1.0
				_hint_t = 1e9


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
		Narem.S.FOOT:
			if near_rover():
				if player.can_enter(rover):
					player.enter(rover)
				else:
					say("Da qui non si riesce a salire")


func _notification(w: int) -> void:
	if w == NOTIFICATION_APPLICATION_FOCUS_OUT and ready_done and not get_tree().paused and not auto:
		toggle_pause()


func _process(dt: float) -> void:
	if not ready_done:
		return
	_msg_t -= dt
	_prompt.text = _msg if _msg_t > 0.0 else ("E  Sali sul mezzo" if near_rover() else "")
	_hint_t -= dt
	if _hint_t < 0.0:
		_hint.modulate.a = move_toward(_hint.modulate.a, 0.0, dt)
	for p in _storm:
		var c := get_viewport().get_camera_3d().global_position
		p.global_position = Vector3(c.x - 26.0, sector.height(c.x, c.z) + 5.0, c.z - 12.0)