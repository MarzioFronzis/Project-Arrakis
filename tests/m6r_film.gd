extends Node
## Regia del video M6R-A: input simulati sui controlli di gioco reali, camera di gioco. --film=1 con --write-movie.

var box: Sandbox


func _ready() -> void:
	_run.call_deferred()


func secs(s: float) -> void:
	for i in int(s * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func pan(yaw: float, pitch: float, s: float) -> void:
	create_tween().tween_property(box.cam, "yaw", yaw, s).set_trans(Tween.TRANS_SINE)
	create_tween().tween_property(box.cam, "pitch", pitch, s).set_trans(Tween.TRANS_SINE)


func _run() -> void:
	box._hint.visible = false
	box.worm.wait = 1e9
	var c := box.cam
	c.yaw = deg_to_rad(205)
	c.pitch = -0.05
	pan(deg_to_rad(330), -0.10, 5.0)
	await secs(4.0)
	# Cammino, poi corsa, attorno al rifugio.
	box.player.teleport(box.sector.at(-50, -37, 0.05), deg_to_rad(-75))
	c.snap(deg_to_rad(-60))
	Input.action_press("forward")
	await secs(4.0)
	Input.action_press("sprint")
	pan(deg_to_rad(-125), -0.12, 3.0)
	await secs(4.0)
	Input.action_release("sprint")
	box.player.sneak = true
	pan(deg_to_rad(-170), -0.08, 3.0)
	await secs(5.0)
	box.player.sneak = false
	Input.action_release("forward")
	# Guida.
	box.rover.place(box.sector.at(-6, -14, 0.3), deg_to_rad(-100))
	box.player.teleport(box.sector.at(-8.4, -14, 0.2), 0.0)
	await secs(0.3)
	box.interact()
	c._idle = 5.0
	await secs(4.5)
	Input.action_press("forward")
	await secs(4.0)
	Input.action_press("left")
	await secs(0.7)
	Input.action_release("left")
	Input.action_press("right")
	await secs(1.7)
	Input.action_release("right")
	await secs(2.0)
	Input.action_release("forward")
	Input.action_press("jump")
	await secs(1.6)
	Input.action_release("jump")
	box.interact()
	# Verme al tramonto.
	box.set_light("sunset")
	box.player.teleport(box.sector.at(-2, 36, 0.05), PI)
	c.snap(deg_to_rad(200))
	c.pitch = 0.02
	box.worm._dir = 1
	box.worm._route()
	box.worm.active = true
	box.worm.visible = true
	box.worm.head = 205.0
	pan(deg_to_rad(165), 0.03, 11.0)
	await secs(12.0)
	box.worm.active = false
	box.worm.visible = false
	for m in box.sector.sand:
		m.set_shader_parameter("trail_n", 0)
	for d in box.worm._dust:
		d.emitting = false
	# Tempesta.
	box.set_light("storm")
	box.player.teleport(box.sector.at(2, 0, 0.05), 0.0)
	c.snap(deg_to_rad(15))
	Input.action_press("forward")
	await secs(7.0)
	Input.action_release("forward")
	get_tree().quit()