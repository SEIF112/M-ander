class_name EventManager
extends RefCounted

var ticks_left := 0

var _rng: RandomNumberGenerator
var _tuning: SimulationTuning


func _init(map_seed: int, simulation_tuning: SimulationTuning) -> void:
	_tuning = simulation_tuning
	_rng = MapGenerator._make_rng(map_seed, "events")


func is_flooding() -> bool:
	return ticks_left > 0


## Würfelt, ob in diesem Tick ein Hochwasser beginnt (nie, solange schon eines läuft)
func roll_flood_start() -> bool:
	if is_flooding():
		return false
	var chance_per_tick := _tuning.flood_chance_per_year / float(_tuning.ticks_per_year)
	return _rng.randf() < chance_per_tick


func start_flood() -> void:
	ticks_left = maxi(_tuning.flood_duration_ticks, 1)


func stop_flood() -> void:
	ticks_left = 0


## Gibt true zurück, wenn das Hochwasser mit diesem Tick endet
func count_down() -> bool:
	if ticks_left <= 0:
		return false
	ticks_left -= 1
	return ticks_left == 0
