class_name World
extends Node3D
## Radice di gioco: collega terreno, attori, missione e interfaccia; gestisce le transizioni di controllo.

signal quit_to_menu

var field: TerrainField
var streamer: TerrainStreamer
var atmosphere: Atmosphere
var player: Player
var vehicle: Vehicle
var worm: Worm
var camera: CameraRig
var hud: Hud
var dialogue: Dialogue
var mission: Mission
var interactables: Array[Dictionary] = []
var focus_item := {}
var load_data := {}
var has_signaler := false
var thumper: Node3D
var thumper_time := 0.0
var time_played := 0.0
var dead_time := 0.0
var _mount := {}
var _pulse := 0.0
var _last_pos := Vector3.ZERO
var _travel := Vector3.ZERO

static var _puff: Mesh


static func puff_mesh() -> Mesh:
	if _puff:
		return _puff
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = load("res://assets/textures/puff.png")
	m.albedo_color = Color("#d3ab7a")
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	_puff = q
	return q


static func puff_ramp(a: float) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, a), Color(1, 1, 1, 0)])
	return g


static func clear_static() -> void:
	_puff = null


func _ready() -> void:
	field = TerrainField.new(int(load_data.get("seed", TerrainField.DEFAULT_SEED)))
	streamer = TerrainStreamer.new()
	streamer.view = Settings.preset()["view"]
	add_child(streamer)
	streamer.setup(field, Mats.get_mat("terrain"), Props.pebble())
	Props.build_all(self, field)
	camera = CameraRig.new()
	camera.world = self
	add_child(camera)
	atmosphere = Atmosphere.new()
	atmosphere.world = self
	add_child(atmosphere)
	player = Player.new()
	player.world = self
	add_child(player)
	vehicle = Vehicle.new()
	vehicle.world = self
	add_child(vehicle)
	worm = Worm.new()
	worm.world = self
	add_child(worm)
	hud = Hud.new()
	hud.world = self
	add_child(hud)
	dialogue = Dialogue.new()
	dialogue.world = self
	add_child(dialogue)
	mission = Mission.new()
	mission.world = self
	add_child(mission)
	player.died.connect(_on_died)
	worm.threw_rider.connect(_on_thrown)
	Settings.changed.connect(_on_settings)
	streamer.focus = player
	mission.start(load_data)
	_last_pos = player.global_position


func _on_settings() -> void:
	streamer.view = Settings.preset()["view"]


func ui_blocked() -> bool:
	return get_tree().paused or hud.modal() or camera.cinematic


func listener() -> Vector3:
	return player.global_position


func target_pos() -> Vector3:
	return vehicle.global_position if player.mode == Player.Mode.DRIVING else player.global_position


func travel_dir() -> Vector3:
	return _travel


func near_refuge(p: Vector3) -> bool:
	return Vector2(p.x + 620.0, p.z - 620.0).length() < 150.0


## Sorgente piu' forte: [posizione, raggio di udibilita'].
func vibration() -> Array:
	if thumper and thumper_time > 0.0:
		return [thumper.global_position, 400.0]
	if player.mode == Player.Mode.DRIVING:
		return [vehicle.global_position, vehicle.vibration()]
	return [player.global_position, player.vibration()]


func add_interactable(id: String, node: Node3D, radius: float, prompt: String, cb: Callable, cond := Callable()) -> void:
	interactables.append({"id": id, "node": node, "radius": radius, "prompt": prompt, "cb": cb, "cond": cond})


func remove_interactable(id: String) -> void:
	interactables = interactables.filter(func(d: Dictionary) -> bool: return d["id"] != id)


func _find_focus() -> Dictionary:
	if not player.controls_free() or dialogue.locks():
		return {}
	var best := {}
	var bd := INF
	for d in interactables:
		var c: Callable = d["cond"]
		if c.is_valid() and not c.call():
			continue
		var q := player.global_position.distance_to((d["node"] as Node3D).global_position)
		if q < d["radius"] and q < bd:
			bd = q
			best = d
	return best


func _physics_process(dt: float) -> void:
	time_played += dt
	_travel = (target_pos() - _last_pos) / maxf(dt, 0.001)
	_travel.y = 0
	_last_pos = target_pos()
	streamer.heading = _travel / 20.0
	_thump(dt)
	if player.mode == Player.Mode.DEAD:
		dead_time += dt
		if dead_time > 2.2:
			mission.respawn()
		return
	focus_item = _find_focus()
	if not _mount.is_empty() or ui_blocked():
		return
	if Input.is_action_just_pressed("interact"):
		_interact()


