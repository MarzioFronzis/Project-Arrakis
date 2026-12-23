extends Node
## Screenshot in-engine M6R. --shots=nome,nome (oppure 1 = consegna, all = tutte) --tag=prefisso

var box: Sandbox
var cam: Camera3D
# nome: [luce, camera xz + altezza sul terreno, bersaglio xz + altezza, fov, preparazione]
const DELIVERY := ["1_panorama", "2_rifugio", "3_narem", "4_mezzo", "5_verme", "6_tempesta"]
const VIEWS := {
	"1_panorama": ["sunset", [112, 8, 128], [-40, 10, -60], 50, ""],
	"2_rifugio": ["day", [-49.5, 1.8, -38.5], [-41, 2.6, -53], 62, "refuge"],
	"3_narem": ["day", [-36.0, 1.35, -29.4], [-38.1, 0.98, -31], 48, "hero"],
	"4_mezzo": ["day", [-19.6, 1.5, -25.4], [-24, 0.9, -30], 48, "rover"],
	"5_verme": ["sunset", [-9, 1.8, 27], [9, 4.2, 62], 64, "worm"],
	"6_tempesta": ["storm", [6, 1.9, 8], [2, 1.5, 0], 58, "storm"],
	"pano_day": ["day", [118, 9, 132], [-40, 10, -60], 52, ""],
	"canyon": ["day", [6, 1.8, -118], [24, 9, -190], 65, ""],
	"mouth": ["day", [0, 2.2, -28], [10, 10, -100], 60, ""],
	"dunes": ["sunset", [60, 5, 150], [90, 4, 40], 50, ""],
	"back": ["day", [-39.0, 1.6, -33.3], [-38, 1.05, -31], 42, "hero"],
	"side": ["sunset", [-34.6, 1.3, -31.6], [-38, 0.95, -31], 42, "walk"],
	"run": ["day", [-34.6, 1.3, -31.6], [-38, 0.95, -31], 42, "run"],
	"sneak": ["day", [-34.6, 1.3, -31.6], [-38, 0.95, -31], 42, "sneak"],
	"drive": ["day", [17.5, 1.7, 5], [12, 1.0, 0], 50, "drive"],
	"rocks1": ["day", [-98, 3, 32], [-118, 2, 12], 55, ""],
	"rocks2": ["day", [98, 3, 40], [78, 3, 22], 55, ""],
	"rocks3": ["sunset", [128, 3, 140], [150, 3, 118], 55, ""],
	"foot": ["day", [60, 2, -40], [110, 6, -75], 60, ""],
	"foot2": ["day", [-120, 2, -40], [-160, 6, -70], 60, ""],
	"dust": ["day", [2, 1.8, -13], [9, 1.0, -3], 60, "drive"],
	"slope1": ["day", [36, 2.0, -2], [42, 0.9, -7], 50, "slope1"],
	"slope2": ["day", [47, 2.0, -1], [42, 0.9, -7], 50, "slope2"],
	"step": ["day", [18, 1.2, 4], [15, 0, -3], 50, "drive"],
	"tracks": ["day", [3, 5, -4], [6, 0, -4.5], 60, "drive"],
	"rover_back": ["sunset", [-28.5, 1.9, -34.5], [-24, 0.9, -30], 48, "rover"],
	"worm_head": ["day", [22, 3.0, 40], [30, 5, 70], 55, "worm2"],
	"worm_far": ["day", [-60, 5, 5], [30, 4, 62], 45, "worm"],
	"refuge_sunset": ["sunset", [-33, 1.8, -36], [-43, 1.8, -54], 60, "refuge"],
}


func _ready() -> void:
	cam = Camera3D.new()
	cam.far = 9000.0
	cam.near = 0.08
	add_child(cam)
	_run.call_deferred()


func _run() -> void:
	var want: String = box.args.get("shots", "1")
	var tag: String = box.args.get("tag", "w")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://test-results/m6r"))
	box._hud.visible = false
	box.worm.enabled = false
	cam.current = true
	if box.args.has("lod"):
		get_viewport().mesh_lod_threshold = float(box.args["lod"])
	for k: String in VIEWS:
		if (want == "1" and not k in DELIVERY) or (want != "1" and want != "all" and not k in want.split(",")):
			continue
		var v: Array = VIEWS[k]
		box.set_light(v[0])
		await _prepare(v[4])
		cam.fov = v[3]
		cam.global_position = box.sector.at(v[1][0], v[1][2], v[1][1])
		cam.look_at(box.sector.at(v[2][0], v[2][2], v[2][1]))
		for i in (90 if v[4].begins_with("worm") or v[4] == "storm" else 24):
			if v[4].begins_with("worm"):
				pass
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://test-results/m6r/%s_%s.png" % [tag, k])
		print("SHOT ", k, " tri ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " draw ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		_reset()
	get_tree().quit()


func _reset() -> void:
	if box.player.driving:
		box.rover.speed = 0.0
		box.player.teleport(box.rover.global_transform * Vector3(-2.4, 0.4, 0))
	if box.worm.enabled:
		box.worm.unstage()
	box.worm.enabled = false
	box.worm.visible = false
	for m in box.sector.sand:
		m.set_shader_parameter("trail_n", 0)
	for d in box.worm._dust:
		d.emitting = false
	Input.action_release("forward")
	Input.action_release("sprint")
	box.player.sneak = false


func _prepare(p: String) -> void:
	var pl := box.player
	pl.teleport(box.sector.at(-38, -31, 0.05), deg_to_rad(205))
	box.rover.place(box.sector.at(-24, -30, 0.2), deg_to_rad(-150))
	match p:
		"refuge":
			pl.teleport(box.sector.at(-44.6, -43.0, 0.05), deg_to_rad(-15))
		"walk", "run", "sneak":
			pl.sneak = p == "sneak"
			pl.rotation.y = PI
			box.cam.yaw = PI
			pl.teleport(box.sector.at(-38, -31 - {"walk": 3.3, "run": 7.3, "sneak": 2.2}[p], 0.05), PI)
			if p == "run":
				Input.action_press("sprint")
			Input.action_press("forward")
			for i in {"walk": 118, "run": 92, "sneak": 135}[p]:
				await get_tree().physics_frame
			Engine.time_scale = 0.0001
			await get_tree().process_frame
			Engine.time_scale = 1.0
		"slope1", "slope2":
			box.rover.place(box.sector.at(42, -7, 0.3), deg_to_rad(-100 if p == "slope1" else 170))
			pl.put_in(box.rover)
		"drive":
			box.rover.place(box.sector.at(-6, -14, 0.3), deg_to_rad(-128))
			pl.put_in(box.rover)
			Input.action_press("forward")
			for i in 125:
				await get_tree().physics_frame
		"worm":
			box.worm.stage(Vector3(-20, 0, 62), -PI / 2, 1.0, 1.0)
			pl.teleport(box.sector.at(-4, 35, 0.05), PI)
		"worm2":
			box.worm.stage(Vector3(10, 0, 62), -PI / 2, 2.0, 1.0)
			pl.teleport(box.sector.at(24, 46, 0.05), PI)
		"storm":
			pl.teleport(box.sector.at(2, 0, 0.05), deg_to_rad(120))
	for i in 20:
		await get_tree().physics_frame