extends Node
## Bus, effetti, ambienti in loop, musica con dissolvenza e voci.

const DIRS := ["sfx", "ambience", "music"]

var _cache := {}
var _loops := {}
var _pool: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _voice: AudioStreamPlayer
var _music: AudioStreamPlayer
var _music_name := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b: String in ["Music", "SFX", "Voice"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
		var q := AudioStreamPlayer3D.new()
		q.bus = "SFX"
		q.unit_size = 18.0
		q.max_distance = 420.0
		add_child(q)
		_pool3d.append(q)
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Voice"
	add_child(_voice)
	Settings.changed.connect(apply)
	apply()


func apply() -> void:
	for pair: Array in [["Master", "vol_master"], ["Music", "vol_music"], ["SFX", "vol_sfx"], ["Voice", "vol_voice"]]:
		var i := AudioServer.get_bus_index(pair[0])
		var v := float(Settings.get_v(pair[1]))
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.001)


func stream(n: String) -> AudioStream:
	if _cache.has(n):
		return _cache[n]
	var s: AudioStream = null
	for d: String in DIRS:
		var p := "res://assets/audio/%s/%s.ogg" % [d, n]
		if ResourceLoader.exists(p):
			s = load(p)
			if d != "sfx" or n.ends_with("_loop"):
				(s as AudioStreamOggVorbis).loop = true
			break
	if s == null:
		push_warning("Audio mancante: " + n)
	_cache[n] = s
	return s


func play(n: String, db := 0.0, pitch := 1.0) -> void:
	for p in _pool:
		if not p.playing:
			p.stream = stream(n)
			p.volume_db = db
			p.pitch_scale = pitch
			p.play()
			return


func play_at(n: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	for p in _pool3d:
		if not p.playing:
			p.stream = stream(n)
			p.global_position = pos
			p.volume_db = db
			p.pitch_scale = pitch
			p.play()
			return


## Loop persistente con volume lineare 0..1; a zero viene fermato.
func loop(n: String, vol: float, pitch := 1.0) -> void:
	var p: AudioStreamPlayer = _loops.get(n)
	if p == null:
		if vol <= 0.01:
			return
		p = AudioStreamPlayer.new()
		p.bus = "SFX"
		p.stream = stream(n)
		add_child(p)
		_loops[n] = p
	if vol <= 0.01:
		if p.playing:
			p.stop()
		return
	p.volume_db = linear_to_db(vol)
	p.pitch_scale = maxf(pitch, 0.05)
	if not p.playing:
		p.play()


func stop_loops() -> void:
	for p: AudioStreamPlayer in _loops.values():
		p.stop()
	_voice.stop()


func music(n: String) -> void:
	if n == _music_name:
		return
	_music_name = n
	if _music:
		var old := _music
		var tw := create_tween()
		tw.tween_property(old, "volume_db", -60.0, 3.0)
		tw.tween_callback(old.queue_free)
		_music = null
	if n == "":
		return
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.stream = stream(n)
	_music.volume_db = -40.0
	add_child(_music)
	_music.play()
	create_tween().tween_property(_music, "volume_db", -4.0, 3.0)


func say(s: AudioStream) -> void:
	_voice.stop()
	if s:
		_voice.stream = s
		_voice.play()


## Rilascia i flussi prima dell'uscita; il thread del mixer ha bisogno di un istante reale.
func shutdown() -> void:
	_music_name = ""
	for c in get_children():
		c.set("stream", null)
	_cache.clear()
	OS.delay_msec(200)


func set_voice_paused(p: bool) -> void:
	_voice.stream_paused = p
	for l: AudioStreamPlayer in _loops.values():
		l.stream_paused = p
