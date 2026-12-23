class_name Ecology
extends Node
## Rumore del giocatore sulla sabbia. Non conosce la missione: vale sempre, ovunque.

const RATE := 0.032
const HEAR := 0.35                         # il verme si avvicina
const HUNT := 0.72                         # il verme caccia

var box: Node
var heat := 0.0                            # allarme accumulato 0..1
var noise := 0.0                           # rumore istantaneo 0..1
var heard := Vector3.ZERO                  # ultimo punto sentito
var on_rock := false
var thump := Vector3.INF                   # segnalatore attivo
var log_on := false


## 0 silenzio, 1 motore a fondo. La roccia non trasmette.
func emission() -> float:
	var p: Narem = box.player
	on_rock = box.sector.rock_dist(p.global_position.x, p.global_position.z) <= 0.5
	var k := 0.0
	match p.state:
		Narem.S.DRIVING:
			var r: Rover = box.rover
			# In tempesta il motore gira alto e rende poco: meno strada, stesso rumore.
			var top := 7.2 if box.weather == "storm" else 13.0
			k = clampf(absf(r.speed) / top, 0.0, 1.0) * 0.92 + 0.06 if r.is_on_floor() else 0.0
		Narem.S.FOOT, Narem.S.ENTERING, Narem.S.INTERACTION:
			if p.is_on_floor():
				k = 0.0 if p.speed < 0.25 else (0.05 if p.sneak else (0.37 if p.speed < 2.4 else 0.72))
		_:
			return 0.0
	return k * (0.03 if on_rock else 1.0)


func _physics_process(dt: float) -> void:
	if not box.ready_done:
		return
	noise = lerpf(noise, emission(), 1.0 - exp(-4.0 * dt))
	if noise > 0.15:
		heat += noise * RATE * dt - 0.006 * dt
		heard = box.player.global_position
	else:
		heat -= (0.065 if on_rock else 0.024) * dt
	heat = clampf(heat, 0.0, 1.0)