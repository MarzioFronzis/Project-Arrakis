class_name Menus
extends Control
## Menu principale, pausa, conclusione e impostazioni. Navigabile da tastiera, mouse e controller.

signal closed
signal action(a: String)

var kind := "main"
var _box: VBoxContainer
var _page := "root"
var _capture := ""
var _capture_pad := false
var _tab := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = make_theme()
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.05, 0.04, 0.0 if kind == "main" else 0.62)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	show_page("root")


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 19
	var mk := func(c: Color, border: Color) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = c
		s.border_color = border
		s.border_width_left = 3
		s.set_content_margin_all(8)
		s.content_margin_left = 18
		s.content_margin_right = 18
		return s
	for k: String in ["Button", "OptionButton", "CheckButton"]:
		t.set_stylebox("normal", k, mk.call(Color(0.10, 0.08, 0.065, 0.78), Color(0.55, 0.40, 0.26, 0.5)))
		t.set_stylebox("hover", k, mk.call(Color(0.24, 0.16, 0.11, 0.90), Color("#e1a35c")))
		t.set_stylebox("pressed", k, mk.call(Color(0.30, 0.19, 0.12, 0.95), Color("#e1a35c")))
		t.set_stylebox("hover_pressed", k, mk.call(Color(0.30, 0.19, 0.12, 0.95), Color("#e1a35c")))
		t.set_stylebox("disabled", k, mk.call(Color(0.10, 0.08, 0.065, 0.4), Color(0.3, 0.25, 0.2, 0.3)))
		t.set_stylebox("focus", k, mk.call(Color(0.55, 0.36, 0.20, 0.35), Color("#ffcf8a")))
		t.set_color("font_color", k, Color("#efe2cb"))
		t.set_color("font_hover_color", k, Color("#ffe9c4"))
		t.set_color("font_focus_color", k, Color("#ffe9c4"))
		t.set_color("font_disabled_color", k, Color(0.75, 0.68, 0.58, 0.4))
	t.set_color("font_color", "Label", Color("#efe2cb"))
	return t


func _clear(width: float) -> void:
	if _box:
		_box.get_parent().queue_free()
	var panel := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.08, 0.06, 0.05, 0.0 if _page == "root" and kind == "main" else 0.80)
	s.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel", s)
	if kind == "main" and _page == "root":
		panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
		panel.offset_left = 70
		panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	else:
		panel.set_anchors_preset(Control.PRESET_CENTER)
		panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	_box = VBoxContainer.new()
	_box.custom_minimum_size.x = width
	_box.add_theme_constant_override("separation", 7)
	panel.add_child(_box)


func _heading(t: String, size := 34) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(l)


