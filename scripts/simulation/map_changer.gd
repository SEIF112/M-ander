class_name MapChanger
extends RefCounted

## Ist ein Zug nicht möglich, fällt die Bilanz knapp unter 0 zurück und der Versuch wiederholt sich später
const RETRY_BALANCE := -0.02

var map: MapData
var sim: SimulationSettings   # dieselbe Instanz wie im SimulationManager, wird jeden Tick live gelesen
var tuning: SimulationTuning
var tick: int = 0
var stats: SimulationStats

var _rng: RandomNumberGenerator
var _sources := {}   # Landtile -> Pfadtile mit dem größten Erosionsbeitrag


func _init(map_data: MapData, sim_settings: SimulationSettings, sim_tuning: SimulationTuning) -> void:
	map = map_data
	sim = sim_settings
	tuning = sim_tuning
	stats = SimulationStats.new(map)
	_rng = MapGenerator._make_rng(map.seed, "simulation")


func step() -> void:
	# 1. Klima (global)
	var season := ClimateModel.season(tick, tuning.ticks_per_year)
	var temperature := ClimateModel.temperature(season, sim.min_temperature, sim.max_temperature)
	var level := ClimateModel.vegetation_level(temperature, sim.min_temperature, sim.max_temperature, sim.max_vegetation)
	var groundwater := ClimateModel.groundwater_norm(sim.groundwater_table, tuning.groundwater_range)

	# 2. Vegetation
	_update_vegetation(level)

	# 3. Flussform entlang des Pfads
	var shape := RiverGeometry.analyze(map.river_path, tuning.smoothing_passes, tuning.curvature_span, tuning.k_ref)

	# 4. Erosion an den Ufern, 5. der Fluss wandert
	var crossed := _erode(shape, temperature, groundwater)
	_move_river(crossed)

	tick += 1
	stats.on_tick(tick)
	map.map_changed.emit()


func _update_vegetation(level: float) -> void:
	var interval := maxi(tuning.vegetation_interval_ticks, 1)
	if tick % interval != 0:
		return
	# Gleiche Dynamik wie pro Tick, auf das Intervall umgerechnet
	var response := 1.0 - pow(1.0 - tuning.vegetation_response, interval)
	for tile: Tile in map.tiles.values():
		if tile.water_state != Enums.WaterState.NONE:
			continue
		var target := ClimateModel.vegetation_target(tile.max_vegetation_potential, level)
		tile.vegetation_density = ClimateModel.vegetation_step(tile.vegetation_density, target, response)


## Erodiert alle Landtiles neben dem Pfad und gibt die zurück, die die Schwelle überschritten haben
func _erode(shape: RiverGeometry.RiverShape, temperature: float, groundwater: float) -> Array[Vector2i]:
	var weights := {}      # Landtile -> Summe der Gewichte aller angrenzenden Pfadtiles
	var strongest := {}    # Landtile -> größter Einzelbeitrag
	_sources.clear()

	var path := map.river_path
	for i in path.size():
		var strength := shape.strength_at(i)
		for neighbor in map.get_neighbors(path[i].x, path[i].y):
			if neighbor.water_state != Enums.WaterState.NONE:
				continue
			var pos := Vector2i(neighbor.axial_q, neighbor.axial_r)
			var weight := RiverGeometry.erosion_weight(shape.side_of(i, pos), strength)
			weights[pos] = weights.get(pos, 0.0) + weight
			if weight > strongest.get(pos, -1.0):
				strongest[pos] = weight
				_sources[pos] = path[i]

	var crossed: Array[Vector2i] = []
	for pos: Vector2i in weights:
		var tile := map.get_tile(pos.x, pos.y)
		var mat := MaterialRegestry.get_material_data(tile.material)
		var resistance := ErosionModel.effective_resistance(tile, mat, temperature, groundwater, tuning)
		var jitter := ErosionModel.jitter_factor(_rng, tuning)
		tile.bank_balance += ErosionModel.erosion_gain(sim, tuning, resistance, weights[pos], 1.0, jitter)
		if ErosionModel.becomes_water(tile.bank_balance):
			crossed.append(pos)
	return crossed


func _move_river(crossed: Array[Vector2i]) -> void:
	crossed.sort_custom(_by_balance)
	var changed := false
	for pos in crossed:
		var tile := map.get_tile(pos.x, pos.y)
		if tile.water_state != Enums.WaterState.NONE:
			continue   # inzwischen vom Fluss besetzt
		var new_path := _try_move(pos)
		if new_path.is_empty():
			tile.bank_balance = minf(tile.bank_balance, RETRY_BALANCE)
		else:
			_apply_path(new_path)
			changed = true
	if changed and OS.is_debug_build():
		var errors := RiverPath.validate(map)
		if not errors.is_empty():
			push_error("Ungültiger Flusspfad nach Tick %d: %s" % [tick, errors[0]])


## Höchste Bilanz zuerst, bei Gleichstand nach Position (damit die Reihenfolge reproduzierbar ist)
func _by_balance(a: Vector2i, b: Vector2i) -> bool:
	var balance_a := map.get_tile(a.x, a.y).bank_balance
	var balance_b := map.get_tile(b.x, b.y).bank_balance
	if balance_a != balance_b:
		return balance_a > balance_b
	return a.y < b.y or (a.y == b.y and a.x < b.x)


## Versucht, das Landtile an pos in den Pfad aufzunehmen. Leeres Array = nicht möglich.
func _try_move(pos: Vector2i) -> Array[Vector2i]:
	var path := map.river_path
	var index_of := RiverPath.index_map(path)
	var candidates: Array[int] = []
	if _sources.has(pos) and index_of.has(_sources[pos]):
		candidates.append(index_of[_sources[pos]])
	for direction in MapData.AXIAL_DIRECTIONS:
		var neighbor: Vector2i = pos + direction
		if index_of.has(neighbor):
			var index: int = index_of[neighbor]
			if not candidates.has(index):
				candidates.append(index)
	for index in candidates:
		var result := RiverPath.replace_tile(map, path, index, pos)
		if not result.is_empty():
			return result
	var none: Array[Vector2i] = []
	return none


## Der Pfad ist die Wahrheit: Tiles werden an den neuen Pfad angepasst
func _apply_path(new_path: Array[Vector2i]) -> void:
	var old_set := {}
	for pos in map.river_path:
		old_set[pos] = true
	var new_set := {}
	for pos in new_path:
		new_set[pos] = true
	for pos in new_path:
		if not old_set.has(pos):
			var tile := map.get_tile(pos.x, pos.y)
			ErosionModel.make_water(tile, tuning)
			stats.on_became_water(tile)
	for pos in map.river_path:
		if not new_set.has(pos):
			var tile := map.get_tile(pos.x, pos.y)
			ErosionModel.make_land(tile)
			stats.on_became_land(tile)
	map.river_path = new_path
