class_name M6RSound
extends Node
## Suono del deserto. Ascolta lo stato del gioco e non lo modifica mai.
## Registrazioni CC0 lavorate da tools/m6r/sound_build.py; musica originale.

const DIR := "res://assets/m6r/sound/"
const ENGINE := [43.0, 58.0, 64.0, 70.0, 75.0, 82.0]      # fondamentale misurata di ogni giro
const GEARS := [0.0, 4.6, 9.2, 15.5]
const TRACKS := ["music_calm", "music_tense", "music_ride", "music_ship"]

var box: Node
var canyon := 0.0                          # 0 aperto, 1 fra le pareti
var rpm := 0.0
var counts := {}                           # quante volte e' partito ogni suono (prove)
var track := ""

var _cache := {}
var _flat := {}                            # nome -> letto non spaziale
var _eng: Array[AudioStreamPlayer3D] = []
var _tyre: AudioStreamPlayer3D
var _rumble: AudioStreamPlayer3D
var _crawl: AudioStreamPlayer3D
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0
var _reverb: AudioEffectReverb
var _bus := 0
var _wstate := 0
var _bugs := {}
var _pst := 0
var _far_t := 40.0
var _chirp := 3.0
var _probe := 0.0
var _hush := 6.0
var _hold := 0.0
var _duck := 0.0
var _power := 0.0
var _last_step := {}
var _clock := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_bus = AudioServer.get_bus_index("World")
	if _bus < 0:
		AudioServer.add_bus()
		_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_bus, "World")
		AudioServer.set_bus_send(_bus, "SFX")
		_reverb = AudioEffectReverb.new()
		_reverb.room_size = 0.86
		_reverb.damping = 0.62
		_reverb.predelay_msec = 95.0
		_reverb.hipass = 0.12
		_reverb.wet = 0.0
		AudioServer.add_bus_effect(_bus, _reverb)
	else:
		_reverb = AudioServer.get_bus_effect(_bus, 0)
	for n: String in ["wind_loop", "canyon_loop", "storm_loop", "ship_loop"]:
		_flat[n] = _bed(n, "SFX")
	for n: String in TRACKS:
		_flat[n] = _bed(n, "Music")
	for i in 6:
		_eng.append(_spot("engine_%d" % i, 9.0, 170.0))
	_tyre = _spot("slide_loop", 6.0, 70.0)
	_rumble = _spot("rumble_loop", 34.0, 260.0)
	_crawl = _spot("slide_loop", 20.0, 150.0)
	for i in 20:
		_pool.append(_spot("", 8.0, 120.0))
	for b: Node in box.find_children("*", "", true, false):
		_wire(b)
	get_tree().node_added.connect(_wire)


## Ogni corpo umano avvisa quando un piede tocca davvero.
func _wire(n: Node) -> void:
	if n is Body and not (n as Body).stepped.is_connected(_step):
		(n as Body).stepped.connect(_step.bind(n))


func _exit_tree() -> void:
	for p in get_children():
		p.stop()
		p.stream = null
	_cache.clear()


func _stream(n: String) -> AudioStream:
	if n == "":
		return null
	if not _cache.has(n):
		var p := DIR + n + ".ogg"
		var s: AudioStream = load(p) if ResourceLoader.exists(p) else null
		if s == null:
			push_error("Suono mancante: " + n)
		elif n.ends_with("_loop"):
			(s as AudioStreamOggVorbis).loop = true
		_cache[n] = s
	return _cache[n]


