extends Node
## Impostazioni persistenti, preset grafici e mappa di input rimappabile.

signal changed

const PATH := "user://settings.cfg"

const PRESETS := {
	"low": {"view": 384.0, "shadow": 45.0, "shadow_size": 1024, "msaa": 0, "fx": 0.4, "scale": 1.0},
	"medium": {"view": 512.0, "shadow": 80.0, "shadow_size": 2048, "msaa": 1, "fx": 0.75, "scale": 1.0},
	"high": {"view": 704.0, "shadow": 130.0, "shadow_size": 4096, "msaa": 2, "fx": 1.0, "scale": 1.0},
}

const DEFAULTS := {
	"lang": "it", "preset": "low", "fullscreen": false, "vsync": true, "fps_cap": 60, "render_scale": 1.0,
	"fov": 68.0, "sens": 1.0, "invert_y": false, "shake": 1.0, "subtitles": true, "sub_size": 1.0,
	"vol_master": 0.9, "vol_music": 0.7, "vol_sfx": 0.9, "vol_voice": 1.0,
}

## azione -> [tasto, pulsante pad, asse pad, segno asse]
const ACTIONS := {
	"forward": [KEY_W, -1, JOY_AXIS_LEFT_Y, -1.0],
	"back": [KEY_S, -1, JOY_AXIS_LEFT_Y, 1.0],
	"left": [KEY_A, -1, JOY_AXIS_LEFT_X, -1.0],
	"right": [KEY_D, -1, JOY_AXIS_LEFT_X, 1.0],
	"sprint": [KEY_SHIFT, JOY_BUTTON_LEFT_STICK, -1, 0.0],
	"jump": [KEY_SPACE, JOY_BUTTON_A, -1, 0.0],
	"interact": [KEY_E, JOY_BUTTON_X, -1, 0.0],
	"reset": [KEY_R, JOY_BUTTON_Y, -1, 0.0],
	"skip": [KEY_ENTER, JOY_BUTTON_B, -1, 0.0],
	"map": [KEY_M, JOY_BUTTON_BACK, -1, 0.0],
	"pause": [KEY_ESCAPE, JOY_BUTTON_START, -1, 0.0],
	"cam_left": [KEY_LEFT, -1, JOY_AXIS_RIGHT_X, -1.0],
	"cam_right": [KEY_RIGHT, -1, JOY_AXIS_RIGHT_X, 1.0],
	"cam_up": [KEY_UP, -1, JOY_AXIS_RIGHT_Y, -1.0],
	"cam_down": [KEY_DOWN, -1, JOY_AXIS_RIGHT_Y, 1.0],
}

var data := DEFAULTS.duplicate()
var binds := {}
var using_pad := false
var persist := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_file()
	_build_input()
	apply()


func get_v(k: String) -> Variant:
	return data.get(k, DEFAULTS.get(k))


func set_v(k: String, v: Variant) -> void:
	data[k] = v
	apply()
	save_file()


func preset() -> Dictionary:
	return PRESETS.get(data["preset"], PRESETS["low"])


func load_file() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	for k: String in DEFAULTS:
		var v: Variant = c.get_value("s", k, DEFAULTS[k])
		if typeof(v) == typeof(DEFAULTS[k]) or (v is float and DEFAULTS[k] is int) or (v is int and DEFAULTS[k] is float):
			data[k] = v
	if not PRESETS.has(data["preset"]):
		data["preset"] = "low"
	for a: String in ACTIONS:
		var b: Variant = c.get_value("keys", a, null)
		if b is int:
			binds[a] = b
		var p: Variant = c.get_value("pad", a, null)
		if p is int:
			binds["pad_" + a] = p


func save_file() -> void:
	if not persist:
		return
	var c := ConfigFile.new()
	for k: String in data:
		c.set_value("s", k, data[k])
	for a: String in binds:
		if a.begins_with("pad_"):
			c.set_value("pad", a.trim_prefix("pad_"), binds[a])
		else:
			c.set_value("keys", a, binds[a])
	c.save(PATH)


func _build_input() -> void:
	for a: String in ACTIONS:
		if InputMap.has_action(a):
			InputMap.action_erase_events(a)
		else:
			InputMap.add_action(a, 0.2)
		var d: Array = ACTIONS[a]
		var k := InputEventKey.new()
		k.physical_keycode = binds.get(a, d[0])
		InputMap.action_add_event(a, k)
		var pad: int = binds.get("pad_" + a, d[1])
		if pad >= 0:
			var j := InputEventJoypadButton.new()
			j.button_index = pad as JoyButton
			j.device = -1
			InputMap.action_add_event(a, j)
		if d[2] >= 0:
			var m := InputEventJoypadMotion.new()
			m.axis = d[2]
			m.axis_value = d[3]
			m.device = -1
			InputMap.action_add_event(a, m)


## Riassegna un'azione; se il tasto e' gia' in uso le due azioni si scambiano il tasto.
func rebind(action: String, key: int, pad := false) -> void:
	var pre := "pad_" if pad else ""
	var idx := 1 if pad else 0
	var old: int = binds.get(pre + action, ACTIONS[action][idx])
	for a: String in ACTIONS:
		if a != action and int(binds.get(pre + a, ACTIONS[a][idx])) == key:
			binds[pre + a] = old
	binds[pre + action] = key
	_build_input()
	save_file()
	changed.emit()


func reset_binds() -> void:
	binds.clear()
	_build_input()
	save_file()
	changed.emit()


func key_name(action: String, pad := false) -> String:
	if pad:
		var b: int = binds.get("pad_" + action, ACTIONS[action][1])
		var names := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "Back",
			JOY_BUTTON_START: "Start", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
			JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB"}
		if b >= 0:
			return names.get(b, "Pad %d" % b)
		return {"forward": "LS ↑", "back": "LS ↓", "left": "LS ←", "right": "LS →"}.get(action, "RS")
	var code: int = binds.get(action, ACTIONS[action][0])
	return OS.get_keycode_string(code)


func hint(action: String) -> String:
	return key_name(action, using_pad)


func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.4):
		using_pad = true
	elif e is InputEventKey or e is InputEventMouseButton:
		using_pad = false


func apply() -> void:
	var headless := DisplayServer.get_name() == "headless"
	if not headless:
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if data["fullscreen"] else DisplayServer.WINDOW_MODE_WINDOWED
		var cur := DisplayServer.window_get_mode()
		if data["fullscreen"] != (cur == DisplayServer.WINDOW_MODE_FULLSCREEN):
			DisplayServer.window_set_mode(want)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if data["vsync"] else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(data["fps_cap"])
	var p := preset()
	var vp := get_viewport()
	if vp:
		vp.scaling_3d_scale = clampf(float(data["render_scale"]) * float(p["scale"]), 0.5, 1.0)
		vp.msaa_3d = p["msaa"] as Viewport.MSAA
	RenderingServer.directional_shadow_atlas_set_size(p["shadow_size"], true)
	changed.emit()