func _interact() -> void:
	match player.mode:
		Player.Mode.DRIVING:
			if vehicle.exit():
				mission.event("exit_vehicle")
			else:
				hud.toast("toast_slow_down")
		Player.Mode.RIDING:
			request_dismount()
		Player.Mode.FOOT:
			if can_mount():
				start_mount()
			elif not focus_item.is_empty():
				(focus_item["cb"] as Callable).call()
			elif near_vehicle():
				vehicle.enter(player)
				camera.snap(vehicle.rotation.y)
				mission.event("enter_vehicle")
			elif can_place_signaler():
				place_signaler()


func near_vehicle() -> bool:
	return player.controls_free() and vehicle.can_enter() and player.global_position.distance_to(vehicle.global_position) < 3.8


func prompt() -> String:
	if ui_blocked() or not _mount.is_empty():
		return ""
	match player.mode:
		Player.Mode.FOOT:
			if can_mount(): return "prompt_mount"
			if not focus_item.is_empty(): return focus_item["prompt"]
			if near_vehicle(): return "prompt_enter"
			if can_place_signaler(): return "prompt_place"
		Player.Mode.DRIVING:
			if vehicle.flipped: return "prompt_flip"
			if absf(vehicle.speed) < 3.0: return "prompt_exit"
		Player.Mode.RIDING:
			if dismount_spot() != Vector3.INF and mission.wants_dismount(): return "prompt_dismount"
	return ""


# --- Richiamo -------------------------------------------------------------

func can_place_signaler() -> bool:
	if not has_signaler or thumper != null or not player.controls_free() or worm.active():
		return false
	var p := player.global_position
	if not mission.may_call(p):
		return false
	if field.rock(p.x, p.z) > 0.02 or not field.inside(p.x, p.z, 60.0) or near_refuge(p):
		return false
	for i in 8:
		var a := TAU * i / 8.0
		if field.rock(p.x + cos(a) * 9.0, p.z + sin(a) * 9.0) > 0.3:
			return false
	return true


func place_signaler() -> void:
	player.act(1.0)
	thumper = Props.signaler()
	var f := -player.global_basis.z
	thumper.position = field.at(player.global_position.x + f.x * 1.3, player.global_position.z + f.z * 1.3)
	add_child(thumper)
	thumper_time = 90.0
	_pulse = 0.0
	mission.event("placed")


## Direzione verso la sabbia aperta, opposta alla roccia piu' vicina.
func open_direction(p: Vector3) -> Vector3:
	var g := Vector3.ZERO
	for i in 16:
		var a := TAU * i / 16.0
		for d: float in [15.0, 30.0, 50.0]:
			g -= Vector3(cos(a), 0, sin(a)) * field.rock(p.x + cos(a) * d, p.z + sin(a) * d) / d
	return g.normalized() if g.length() > 0.001 else -camera.global_basis.z.slide(Vector3.UP).normalized()


func _thump(dt: float) -> void:
	if thumper == null:
		return
	thumper_time -= dt
	_pulse += dt
	var h := thumper.get_node("Hammer") as Node3D
	var ph := fmod(_pulse, 1.15) / 1.15
	h.position.y = 0.55 * (1.0 - pow(maxf(0.0, ph * 1.6 - 0.6), 3.0)) if ph < 0.98 else 0.0
	if int(_pulse / 1.15) != int((_pulse - dt) / 1.15):
		Audio.play_at("thump", thumper.global_position, 4.0)
		if _pulse > 5.0 and worm.state in [Worm.State.QUIET, Worm.State.SEARCH, Worm.State.RETREAT] and thumper_time > 0.0 and not worm.has_meta("answered"):
			if worm.call_to(thumper.global_position):
				worm.set_meta("answered", true)
				Audio.play("worm_call", 0.0)
				mission.event("called")
	var over: bool = worm.has_meta("answered") and worm.state != Worm.State.CALLED
	if over or thumper_time <= 0.0:
		clear_thumper()
		mission.event("call_over")


func clear_thumper() -> void:
	if thumper:
		thumper.queue_free()
		thumper = null
	thumper_time = 0.0
	if worm.has_meta("answered"):
		worm.remove_meta("answered")


