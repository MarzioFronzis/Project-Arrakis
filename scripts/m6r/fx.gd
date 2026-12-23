class_name Fx
extends RefCounted
## Emettitori di polvere e materiali condivisi. Il colore segue la condizione di luce.

const COLORS := {"day": [Color(0.94, 0.79, 0.59), Color(0.68, 0.53, 0.38)], "sunset": [Color(0.98, 0.74, 0.56), Color(0.56, 0.40, 0.36)], "storm": [Color(0.66, 0.56, 0.44), Color(0.45, 0.37, 0.29)]}
static var mats: Array[ShaderMaterial] = []


static func set_light(k: String) -> void:
	for m in mats:
		m.set_shader_parameter("lit", COLORS[k][0])
		m.set_shader_parameter("shade", COLORS[k][1])


static func dust(amount: int, life: float, size0: float, size1: float, alpha: float, soft := 1.5) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.emitting = false
	p.gravity = Vector3(0, -0.5, 0)
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.damping_min = 0.6
	p.damping_max = 1.4
	p.scale_amount_min = size0
	p.scale_amount_max = size1
	var c := Curve.new()
	c.add_point(Vector2(0, 0.25))
	c.add_point(Vector2(0.35, 0.7))
	c.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = c
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.12, Color(1, 1, 1, alpha))
	g.add_point(0.5, Color(1, 1, 1, alpha * 0.55))
	p.color_ramp = g
	var q := QuadMesh.new()
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/m6r/shaders/puff.gdshader")
	m.set_shader_parameter("tex", load("res://assets/m6r/fx/puff.png"))
	m.set_shader_parameter("soft", soft)
	q.material = m
	mats.append(m)
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.custom_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 60, 120))
	return p


static func baked(dir: String, two_sided := false) -> ORMMaterial3D:
	var m := ORMMaterial3D.new()
	m.albedo_texture = load("res://assets/m6r/%s_alb.jpg" % dir)
	m.orm_texture = load("res://assets/m6r/%s_orm.jpg" % dir)
	m.normal_enabled = true
	m.normal_texture = load("res://assets/m6r/%s_nor.png" % dir)
	m.ao_light_affect = 0.25
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if two_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m