func _bed(n: String, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _stream(n)
	p.bus = bus
	p.volume_db = -80.0
	add_child(p)
	return p


func _spot(n: String, unit: float, far: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = _stream(n)
	p.bus = "World"
	p.unit_size = unit
	p.max_distance = far
	p.max_db = 3.0
	p.attenuation_filter_cutoff_hz = 9000.0
	p.volume_db = -80.0
	add_child(p)
	return p


## Volume lineare morbido; sotto soglia il canale si ferma e non costa nulla.
func _level(p: Node, v: float, dt: float, rate := 3.0) -> void:
	var c := lerpf(db_to_linear(p.volume_db), v, 1.0 - exp(-rate * dt))
	p.volume_db = linear_to_db(maxf(c, 0.0001))
	if c > 0.004 and v > 0.0 and not p.playing:
		p.play(_rng.randf() * p.stream.get_length() * 0.6 if p.stream.get("loop") else 0.0)
	elif c <= 0.0015 and v <= 0.0 and p.playing:
		p.stop()


func at(n: String, pos: Vector3, db := 0.0, unit := 8.0, vary := 0.05) -> void:
	counts[n.rstrip("0123456789").trim_suffix("_")] = int(counts.get(n.rstrip("0123456789").trim_suffix("_"), 0)) + 1
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _stream(n)
	p.unit_size = unit
	p.max_distance = unit * 14.0
	p.volume_db = db
	p.pitch_scale = 1.0 + _rng.randf_range(-vary, vary)
	p.global_position = pos
	p.play()


func _step(_side: String, pos: Vector3, who: Body) -> void:
	var me: bool = who == box.player.body
	if not me and pos.distance_to(box.cam.global_position) > 28.0:
		return
	if me and not box.player.state in [Narem.S.FOOT, Narem.S.ENTERING, Narem.S.EXITING, Narem.S.CUTSCENE, Narem.S.INTERACTION]:
		return
	if _clock - float(_last_step.get(who, -9.0)) < 0.13:
		return
	_last_step[who] = _clock
	var v: float = box.player.speed if me else 1.4
	if v < 0.2:
		return
	var k := "rock" if box.sector.rock_dist(pos.x, pos.z) <= 0.3 else ("soft" if me and box.player.sneak else "sand")
	at("step_%s_%d" % [k, _rng.randi_range(1, 6)], pos, lerpf(-7.0, 2.0, clampf(v / 5.0, 0.0, 1.0)) - (6.0 if box.player.sneak and me else 0.0), 5.0, 0.07)


func thump(pos: Vector3) -> void:
	at("thump", pos, 5.0, 22.0, 0.015)


func _process(dt: float) -> void:
	if not box.ready_done:
		return
	_clock += dt
	var cp: Vector3 = box.get_viewport().get_camera_3d().global_position
	_space(cp, dt)
	_vehicle(dt)
	_worm(cp, dt)
	_fauna(cp, dt)
	_body(dt)
	_music(dt)


## Quanto le pareti chiudono il cielo intorno all'ascolto.
func _space(cp: Vector3, dt: float) -> void:
	_probe -= dt
	if _probe <= 0.0:
		_probe = 0.4
		var n := 0.0
		for i in 10:
			var a := i * TAU / 10.0
			var best := 0.0
			for r: float in [14.0, 28.0, 45.0, 65.0]:
				best = maxf(best, (box.sector.height(cp.x + cos(a) * r, cp.z + sin(a) * r) - cp.y) / r)
			n += clampf((best - 0.22) * 3.0, 0.0, 1.0) * 0.1
		canyon = lerpf(canyon, clampf((n - 0.25) * 1.7, 0.0, 1.0), 0.35)
	_reverb.wet = 0.02 + 0.26 * canyon
	var storm: bool = box.weather == "storm"
	var hi := clampf((cp.y - box.sector.height(cp.x, cp.z) - 2.0) / 20.0, 0.0, 1.0)
	var fast := clampf(box.rover.speed / 15.0, 0.0, 1.0) if box.player.driving else (0.8 if box.player.state == Narem.S.RIDING else 0.0)
	_level(_flat.wind_loop, 0.0 if storm else 0.62 + 0.25 * hi + 0.55 * fast - 0.25 * canyon, dt, 1.2)
	_level(_flat.canyon_loop, canyon * (1.3 if storm else 0.85), dt, 0.8)
	_level(_flat.storm_loop, 0.95 if storm else 0.0, dt, 0.7)
	_level(_flat.ship_loop, 0.75 if box.chapter and box.chapter.cine and box.chapter.flags.has("ship") else 0.0, dt, 0.35)


func _vehicle(dt: float) -> void:
	var r: Rover = box.rover
	var on := r.driver != null
	_power = move_toward(_power, 1.0 if on else 0.0, dt * (1.6 if on else 0.9))
	var v := absf(r.speed) / (0.55 if box.weather == "storm" else 1.0)
	var g := 0
	while g < 2 and v > GEARS[g + 1]:
		g += 1
	var u := inverse_lerp(GEARS[g], GEARS[g + 1], v)
	var gas := Input.get_action_strength("forward") if on and box.controls_free() else 0.0
	var want := 0.05 + clampf(u, 0.0, 1.0) * (0.72 - 0.06 * g) + 0.16 * g * (1.0 - u) + 0.14 * gas
	rpm = lerpf(rpm, want * _power, 1.0 - exp(-(9.0 if want < rpm else 4.5) * dt))
	var f := lerpf(36.0, 92.0, rpm)
	var tot := 0.0
	var w := []
	for i in 6:
		var x := absf(log(f / ENGINE[i])) / 0.20
		w.append(maxf(0.0, 1.0 - x * 0.75))
		tot += w[i]
	if tot < 0.01:
		w[0 if f < 60.0 else 5] = 1.0
		tot = 1.0
	for i in 6:
		_eng[i].global_position = r.global_position + Vector3.UP * 0.6
		_eng[i].pitch_scale = clampf(f / ENGINE[i], 0.55, 1.6)
		_level(_eng[i], _power * sqrt(w[i] / tot) * (0.42 + 0.30 * gas + 0.22 * rpm), dt, 14.0)
	_tyre.global_position = r.global_position
	_tyre.pitch_scale = 0.9 + clampf(v / 30.0, 0.0, 0.5)
	_level(_tyre, clampf(absf(r.speed) / 14.0, 0.0, 1.0) * 0.8 + clampf(absf(r.lateral) / 4.0, 0.0, 0.7) if r.is_on_floor() else 0.0, dt, 8.0)


func _worm(cp: Vector3, dt: float) -> void:
	var w: Creature = box.worm
	var n := w.nearest(cp, 0.0, 110.0)
	var p := w.point(n.x)
	_rumble.global_position = Vector3(p.x, maxf(p.y, w.ground(p) - 1.0), p.z)
	_crawl.global_position = _rumble.global_position
	var up := clampf((w._peak + 13.5) / 6.0, 0.0, 1.0)
	var v := clampf(w.speed / 11.0, 0.0, 1.3)
	var on: bool = w.enabled and w.visible
	_level(_rumble, (0.25 + 0.95 * up) * v if on else 0.0, dt, 2.0)
	_rumble.pitch_scale = 0.85 + 0.22 * v
	_level(_crawl, up * v * 0.9 if on else 0.0, dt, 3.0)
	if w.state != _wstate:
		if w.state == Creature.W.STRIKE:
			_armed = true
		elif w.state == Creature.W.CALLED or w.state == Creature.W.HUNT:
			at("worm_far", p, 2.0, 60.0, 0.06)
		_wstate = w.state
	if _armed and w._burst.emitting:
		_armed = false
		at("breach", w._burst.global_position, 7.0, 40.0, 0.04)
	_far_t -= dt
	if _far_t < 0.0:
		_far_t = _rng.randf_range(55.0, 110.0)
		if on and n.y > 70.0 and w.state == Creature.W.ROAM:
			at("worm_far", p, 0.0, 60.0, 0.10)


var _armed := false
var _open := false


func _fauna(cp: Vector3, dt: float) -> void:
	_chirp -= dt
	var near: Array[Bug] = []
	for b: Bug in box.life.bugs:
		if b.kind == "sferza":
			var was: int = _bugs.get(b, 0)
			if b.state != was:
				_bugs[b] = b.state
				if b.global_position.distance_to(cp) < 45.0:
					if b.state == Bug.B.ALERT:
						at("sferza_warn", b.global_position, 3.0, 9.0)
					elif b.state == Bug.B.LUNGE:
						at("sferza_bite", b.global_position, 0.0, 9.0)
		elif b.visible and b.global_position.distance_to(cp) < 16.0:
			near.append(b)
	if _chirp < 0.0:
		_chirp = _rng.randf_range(0.9, 3.4)
		if not near.is_empty():
			at("scarab_%d" % _rng.randi_range(1, 3), near[_rng.randi() % near.size()].global_position, -5.0, 4.0, 0.12)


func _body(_dt: float) -> void:
	var s: int = box.player.state
	if s != _pst:
		if s == Narem.S.MOUNTING or s == Narem.S.DISMOUNTING:
			at("whoosh", box.player.global_position, -2.0, 8.0)
		_pst = s


func want() -> String:
	var ch: Chapter = box.chapter
	if ch and ch.cine and ch.flags.has("ship"):
		return "music_ship"
	if box.player.state in [Narem.S.RIDING, Narem.S.MOUNTING]:
		return "music_ride"
	if box.worm.state in [Creature.W.HUNT, Creature.W.STRIKE, Creature.W.CALLED] or box.eco.heat > 0.62 or (ch and ch.running and ch.step.id == "c3_escape"):
		return "music_tense"
	return "music_calm"


## Musica rada: il tema quieto suona una volta e poi lascia il deserto da solo.
func _music(dt: float) -> void:
	_hold -= dt
	var q := want()
	if q != track and (_hold <= 0.0 or q in ["music_ride", "music_ship"]):
		track = q
		_hold = 9.0
		_hush = 0.0 if q != "music_calm" or (box.chapter and box.chapter.cine) else 14.0
		if q != "music_calm":
			_flat[q].stop()
	if track == "music_calm" and box.chapter and box.chapter.cine and not _open:
		_open = true
		_hush = 1.5
	_hush -= dt
	for n: String in TRACKS:
		var p: AudioStreamPlayer = _flat[n]
		var on := n == track and _hush <= 0.0
		if on and p.playing and p.get_playback_position() > p.stream.get_length() - 0.4:
			_hush = _rng.randf_range(70.0, 120.0) if n == "music_calm" else 1.5
			p.stop()
			p.volume_db = -80.0
			continue
		_level(p, (0.62 if n != "music_calm" else 0.5) if on else 0.0, dt, 2.2 if on else 0.8)
	# Le parole restano davanti.
	var talk: bool = box.chapter != null and box.chapter._voice.playing
	_duck = move_toward(_duck, 1.0 if talk else 0.0, dt * 3.0)
	for b: Array in [["Music", "vol_music", 7.0], ["SFX", "vol_sfx", 4.0]]:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(b[0]), linear_to_db(maxf(float(Settings.get_v(b[1])), 0.0001)) - b[2] * _duck)