# --- Cavalcata ------------------------------------------------------------

func can_mount() -> bool:
	return player.controls_free() and worm.state == Worm.State.CALLED and worm.mountable and mission.may_mount() and worm.mount_distance(player.global_position) < 7.5


func start_mount() -> void:
	player.set_mode(Player.Mode.MOUNTING)
	streamer.focus = player
	_mount = {"k": "on", "t": 0.0, "from": player.global_transform}
	worm.begin_ride()
	clear_thumper()
	Audio.play("grip", 0.0)
	Audio.play_at("worm_roar", worm.pos, 0.0, 0.8)
	mission.event("mounting")


## Punto di discesa valido accanto al corpo: sabbia o roccia praticabile, libera da ostacoli.
func dismount_spot() -> Vector3:
	var a := worm.anchor()
	for s: float in [-1.0, 1.0]:
		var p := a.origin + a.basis.x.slide(Vector3.UP).normalized() * s * (Worm.RADIUS + 3.2)
		if not field.inside(p.x, p.z, 8.0) or field.normal(p.x, p.z).y < 0.78 or not streamer.collider_ready(p):
			continue
		var q := PhysicsRayQueryParameters3D.create(field.at(p.x, p.z, 14.0), field.at(p.x, p.z, 0.3), 1)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return field.at(p.x, p.z, 0.15)
	return Vector3.INF


func request_dismount() -> bool:
	if player.mode != Player.Mode.RIDING or not _mount.is_empty():
		return false
	if dismount_spot() == Vector3.INF:
		hud.toast("toast_no_dismount")
		return false
	player.set_mode(Player.Mode.DISMOUNTING)
	_mount = {"k": "brake", "t": 0.0}
	return true


func _on_thrown() -> void:
	if player.mode != Player.Mode.RIDING:
		return
	hud.toast("toast_thrown")
	hud.fade(1.0, 0.7)
	player.set_mode(Player.Mode.DEAD)
	dead_time = 0.8
	worm.set_state(Worm.State.RETREAT)


func _process(dt: float) -> void:
	if _mount.is_empty():
		if player.mode == Player.Mode.RIDING:
			player.global_transform = worm.anchor()
		return
	_mount.t += dt
	var t: float = _mount.t
	match _mount.k:
		"on":
			var k := smoothstep(0.0, 1.0, clampf(t / 1.7, 0, 1))
			var a := worm.anchor()
			var from: Transform3D = _mount.from
			var x := from.interpolate_with(a, k)
			x.origin.y += sin(k * PI) * 2.6
			player.global_transform = x
			if t >= 1.7:
				_mount = {}
				player.set_mode(Player.Mode.RIDING)
				mission.event("mounted")
		"brake":
			player.global_transform = worm.anchor()
			if worm.speed < 6.5 or t > 6.0:
				var spot := dismount_spot()
				if spot == Vector3.INF:
					# Il terreno e' cambiato durante la frenata: annulla in sicurezza.
					_mount = {}
					player.set_mode(Player.Mode.RIDING)
					hud.toast("toast_no_dismount")
					return
				_mount = {"k": "off", "t": 0.0, "from": player.global_transform, "to": spot}
		"off":
			var k := clampf(t / 1.2, 0, 1)
			var from: Transform3D = _mount.from
			var to: Vector3 = _mount.to
			var p := from.origin.lerp(to, k)
			p.y = lerpf(from.origin.y, to.y, k * k) + sin(k * PI) * 1.2
			player.global_position = p
			if t >= 1.2:
				var y := worm.yaw
				_mount = {}
				worm.set_state(Worm.State.RETREAT)
				player.set_mode(Player.Mode.FOOT)
				player.teleport(to, y)
				camera.snap(camera.yaw)
				mission.event("dismounted")


func cancel_mount() -> void:
	_mount = {}


# --- Fallimento e ripristino ----------------------------------------------

func _on_died() -> void:
	if player.mode == Player.Mode.DEAD:
		return
	if vehicle.driver:
		vehicle.driver = null
	cancel_mount()
	player.set_mode(Player.Mode.DEAD)
	dead_time = 0.0
	hud.fade(1.0, 1.2)
	hud.toast("toast_down")


func _exit_tree() -> void:
	Audio.stop_loops()
