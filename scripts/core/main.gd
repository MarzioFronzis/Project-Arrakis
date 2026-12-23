extends Node
## Avvio: menu principale con fondale 3D, caricamento del mondo, modalita' QA da riga di comando.

var world: World
var menu: Menus
var _backdrop: Node3D
var _args := {}


func _ready() -> void:
	get_tree().auto_accept_quit = false
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if _args.has("qa"):
		# Le prove non toccano mai salvataggi e impostazioni del giocatore.
		Settings.persist = false
		Settings.data = Settings.DEFAULTS.duplicate()
		Settings.binds.clear()
		Settings._build_input()
		Save.path = "user://qa_%s.json" % _args.get("tag", "main")
		Settings.data["lang"] = _args.get("lang", "it")
		Settings.data["preset"] = _args.get("preset", "low")
		Settings.apply()
		var q: Node = load("res://tests/qa_runner.gd").new()
		q.set("args", _args)
		q.set("main", self)
		add_child(q)
		return
	show_menu()


func show_menu() -> void:
	if world:
		world.queue_free()
		world = null
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Audio.music("menu")
	_make_backdrop()
	menu = Menus.new()
	menu.kind = "main"
	menu.action.connect(_on_menu)
	add_child(menu)


func _on_menu(a: String) -> void:
	match a:
		"new":
			Save.wipe()
			start_game({})
		"continue": start_game(Save.read())
		"exit": leave()


## Uscita ordinata: prima il mondo, poi i flussi audio.
func leave() -> void:
	for c in get_children():
		c.queue_free()
	Audio.shutdown()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit()


func start_game(d: Dictionary) -> void:
	if menu:
		menu.queue_free()
		menu = null
	if _backdrop:
		_backdrop.queue_free()
		_backdrop = null
	var cl := CanvasLayer.new()
	cl.layer = 20
	var r := ColorRect.new()
	r.color = Color("#17110d")
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl.add_child(r)
	var l := Label.new()
	l.text = Loc.t("loading")
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r.add_child(l)
	add_child(cl)
	await get_tree().process_frame
	await get_tree().process_frame
	world = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	world.load_data = d
	world.quit_to_menu.connect(show_menu, CONNECT_DEFERRED)
	add_child(world)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	cl.queue_free()


## Fondale leggero: dune reali viste al tramonto, camera in lenta deriva.
func _make_backdrop() -> void:
	_backdrop = MenuBackdrop.new()
	add_child(_backdrop)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		leave()
	elif what == NOTIFICATION_EXIT_TREE:
		Mats.clear()
		World.clear_static()
