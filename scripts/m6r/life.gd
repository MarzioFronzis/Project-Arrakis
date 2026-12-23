class_name Life
extends Node
## Abitanti, fauna e oggetti del settore. Quote prese dal terreno; nessuna dipendenza dalla missione.

const RIFUGIO := Vector3(-42, 0, -52)

var box: Node
var people := {}
var bugs: Array[Bug] = []
var props := {}


func prop(id: String, part: String, p: Vector3, yaw: float, solid := true, sink := 0.0) -> Node3D:
	var c := Bug.parts(id)
	var n := MeshInstance3D.new()
	n.mesh = c[0][part]
	n.material_override = c[1]
	add_child(n)
	n.global_transform = Transform3D(Basis(Vector3.UP, yaw), box.sector.at(p.x, p.z, -sink))
	if solid:
		var b := StaticBody3D.new()
		b.collision_layer = 1
		b.collision_mask = 0
		var s := CollisionShape3D.new()
		s.shape = n.mesh.create_trimesh_shape()
		b.add_child(s)
		n.add_child(b)
	return n


func person(id: String, o: Dictionary) -> Person:
	var p := Person.new()
	p.box = box
	p.id = id
	for k: String in o:
		p.set(k, o[k])
	add_child(p)
	people[id] = p
	return p


func _ready() -> void:
	var r := RIFUGIO
	# Tessa: custode dell'acqua, azzurro cenere, senza bisaccia ne' spallaccio.
	person("tessa", {"tint": {1: Color(0.40, 0.46, 0.49), 2: Color(0.36, 0.42, 0.46), 3: Color(0.55, 0.49, 0.41), 4: Color(0.62, 0.57, 0.49), 6: Color(0.66, 0.61, 0.53), 9: Color(0.36, 0.42, 0.46)}, "hide": [8, 10], "tall": 0.965,
		"held": {"L": "canteen"}, "shelter": r + Vector3(-1.0, 0, 5.2),
		"routine": [[r + Vector3(-1.6, 0, 6.6), 200.0, "wait", 16.0, 0.0, 5.0], [r + Vector3(-0.6, 0, 9.6), 120.0, "reach", 12.0], [r + Vector3(1.0, 0, 7.6), 180.0, "look", 10.0, 0.0, 3.0]]})
	# Mirsa: porta l'acqua dalle giare alla tenda.
	person("mirsa", {"tint": {1: Color(0.62, 0.50, 0.33), 2: Color(0.58, 0.46, 0.30), 3: Color(0.44, 0.33, 0.27), 4: Color(0.60, 0.50, 0.42), 9: Color(0.56, 0.44, 0.29)}, "hide": [2, 8], "tall": 0.93,
		"held": {"R": "bucket"}, "shelter": r + Vector3(4.6, 0, 5.4),
		"routine": [[r + Vector3(3.6, 0, 5.8), 0.0, "pickup", 5.0, 1.6, 3.4], [r + Vector3(7.6, 0, 9.5), 150.0, "wait", 9.0, 0.0, 5.0], [r + Vector3(4.4, 0, 11.6), 60.0, "drink", 7.0]]})
	# Dorel: ripara, poi controlla l'orizzonte.
	person("dorel", {"tint": {1: Color(0.42, 0.41, 0.31), 2: Color(0.38, 0.37, 0.28), 3: Color(0.35, 0.31, 0.27), 4: Color(0.52, 0.47, 0.39), 6: Color(0.53, 0.45, 0.36)}, "hide": [8], "tall": 1.02,
		"held": {"R": "wrench"}, "shelter": r + Vector3(-5.6, 0, 6.6),
		"routine": [[r + Vector3(-8.0, 0, 8.4), 40.0, "wrench", 15.0, 1.6, 7.0], [r + Vector3(-5.0, 0, 13.5), 180.0, "look", 9.0, 0.0, 3.0], [r + Vector3(-9.5, 0, 11.5), 120.0, "idle", 8.0]]})
	# Iram: attende alla Roccia del Passo, veste chiara e bastone.
	person("iram", {"tint": {1: Color(0.72, 0.67, 0.58), 2: Color(0.68, 0.63, 0.54), 3: Color(0.58, 0.52, 0.44), 4: Color(0.66, 0.60, 0.52), 5: Color(0.48, 0.42, 0.36), 6: Color(0.55, 0.34, 0.26), 9: Color(0.66, 0.60, 0.52)}, "hide": [8, 10], "tall": 0.985, "stoop": 0.10,
		"held": {"R": "staff"}, "routine": [[Vector3(68.5, 0, 34.0), 200.0, "idle", 1e9, 0.0, 7.0]]})
	for h: Array in [["scarab", Vector3(-118, 0, 27), 7.0, 5], ["scarab", Vector3(80, 0, 40), 7.0, 5], ["scarab", Vector3(-70, 0, 152), 7.0, 5], ["scarab", Vector3(8, 0, -96), 8.0, 5], ["scarab", Vector3(-66, 0, -48), 6.0, 4],
			["sferza", Vector3(30, 0, -165), 11.0, 2], ["sferza", Vector3(150, 0, 96), 9.0, 1], ["sferza", Vector3(-150, 0, -48), 12.0, 1]]:
		for i in int(h[3]):
			var b := Bug.new()
			b.box = box
			b.kind = h[0]
			b.home = h[1] + Vector3(i * 1.7, 0, (i % 2) * 2.3)
			b.range_r = h[2]
			add_child(b)
			bugs.append(b)