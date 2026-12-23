extends Node
## Provino B0: stessi comandi prima e dopo la revisione di animazioni e collisioni. --film=b0

var box: Sandbox


func _ready() -> void:
	_run.call_deferred()


func secs(s: float) -> void:
	for i in int(s * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func hold(a: Array, s: float) -> void:
	for k in a:
		Input.action_press(k)
	await secs(s)
	for k in a:
		Input.action_release(k)


## --close=1: camera di controllo ravvicinata, solidale al personaggio o al mezzo.
var _cc: Camera3D


func _process(_dt: float) -> void:
	if not box.args.has("close") or not box.ready_done:
		return
	if _cc == null:
		_cc = Camera3D.new()
		_cc.fov = 38.0
		add_child(_cc)
		_cc.make_current()
	var p := box.player
	var t: Vector3 = p.body.global_position + Vector3.UP * 0.95
	var a := float(box.args.get("angle", "70"))
	var b := Basis(Vector3.UP, box.rover.rotation.y + deg_to_rad(a)) if p.driving else Basis(Vector3.UP, deg_to_rad(20))
	_cc.global_position = t + b * Vector3(0, float(box.args.get("up", "0.5")), float(box.args.get("dist", "4.6")))
	_cc.global_position.y = maxf(_cc.global_position.y, box.sector.height(_cc.global_position.x, _cc.global_position.z) + 0.3)
	_cc.look_at(t + Vector3.UP * float(box.args.get("aim", "0")))


func _run() -> void:
	box._hint.visible = false
	box.worm.enabled = false
	var c := box.cam
	var part: String = box.args.get("part", "")
	if part in ["", "loco"]:
		await _loco(c)
	for side: float in [-1.0, 1.0]:
		if part in ["", "rover", "rover%d" % int(side)]:
			await _rover(c, side)
	get_tree().quit()


func _loco(c: OrbitCam) -> void:
	box.player.teleport(box.sector.at(-38, -20, 0.05), deg_to_rad(90))
	c.snap(deg_to_rad(20))
	await secs(1.5)
	await hold(["left"], 2.0)
	await secs(0.8)
	await hold(["right", "sprint"], 1.6)
	await hold(["left", "sprint"], 1.4)
	await secs(0.8)
	Input.action_press("right")
	await secs(0.5)
	await hold(["jump"], 0.1)
	await secs(1.2)
	Input.action_release("right")
	await secs(0.5)


## Salita sul mezzo da dietro e di lato, guida breve, discesa.
func _rover(c: OrbitCam, side: float) -> void:
	box.rover.place(box.sector.at(-24, -30, 0.3), deg_to_rad(-150))
	box.player.teleport(box.rover.global_transform * Vector3(2.3 * side, 0.4, 1.6), box.rover.rotation.y)
	c.snap(box.rover.rotation.y + 0.9 * side)
	await secs(0.8)
	box.interact()
	await secs(5.0)
	await hold(["forward"], 1.5)
	await hold(["jump"], 1.2)
	box.interact()
	await secs(2.8)