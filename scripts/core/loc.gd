extends Node
## Testi localizzati: interfaccia (strings.json) e dialoghi (dialogue.json).

var strings := {}
var lines := {}
var sequences := {}
var speakers := {}


func _ready() -> void:
	strings = _read("res://data/strings.json")
	var d := _read("res://data/dialogue.json")
	lines = d.get("lines", {})
	sequences = d.get("sequences", {})
	speakers = d.get("speakers", {})
	# Capitolo M6R: stesse chiavi, file separato.
	if FileAccess.file_exists("res://data/m6r.json"):
		var m := _read("res://data/m6r.json")
		strings.merge(m.get("ui", {}))
		lines.merge(m.get("lines", {}))
		speakers.merge(m.get("speakers", {}))


func _read(path: String) -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if v is Dictionary:
		return v
	push_error("Dati non validi: " + path)
	return {}


func lang() -> String:
	return Settings.get_v("lang")


func t(key: String) -> String:
	var e: Dictionary = strings.get(key, {})
	return e.get(lang(), key)


func line(id: String) -> String:
	var e: Dictionary = lines.get(id, {})
	return e.get(lang(), id)


func speaker(id: String) -> String:
	var e: Dictionary = lines.get(id, {})
	return speakers.get(e.get("speaker", ""), {}).get("name", "")


func voice(id: String) -> AudioStream:
	var p := "res://assets/audio/voice/%s/%s.ogg" % [lang(), id]
	return load(p) if ResourceLoader.exists(p) else null
