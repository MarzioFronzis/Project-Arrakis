extends "res://tests/m6r_b2.gd"
## Provini del capitolo. --film=b2 --part=open|ship|talk|hud|map --chapter=1


func _run() -> void:
	ch = box.chapter
	box.god = true
	await phys(5)
	await call("_g_" + String(box.args.get("part", "open")))
	get_tree().quit()


func _g_open() -> void:
	await ch.begin()
	await phys(120)


func _g_ship() -> void:
	ch.begin("c5_threshold", true)
	box.player.teleport(box.sector.at(163, 110, 0.1), 0.0)
	await wait(func() -> bool: return ch.step.id == "free", 60.0)
	await phys(420)


func _g_talk() -> void:
	ch.begin("", true)
	box.player.teleport(box.sector.at(-40, -38, 0.1), 0.0)
	box.cam.snap(0.0)
	await talk_to("tessa")
	await phys(480)
	ch.begin("c4_iram", true)
	box.player.teleport(box.sector.at(76, 44, 0.1), -0.6)
	box.cam.snap(-0.6)
	await talk_to("iram")
	await phys(420)
	box.player.sneak = true
	ch.hud.toggle_map()
	await phys(90)
	ch.hud.toggle_map()
	await go([ch.FLAG], false, 3.0, 8.0)