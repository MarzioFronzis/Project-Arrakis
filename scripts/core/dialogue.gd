class_name Dialogue
extends Node
## Coda di battute con voce e sottotitoli. La callback finale scatta una sola volta, anche saltando.

var world: World
var current := ""
var _queue: Array = []
var _cb := Callable()
var _left := 0.0
var _gap := 0.0
var _lock := false


func play(seq: String, cb := Callable(), lock := false) -> void:
	# Una sequenza nuova non deve perdere gli effetti della precedente.
	if busy():
		stop()
	_queue = (Loc.sequences.get(seq, []) as Array).duplicate()
	_cb = cb
	_lock = lock
	_gap = 0.0
	_next()


func busy() -> bool:
	return current != "" or not _queue.is_empty() or _cb.is_valid()


func locks() -> bool:
	return _lock and busy()


func stop() -> void:
	_queue.clear()
	_finish()


func _next() -> void:
	if _queue.is_empty():
		_finish()
		return
	current = _queue.pop_front()
	var v := Loc.voice(current)
	var text := Loc.line(current)
	_left = maxf(v.get_length() + 0.25 if v else 0.0, 1.0 + text.length() * 0.045)
	Audio.say(v)
	world.hud.subtitle(Loc.speaker(current), text)


func _finish() -> void:
	current = ""
	_lock = false
	Audio.say(null)
	world.hud.subtitle("", "")
	var c := _cb
	_cb = Callable()
	if c.is_valid():
		c.call()


func skip_line() -> void:
	if current != "":
		_left = 0.0
		_gap = 0.0


func _process(dt: float) -> void:
	if current == "":
		return
	if Input.is_action_just_pressed("skip") and not world.camera.cinematic:
		skip_line()
	_left -= dt
	if _left <= 0.0:
		_gap += dt
		if _gap > 0.22:
			_gap = 0.0
			_next()
