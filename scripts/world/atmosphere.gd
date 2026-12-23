class_name Atmosphere
extends Node3D
## Luce, cielo, foschia e tempesta. I "mood" sono palette interpolate nel tempo.

const MOODS := {
	"dawn": {"top": Color("#6d7f8c"), "hor": Color("#d9b79a"), "sun": Color("#ffd2a8"), "amb": Color("#8f93a0"), "se": 0.90, "ae": 0.62, "fog": 0.0016, "el": 13.0, "az": 62.0, "storm": 0.0},
	"day": {"top": Color("#6e93a8"), "hor": Color("#e9d2a9"), "sun": Color("#ffecd4"), "amb": Color("#a9acb0"), "se": 0.66, "ae": 0.44, "fog": 0.0013, "el": 52.0, "az": 25.0, "storm": 0.0},
	"front": {"top": Color("#7c7a70"), "hor": Color("#c79a68"), "sun": Color("#ffd9a0"), "amb": Color("#a08c74"), "se": 0.72, "ae": 0.50, "fog": 0.0045, "el": 40.0, "az": 5.0, "storm": 0.45},
	"storm": {"top": Color("#8a6646"), "hor": Color("#ad7f54"), "sun": Color("#e8b078"), "amb": Color("#a5805c"), "se": 0.30, "ae": 0.62, "fog": 0.0175, "el": 38.0, "az": 0.0, "storm": 1.0},
	"amber": {"top": Color("#6b7488"), "hor": Color("#e6ae78"), "sun": Color("#ffc896"), "amb": Color("#948c98"), "se": 1.0, "ae": 0.62, "fog": 0.0014, "el": 15.0, "az": -62.0, "storm": 0.0},
	"night": {"top": Color("#18222c"), "hor": Color("#465763"), "sun": Color("#a9c0d0"), "amb": Color("#5a6c7a"), "se": 0.42, "ae": 0.62, "fog": 0.0020, "el": 38.0, "az": 140.0, "storm": 0.0},
}

var world: World
var mood := "dawn"
var storm := 0.0
var cur := {}
var _from := {}
var _to := {}
var _k := 1.0
var _dur := 1.0
var _env: Environment
var _sun: DirectionalLight3D
var _dome: MeshInstance3D
var _sky: ShaderMaterial
var _sand: CPUParticles3D
var _t := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_white = 2.6
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.2
	_sun.shadow_bias = 0.06
	_sun.shadow_normal_bias = 1.6
	add_child(_sun)
	var sm := SphereMesh.new()
	sm.radius = 2800.0
	sm.height = 5600.0
	sm.radial_segments = 32
	sm.rings = 20
	_sky = ShaderMaterial.new()
	_sky.shader = load("res://assets/shaders/sky.gdshader")
	_sky.set_shader_parameter("ripple", load("res://assets/textures/sand.png"))
	_sky.render_priority = -100
	_dome = MeshInstance3D.new()
	_dome.mesh = sm
	_dome.material_override = _sky
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dome.extra_cull_margin = 4000.0
	add_child(_dome)
	_sand = CPUParticles3D.new()
	_sand.amount = 90
	_sand.lifetime = 1.6
	_sand.local_coords = false
	_sand.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_sand.emission_box_extents = Vector3(26, 7, 26)
	_sand.direction = Vector3(1, 0.05, 0.35)
	_sand.spread = 8.0
	_sand.initial_velocity_min = 16.0
	_sand.initial_velocity_max = 26.0
	_sand.gravity = Vector3.ZERO
	_sand.scale_amount_min = 3.0
	_sand.scale_amount_max = 8.0
	_sand.mesh = World.puff_mesh()
	_sand.color_ramp = World.puff_ramp(0.16)
	_sand.emitting = false
	add_child(_sand)
	Settings.changed.connect(_preset)
	_preset()
	cur = MOODS["dawn"].duplicate()
	_apply()


func _preset() -> void:
	var p := Settings.preset()
	_sun.directional_shadow_max_distance = p["shadow"]
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if p["fx"] < 0.5 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var n := int(130 * float(p["fx"]))
	if _sand.amount != n:
		_sand.amount = n


func set_mood(m: String, time := 0.0) -> void:
	mood = m
	_from = cur.duplicate()
	_to = MOODS[m]
	_dur = maxf(time, 0.001)
	_k = 0.0
	if time <= 0.0:
		_k = 1.0
		cur = _to.duplicate()
	_apply()


func _process(dt: float) -> void:
	_t += dt
	if _k < 1.0:
		_k = minf(1.0, _k + dt / _dur)
		var e := smoothstep(0.0, 1.0, _k)
		for k: String in _to:
			cur[k] = lerp(_from[k], _to[k], e)
		_apply()
	var c := world.camera.cam.global_position
	_dome.global_position = c
	_sand.global_position = c + Vector3(-12, 1, -4)
	_sand.emitting = storm > 0.15
	Audio.loop("wind_loop", 0.22 + storm * 0.55 + 0.05 * sin(_t * 0.31), 0.95 + storm * 0.2)


func _apply() -> void:
	storm = cur["storm"]
	_env.background_color = cur["hor"]
	_env.ambient_light_color = cur["amb"]
	_env.ambient_light_energy = cur["ae"]
	_env.fog_light_color = cur["hor"]
	_env.fog_density = cur["fog"]
	_env.fog_sun_scatter = 0.12
	_sun.light_color = cur["sun"]
	_sun.light_energy = cur["se"]
	_sun.rotation = Vector3(-deg_to_rad(cur["el"]), deg_to_rad(cur["az"]), 0)
	_sky.set_shader_parameter("top_col", cur["top"])
	_sky.set_shader_parameter("hor_col", cur["hor"])
	_sky.set_shader_parameter("sun_col", cur["sun"])
	_sky.set_shader_parameter("sun_dir", _sun.basis.z)
	_sky.set_shader_parameter("haze", storm)
