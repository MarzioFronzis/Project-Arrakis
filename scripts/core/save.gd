extends Node
## Salvataggio atomico (tmp + rename) con backup e validazione schema.

const SCHEMA := 1

var path := "user://save.json"


func write(d: Dictionary) -> bool:
	d["schema"] = SCHEMA
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, "\t"))
	f.close()
	if _load(tmp).is_empty():
		return false
	# Il backup viene aggiornato solo da un file ancora valido.
	if not _load(path).is_empty():
		DirAccess.copy_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(tmp, path) == OK


func read() -> Dictionary:
	var d := _load(path)
	if d.is_empty():
		d = _load(path + ".bak")
	return d


func exists() -> bool:
	return not read().is_empty()


func _load(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(p)) != OK or not (j.data is Dictionary):
		return {}
	var d: Dictionary = j.data
	if int(d.get("schema", -1)) != SCHEMA:
		return {}
	if not (d.get("step") is String) or not (d.get("pos") is Array) or (d["pos"] as Array).size() != 3 or not d.has("seed"):
		return {}
	for c: Variant in d["pos"]:
		if not (c is float or c is int):
			return {}
	return d


func wipe() -> void:
	for p: String in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


static func v3(a: Variant, def := Vector3.ZERO) -> Vector3:
	if a is Array and a.size() == 3:
		return Vector3(a[0], a[1], a[2])
	return def


static func arr(v: Vector3) -> Array:
	return [v.x, v.y, v.z]
