class_name Sandbox
extends Node3D
## Prova artistica M6R-A: un settore, tre luci, Narem, mezzo e verme. Nessuna missione.

var sector: Sector
var light: LightRig
var args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	sector = Sector.new()
	add_child(sector)
	light = LightRig.new()
	light.sector = sector
	add_child(light)
	light.apply(args.get("light", "day"))
	if args.has("shots"):
		var s: Node = load("res://tests/m6r_shots.gd").new()
		s.set("box", self)
		add_child(s)