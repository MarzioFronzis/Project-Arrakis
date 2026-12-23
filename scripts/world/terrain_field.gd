class_name TerrainField
extends RefCounted
## Funzione globale e deterministica di quota/materiale. Immutabile dopo _init: leggibile dai worker.

const DEFAULT_SEED := 48104
const HALF := 1024.0
const EDGE := 880.0
const CELL := 128.0

## Luoghi narrativi: posizione x,z; raggio roccia; rialzo.
const POI := {
	"refuge": [-620.0, 620.0, 62.0, 3.0],
	"crest1": [-600.0, 250.0, 11.0, 2.0],
	"crest2": [-230.0, 330.0, 11.0, 2.0],
	"crest3": [120.0, 60.0, 11.0, 2.0],
	"ash": [560.0, 40.0, 40.0, 3.0],
	"pass": [420.0, -420.0, 58.0, 3.5],
	"threshold": [-740.0, -720.0, 60.0, 9.0],
}
## Punti su sabbia (nessuna roccia): radura del richiamo e porte della cavalcata.
const SAND := {
	"call": [325.0, -470.0],
	"gate1": [120.0, -700.0],
	"gate2": [-260.0, -420.0],
	"gate3": [-560.0, -180.0],
}

var world_seed: int
## Ogni voce: [x, z, raggio, quota]
var rocks: Array = []
var _low := FastNoiseLite.new()
var _mid := FastNoiseLite.new()
var _edge := FastNoiseLite.new()
var _cells := {}
var _none: Array = []


func _init(s := DEFAULT_SEED) -> void:
	world_seed = s
	for pair: Array in [[_low, 0.0022, 0], [_mid, 0.012, 1], [_edge, 0.045, 2]]:
		var n: FastNoiseLite = pair[0]
		n.seed = s + pair[2]
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
		n.frequency = pair[1]
	for k: String in POI:
		var p: Array = POI[k]
		rocks.append([p[0], p[1], p[2], _dunes(p[0], p[1]) + p[3]])
	_scatter()
	for r: Array in rocks:
		var reach: float = r[2] + 34.0
		for cx in range(floori((r[0] - reach) / CELL), floori((r[0] + reach) / CELL) + 1):
			for cz in range(floori((r[1] - reach) / CELL), floori((r[1] + reach) / CELL) + 1):
				var key := Vector2i(cx, cz)
				if not _cells.has(key):
					_cells[key] = []
				_cells[key].append(r)


## Affioramenti sicuri secondari, lontani da luoghi e corridoi della cavalcata.
func _scatter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed * 7 + 13
	var tries := 0
	var made := 0
	while made < 18 and tries < 900:
		tries += 1
		var x := rng.randf_range(-800, 800)
		var z := rng.randf_range(-800, 800)
		var r := rng.randf_range(13, 24)
		var ok := true
		for o: Array in rocks:
			if Vector2(o[0] - x, o[1] - z).length() < o[2] + r + 95.0:
				ok = false
				break
		for k: String in SAND:
			if Vector2(SAND[k][0] - x, SAND[k][1] - z).length() < 130.0:
				ok = false
		if ok:
			rocks.append([x, z, r, _dunes(x, z) + rng.randf_range(1.8, 3.2)])
			made += 1


func _dunes(x: float, z: float) -> float:
	var l := _low.get_noise_2d(x, z)
	var u := (x * 0.82 + z * 0.57 + l * 70.0) / 96.0
	var f := u - floorf(u)
	var p := smoothstep(0.0, 0.7, f) if f < 0.7 else smoothstep(1.0, 0.7, f)
	var amp := 1.5 + 8.0 * clampf(0.5 + 0.9 * _low.get_noise_2d(x + 900.0, z - 400.0), 0.0, 1.0)
	return l * 13.0 + p * amp + _mid.get_noise_2d(x, z) * 1.6


func _near(x: float, z: float) -> Array:
	return _cells.get(Vector2i(floori(x / CELL), floori(z / CELL)), _none)


func height(x: float, z: float) -> float:
	var h := _dunes(x, z)
	for r: Array in _near(x, z):
		var dx: float = x - r[0]
		var dz: float = z - r[1]
		var d := sqrt(dx * dx + dz * dz)
		if d < r[2] + 30.0:
			var t := 1.0 - smoothstep(r[2], r[2] + 26.0, d)
			h = lerpf(h, r[3] + _mid.get_noise_2d(x * 3.0, z * 3.0) * 0.35, t)
	var e := maxf(absf(x), absf(z))
	if e > EDGE:
		var k := clampf((e - EDGE) / 70.0, 0.0, 1.0)
		h += k * k * (3.0 - 2.0 * k) * (74.0 + 26.0 * _mid.get_noise_2d(x * 0.6, z * 0.6))
	return h


func height_v(p: Vector3) -> float:
	return height(p.x, p.z)


## 0 = sabbia, 1 = roccia (il verme non entra oltre 0.4).
func rock(x: float, z: float) -> float:
	var m := 0.0
	for r: Array in _near(x, z):
		var dx: float = x - r[0]
		var dz: float = z - r[1]
		var d := sqrt(dx * dx + dz * dz) + _edge.get_noise_2d(x, z) * 4.0
		m = maxf(m, 1.0 - smoothstep(r[2] - 2.0, r[2] + 6.0, d))
	var e := maxf(absf(x), absf(z))
	if e > EDGE:
		m = maxf(m, smoothstep(EDGE, EDGE + 16.0, e))
	return m


func spice(x: float, z: float) -> float:
	return smoothstep(0.35, 0.8, _low.get_noise_2d(x * 2.2 - 3000.0, z * 2.2 + 1500.0))


func normal(x: float, z: float, d := 1.0) -> Vector3:
	return Vector3(height(x - d, z) - height(x + d, z), 2.0 * d, height(x, z - d) - height(x, z + d)).normalized()


func on_rock(p: Vector3) -> bool:
	return rock(p.x, p.z) > 0.4


func inside(x: float, z: float, margin := 0.0) -> bool:
	return absf(x) < EDGE - margin and absf(z) < EDGE - margin


func at(x: float, z: float, up := 0.0) -> Vector3:
	return Vector3(x, height(x, z) + up, z)


func place(name: String, up := 0.0) -> Vector3:
	var p: Array = POI[name] if POI.has(name) else SAND[name]
	return at(p[0], p[1], up)
