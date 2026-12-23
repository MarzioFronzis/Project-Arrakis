class_name MenuBackdrop
extends Node3D
## Scena del menu: rifugio visto dalle dune, all'ambra. Usa lo stesso terreno del gioco.

var _cam: Camera3D
var _t := 0.0
var _streamer: TerrainStreamer
var _field: TerrainField
var _eye := Vector3.ZERO


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_field = TerrainField.new()
	_streamer = TerrainStreamer.new()
	_streamer.view = 384.0
	add_child(_streamer)
	_streamer.setup(_field, Mats.get_mat("terrain"), Props.pebble())
	Props._refuge(self, _field)
	var c: Dictionary = Atmosphere.MOODS["amber"]
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = c["hor"]
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = c["amb"]
	e.ambient_light_energy = c["ae"]
	e.fog_enabled = true
	e.fog_light_color = c["hor"]
	e.fog_density = 0.0022
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_white = 2.6
	var we := WorldEnvironment.new()
	we.environment = e
	add_child(we)
	var s := DirectionalLight3D.new()
	s.light_color = c["sun"]
	s.light_energy = c["se"]
	s.rotation = Vector3(-deg_to_rad(16.0), deg_to_rad(-118.0), 0)
	s.shadow_enabled = true
	s.directional_shadow_max_distance = 160.0
	add_child(s)
	var sm := SphereMesh.new()
	sm.radius = 1800.0
	sm.height = 3600.0
	var sky := ShaderMaterial.new()
	sky.shader = load("res://assets/shaders/sky.gdshader")
	sky.set_shader_parameter("ripple", load("res://assets/textures/sand.png"))
	sky.set_shader_parameter("top_col", c["top"])
	sky.set_shader_parameter("hor_col", c["hor"])
	sky.set_shader_parameter("sun_col", c["sun"])
	sky.set_shader_parameter("sun_dir", s.basis.z)
	var dome := MeshInstance3D.new()
	dome.mesh = sm
	dome.material_override = sky
	add_child(dome)
	_cam = Camera3D.new()
	_cam.far = 2500.0
	_cam.fov = 48.0
	add_child(_cam)
	_eye = _field.at(-505.0, 470.0, 12.0)
	dome.position = _eye
	_streamer.warm(_eye, 210.0)
	_process(0.0)
	_streamer.focus = _cam


func _process(dt: float) -> void:
	_t += dt
	var p := _eye + Vector3(sin(_t * 0.05) * 9.0, sin(_t * 0.08) * 1.2, cos(_t * 0.05) * 5.0)
	p.y = maxf(p.y, _field.height(p.x, p.z) + 2.0)
	var look := _field.place("refuge", 9.0) + Vector3(46, 0, 0)
	_cam.global_transform = Transform3D(Basis.looking_at(look - p), p)
