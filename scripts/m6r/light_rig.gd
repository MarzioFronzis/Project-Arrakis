class_name LightRig
extends Node3D
## Tre condizioni di luce coerenti: sole, cielo HDR, foschia, esposizione e ombre precalcolate.

const SETS := {
	"day": {"sun": Color(1.0, 0.90, 0.76), "e": 3.1, "sky_e": 1.25, "sat": 0.66, "tint": Color(1, 0.98, 0.95), "haze": Color(0.86, 0.80, 0.72), "haze_e": 1.05, "haze_h": 0.16,
		"fog": Color(0.80, 0.74, 0.67), "fog_d": 0.00042, "aer": 0.35, "amb": 2.4, "exp": 0.95, "white": 6.0, "sc": 0.12, "blur": 0.6, "full": 0.0, "pick": Vector3(1, 0, 0)},
	"sunset": {"sun": Color(1.0, 0.62, 0.36), "e": 3.0, "sky_e": 0.8, "sat": 0.9, "tint": Color(1, 0.94, 0.92), "haze": Color(0.93, 0.62, 0.42), "haze_e": 0.75, "haze_h": 0.07,
		"fog": Color(0.74, 0.52, 0.42), "fog_d": 0.0006, "aer": 0.5, "amb": 1.1, "exp": 1.12, "white": 6.0, "sc": 0.25, "blur": 1.0, "full": 0.0, "pick": Vector3(0, 1, 0)},
	"storm": {"sun": Color(1.0, 0.86, 0.70), "e": 0.9, "sky_e": 0.6, "sat": 0.15, "tint": Color(0.86, 0.74, 0.62), "haze": Color(0.62, 0.52, 0.41), "haze_e": 0.70, "haze_h": 0.42,
		"fog": Color(0.58, 0.485, 0.38), "fog_d": 0.0120, "aer": 0.0, "amb": 1.15, "exp": 1.05, "white": 6.0, "sc": 0.1, "blur": 2.5, "full": 0.35, "pick": Vector3(0, 0, 1)},
}
var kind := "day"
var sun: DirectionalLight3D
var env: Environment
var sector: Sector
var to_sun := Vector3.UP
var _sky: ShaderMaterial
var _meta := {}


func _ready() -> void:
	_meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/m6r/sector/sector.json"))["lights"]
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 170.0
	sun.directional_shadow_split_1 = 0.055
	sun.directional_shadow_split_2 = 0.17
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	_sky = ShaderMaterial.new()
	_sky.shader = load("res://assets/m6r/shaders/sky.gdshader")
	var s := Sky.new()
	s.sky_material = _sky
	s.radiance_size = Sky.RADIANCE_SIZE_128
	s.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = s
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.fog_enabled = true
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.3
	env.adjustment_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func apply(k: String) -> void:
	kind = k
	var d: Dictionary = SETS[k]
	var m: Dictionary = _meta[k]
	to_sun = Vector3(m.to_sun[0], m.to_sun[1], m.to_sun[2]).normalized()
	sun.basis = Basis.looking_at(-to_sun, Vector3.UP)
	sun.light_color = d.sun
	sun.light_energy = d.e
	sun.shadow_blur = d.blur
	_sky.set_shader_parameter("pano", load("res://assets/m6r/sky/%s.hdr" % k))
	_sky.set_shader_parameter("sky_u", m.sky_u)
	_sky.set_shader_parameter("sun_az", atan2(to_sun.z, to_sun.x))
	_sky.set_shader_parameter("energy", d.sky_e)
	_sky.set_shader_parameter("saturation", d.sat)
	_sky.set_shader_parameter("tint", d.tint)
	_sky.set_shader_parameter("haze", d.haze)
	_sky.set_shader_parameter("haze_energy", d.haze_e)
	_sky.set_shader_parameter("haze_h", d.haze_h)
	_sky.set_shader_parameter("haze_full", d.full)
	env.ambient_light_energy = d.amb
	env.fog_light_color = d.fog
	env.fog_light_energy = 1.0
	env.fog_density = d.fog_d
	env.fog_aerial_perspective = d.aer
	env.fog_sun_scatter = d.sc
	env.fog_sky_affect = 0.0
	env.tonemap_exposure = d.exp
	env.tonemap_white = d.white
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 0.72 if k == "storm" else (0.94 if k == "sunset" else 1.0)
	if sector:
		sector.set_param("sun_pick", d.pick)