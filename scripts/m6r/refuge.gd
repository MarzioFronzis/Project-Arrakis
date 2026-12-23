class_name Refuge
extends Node3D
## Rifugio: mesh unica per materiale, collisione della sola muratura.

const MATS := {
	"adobe": ["clay_plaster", Color(0.62, 0.47, 0.35), 0.20, 0.45, 1.1, 0.75, 0.55, 0.0],
	"cloth": ["hessian_380", Color(0.66, 0.57, 0.44), 0.30, 1.3, 0.7, 0.5, 0.25, 0.25],
	"cloth2": ["hessian_380", Color(0.50, 0.23, 0.14), 0.30, 1.3, 0.7, 0.5, 0.3, 0.2],
	"wood": ["brown_leather", Color(0.33, 0.25, 0.19), 0.06, 0.9, 0.6, 0.4, 0.3, 0.0],
}


func setup(sector: Sector) -> void:
	# Interno non accessibile in questa prova: la tenda della porta fa da limite.
	var door := StaticBody3D.new()
	door.collision_layer = 1
	var box := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.8, 2.6, 0.3)
	box.shape = bs
	box.position = Vector3(0.35, 1.2, 3.62)
	door.add_child(box)
	add_child(door)
	var s: Node3D = (load("res://assets/m6r/refuge/refuge.glb") as PackedScene).instantiate()
	add_child(s)
	for m: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		var k := String(m.name)
		if MATS.has(k):
			var d: Array = MATS[k]
			var q := ShaderMaterial.new()
			q.shader = load("res://assets/m6r/shaders/adobe.gdshader")
			q.set_shader_parameter("diff", load("res://assets/m6r/mat/%s_diff.jpg" % d[0]))
			q.set_shader_parameter("nor", load("res://assets/m6r/mat/%s_nor.jpg" % d[0]))
			q.set_shader_parameter("tint", d[1])
			q.set_shader_parameter("avg", d[2])
			q.set_shader_parameter("scale", d[3])
			q.set_shader_parameter("depth", d[4])
			q.set_shader_parameter("tex_k", d[5])
			q.set_shader_parameter("sand_k", d[6])
			q.set_shader_parameter("backlight", d[7])
			q.set_shader_parameter("base_dust", 0.75 if k == "adobe" else 0.3)
			m.material_override = q
			sector.mats.append(q)
		else:
			var q := StandardMaterial3D.new()
			q.albedo_texture = load("res://assets/m6r/refuge/%s_diff.jpg" % k)
			q.albedo_color = Color(0.62, 0.40, 0.28) if k == "jars" else Color(0.62, 0.66, 0.55)
			q.normal_enabled = true
			q.normal_texture = load("res://assets/m6r/refuge/%s_nor_gl.jpg" % k)
			q.roughness = 0.85
			m.material_override = q
		if k == "adobe" or k == "jars":
			var b := StaticBody3D.new()
			b.collision_layer = 1
			b.collision_mask = 0
			var c := CollisionShape3D.new()
			c.shape = m.mesh.create_trimesh_shape()
			b.add_child(c)
			add_child(b)