func _button(key: String, cb: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.text = Loc.t(key)
	b.name = key
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE if disabled else Control.FOCUS_ALL
	b.pressed.connect(func() -> void:
		Audio.play("ui", -10.0)
		cb.call())
	_box.add_child(b)
	return b


func _focus_first() -> void:
	for c in _box.find_children("*", "Button", true, false):
		if (c as Button).focus_mode != Control.FOCUS_NONE:
			(c as Button).grab_focus.call_deferred()
			return


func show_page(p: String) -> void:
	_page = p
	match p:
		"root": _root_page()
		"settings": _settings_page()
		"credits": _text_page("credits_title", "credits")
		"controls_help": _text_page("howto_title", "howto")
		"confirm_new":
			_clear(520)
			_heading(Loc.t("confirm_new"), 22)
			_button("yes", func() -> void: action.emit("new"))
			_button("back", show_page.bind("root"))
	_focus_first()


func _root_page() -> void:
	_clear(330 if kind == "main" else 420)
	match kind:
		"main":
			_heading("PROJECT ARRAKIS", 42)
			_heading("Before the Empire", 22)
			_heading(Loc.t("disclaimer"), 13)
			var has := Save.exists()
			_button("continue", func() -> void: action.emit("continue"), not has)
			_button("new_game", func() -> void:
				if has:
					show_page("confirm_new")
				else:
					action.emit("new"))
			_button("settings", show_page.bind("settings"))
			_button("howto_title", show_page.bind("controls_help"))
			_button("credits_title", show_page.bind("credits"))
			_button("exit", func() -> void: action.emit("exit"))
		"pause":
			_heading(Loc.t("pause"))
			_button("resume", func() -> void: action.emit("resume"))
			_button("checkpoint", func() -> void: action.emit("checkpoint"))
			_button("settings", show_page.bind("settings"))
			_button("howto_title", show_page.bind("controls_help"))
			_button("to_menu", func() -> void: action.emit("quit"))
		"end":
			_heading(Loc.t("end_title"))
			_heading(Loc.t("end_text"), 18)
			_button("free_roam", func() -> void: action.emit("resume"))
			_button("to_menu", func() -> void: action.emit("quit"))


func _text_page(title: String, body: String) -> void:
	_clear(720)
	_heading(Loc.t(title), 28)
	_heading(Loc.t(body), 16)
	_button("back", show_page.bind("root"))


func _row(key: String, c: Control, parent: Node) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = Loc.t(key)
	l.custom_minimum_size.x = 260
	h.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	parent.add_child(h)


func _slider(key: String, v: String, a: float, b: float, step: float, parent: Node) -> void:
	var s := HSlider.new()
	s.min_value = a
	s.max_value = b
	s.step = step
	s.value = float(Settings.get_v(v))
	s.custom_minimum_size.y = 28
	s.value_changed.connect(func(x: float) -> void: Settings.set_v(v, x))
	_row(key, s, parent)


func _check(key: String, v: String, parent: Node) -> void:
	var c := CheckButton.new()
	c.button_pressed = bool(Settings.get_v(v))
	c.toggled.connect(func(x: bool) -> void: Settings.set_v(v, x))
	_row(key, c, parent)


func _option(key: String, v: String, vals: Array, names: Array, parent: Node) -> void:
	var o := OptionButton.new()
	for i in vals.size():
		o.add_item(names[i])
		if str(Settings.get_v(v)) == str(vals[i]):
			o.select(i)
	o.item_selected.connect(func(i: int) -> void:
		Settings.set_v(v, vals[i])
		if v == "lang":
			show_page("settings"))
	_row(key, o, parent)


func _settings_page() -> void:
	_clear(700)
	var tabs := HBoxContainer.new()
	_box.add_child(tabs)
	var names := ["tab_game", "tab_video", "tab_audio", "tab_keys"]
	for i in 4:
		var b := Button.new()
		b.text = Loc.t(names[i])
		b.toggle_mode = true
		b.button_pressed = i == _tab
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			_tab = i
			show_page("settings"))
		tabs.add_child(b)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size.y = 400
	sc.follow_focus = true
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	sc.add_child(v)
	match _tab:
		0:
			_option("lang", "lang", ["it", "en"], ["Italiano", "English"], v)
			_check("subtitles", "subtitles", v)
			_slider("sub_size", "sub_size", 0.8, 1.6, 0.1, v)
			_slider("sens", "sens", 0.2, 3.0, 0.05, v)
			_check("invert_y", "invert_y", v)
			_slider("shake", "shake", 0.0, 1.0, 0.1, v)
			_slider("fov", "fov", 55.0, 90.0, 1.0, v)
		1:
			_option("preset", "preset", ["low", "medium", "high"], [Loc.t("low"), Loc.t("medium"), Loc.t("high")], v)
			_slider("render_scale", "render_scale", 0.5, 1.0, 0.05, v)
			_option("fps_cap", "fps_cap", [30, 60, 120, 0], ["30", "60", "120", "∞"], v)
			_check("vsync", "vsync", v)
			_check("fullscreen", "fullscreen", v)
		2:
			for k: String in ["vol_master", "vol_music", "vol_sfx", "vol_voice"]:
				_slider(k, k, 0.0, 1.0, 0.05, v)
		3:
			for a: String in Settings.ACTIONS:
				var h := HBoxContainer.new()
				for pad: bool in [false, true]:
					var b := Button.new()
					b.custom_minimum_size.x = 170
					b.text = "…" if _capture == a and _capture_pad == pad else Settings.key_name(a, pad)
					b.disabled = pad and Settings.ACTIONS[a][1] < 0
					b.name = "bind_%s_%s" % [a, "pad" if pad else "key"]
					b.pressed.connect(func() -> void:
						_capture_pad = pad
						b.text = "…"
						set_deferred("_capture", a))
					h.add_child(b)
				_row("act_" + a, h, v)
			var r := Button.new()
			r.text = Loc.t("reset_keys")
			r.pressed.connect(func() -> void:
				Settings.reset_binds()
				show_page("settings"))
			v.add_child(r)
	_button("back", show_page.bind("root"))


func _input(e: InputEvent) -> void:
	if _capture != "":
		var done := false
		if e is InputEventKey and e.pressed and not e.echo:
			if e.physical_keycode != KEY_ESCAPE and not _capture_pad:
				Settings.rebind(_capture, e.physical_keycode)
			done = true
		elif e is InputEventJoypadButton and e.pressed and _capture_pad:
			Settings.rebind(_capture, e.button_index, true)
			done = true
		if done:
			_capture = ""
			get_viewport().set_input_as_handled()
			show_page("settings")
		return
	if e.is_action_pressed("pause") or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_B):
		if _page != "root":
			show_page("root")
			get_viewport().set_input_as_handled()
		elif kind == "pause":
			get_viewport().set_input_as_handled()
			closed.emit()
