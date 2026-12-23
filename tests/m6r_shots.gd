extends Node
## Screenshot in-engine M6R. --shots=nome,nome (oppure 1 = tutti) --light=day --tag=prefisso

var box: Sandbox
var cam: Camera3D
# nome: [luce, x, altezza sul terreno, z, bersaglio x, altezza, z, fov]
const VIEWS := {
	"pano": ["day", 118, 9, 132, -40, 10, -60, 52],
	"dunes": ["day", 60, 3, 150, -120, 3, 170, 50],
	"mouth": ["day", 0, 2.2, -28, 10, 10, -100, 60],
	"canyon": ["day", 6, 1.8, -118, 24, 9, -190, 65],
	"wall": ["day", 95, 2.0, -40, 60, 9, -72, 60],
	"sunset": ["sunset", 118, 9, 132, -40, 10, -60, 52],
	"sunset2": ["sunset", 60, 3, 150, -120, 3, 170, 50],
	"storm": ["storm", 40, 3, 60, -20, 5, -60, 55],
}


func _ready() -> void:
	cam = Camera3D.new()
	cam.far = 9000.0
	cam.near = 0.1
	add_child(cam)
	cam.current = true
	_run.call_deferred()


func _run() -> void:
	var want: String = box.args.get("shots", "1")
	var tag: String = box.args.get("tag", "w")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://test-results/m6r"))
	for k: String in VIEWS:
		if want != "1" and not k in want.split(","):
			continue
		var v: Array = VIEWS[k]
		box.light.apply(v[0])
		cam.fov = v[7]
		cam.global_position = box.sector.at(v[1], v[3], v[2])
		cam.look_at(box.sector.at(v[4], v[6], v[5]))
		for i in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		im.save_png("res://test-results/m6r/%s_%s.png" % [tag, k])
		print("SHOT ", k, " ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()