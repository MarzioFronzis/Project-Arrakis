class_name Mats
extends RefCounted
## Libreria di pochi materiali condivisi (colore dai vertici + dettaglio triplanare).

const SAND := Color("#E1C396")
const SAND_DARK := Color("#BD915D")
const SPICE := Color("#A35B32")
const ROCK := Color("#674333")
const INDUSTRY := Color("#303637")
const ADOBE := Color("#a9835a")

static var _c := {}


static func get_mat(n: String) -> Material:
	if _c.has(n):
		return _c[n]
	var m: Material
	match n:
		"rock": m = _tri("res://assets/textures/rock.png", 0.13, 0.95, true)
		"adobe": m = _tri("res://assets/textures/plaster.png", 0.25, 0.95, true)
		"cloth": m = _tri("res://assets/textures/cloth.png", 1.6, 0.9, false)
		"metal": m = _tri("res://assets/textures/metal.png", 0.5, 0.55, false, 0.35)
		"skin": m = _plain(0.7)
		"worm": m = _tri("res://assets/textures/worm.png", 0.11, 0.85, false)
		"glass":
			m = _plain(0.15)
		"glow":
			var g := StandardMaterial3D.new()
			g.vertex_color_use_as_albedo = true
			g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m = g
		"far":
			var f := StandardMaterial3D.new()
			f.vertex_color_use_as_albedo = true
			f.disable_fog = true
			f.roughness = 1.0
			m = f
		"far_glow":
			var fg := StandardMaterial3D.new()
			fg.vertex_color_use_as_albedo = true
			fg.disable_fog = true
			fg.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m = fg
		"terrain":
			var s := ShaderMaterial.new()
			s.shader = load("res://assets/shaders/terrain.gdshader")
			s.set_shader_parameter("ripple", load("res://assets/textures/sand.png"))
			s.set_shader_parameter("rock_tex", load("res://assets/textures/rock.png"))
			m = s
		"mound":
			var t := (get_mat("terrain") as ShaderMaterial).duplicate() as ShaderMaterial
			t.set_shader_parameter("mound", 1.0)
			m = t
		_:
			m = _plain(0.8)
	_c[n] = m
	return m


static func _plain(rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	return m


static func _tri(tex: String, scale: float, rough: float, world: bool, metal := 0.0) -> StandardMaterial3D:
	var m := _plain(rough)
	m.albedo_texture = load(tex)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = world
	m.uv1_scale = Vector3.ONE * scale
	m.metallic = metal
	return m


## Da chiamare alla chiusura: le cache statiche tratterrebbero le risorse.
static func clear() -> void:
	_c.clear()
