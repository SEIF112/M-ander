class_name MapChanger
extends RefCounted

const RETRY_BALANCE := -0.02

var map: MapData
var simulation_settings: SimulationSettings
var tuning: SimulationTuning
var tick: int = 0
var stats: SimulationStats
var events: EventManager

var _rng: RandomNumberGenerator
var _strongest_source_by_land_tile := {}
var _dead_arm_positions: Array[Vector2i] = []
var _flood_zone: Array[Vector2i] = []


func _init(map_data: MapData, settings: SimulationSettings, simulation_tuning: SimulationTuning) -> void:
	map = map_data
	simulation_settings = settings
	tuning = simulation_tuning
	stats = SimulationStats.new(map)
	events = EventManager.new(map.seed, tuning)
	_rng = MapGenerator._make_rng(map.seed, "simulation")


func step() -> void:
	var season := ClimateModel.season(tick, tuning.ticks_per_year)
	var temperature := ClimateModel.temperature(season, simulation_settings.min_temperature, simulation_settings.max_temperature)
	var vegetation_level := ClimateModel.vegetation_level(temperature, simulation_settings.min_temperature,
			simulation_settings.max_temperature, simulation_settings.max_vegetation)
	var groundwater_level := ClimateModel.groundwater_norm(simulation_settings.groundwater_table, tuning.groundwater_range)

	_update_flood(temperature, groundwater_level)
	_update_vegetation(vegetation_level)

	if not events.is_flooding():
		var river_shape := RiverGeometry.analyze(map.river_path, tuning.smoothing_passes, tuning.curvature_span, tuning.k_ref)
		var crossed_positions := _erode_banks(river_shape, temperature, groundwater_level)
		move_river(crossed_positions)
	silt_dead_arms()

	tick += 1
	stats.on_tick(tick)
	map.map_changed.emit()


func dead_arm_count() -> int:
	return _dead_arm_positions.size()


func is_flooding() -> bool:
	return events.is_flooding()


# ---------- Hochwasser ----------

func _update_flood(temperature: float, groundwater_level: float) -> void:
	if events.roll_flood_start():
		begin_flood()
	if events.is_flooding() and events.count_down():
		end_flood(temperature, groundwater_level)


## Alle Landtiles im Umkreis des Flusses werden überflutet. Der Button im HUD ruft diese Funktion ebenfalls auf.
func begin_flood() -> void:
	if events.is_flooding() or map.river_path.is_empty():
		return
	events.start_flood()
	_flood_zone = FloodModel.collect_zone(map, tuning.flood_radius)
	for zone_position in _flood_zone:
		var zone_tile := map.get_tile(zone_position.x, zone_position.y)
		if zone_tile.water_state == Enums.WaterState.NONE:
			zone_tile.water_state = Enums.WaterState.FLOOD
	stats.on_flood_started(tick)
	map.map_changed.emit()


## Sucht den günstigsten Weg durch das überflutete Gebiet und leitet den Fluss um, falls es sich genug lohnt
func end_flood(temperature: float, groundwater_level: float) -> void:
	events.stop_flood()
	if map.river_path.is_empty():
		return

	var cost_by_position := _build_flood_cost_map(temperature, groundwater_level)
	var source_position: Vector2i = map.river_path[0]
	var mouth_position: Vector2i = map.river_path[map.river_path.size() - 1]
	var cheapest_path := HexPathfinder.cheapest_path(source_position, mouth_position, cost_by_position)

	if not cheapest_path.is_empty() and cheapest_path != map.river_path:
		var current_cost := HexPathfinder.path_cost(map.river_path, cost_by_position)
		var new_cost := HexPathfinder.path_cost(cheapest_path, cost_by_position)
		if FloodModel.should_reroute(current_cost, new_cost, tuning):
			_apply_reroute(cheapest_path)

	_clear_flood_tiles()
	map.map_changed.emit()
	if OS.is_debug_build():
		var errors := RiverPath.validate(map)
		if not errors.is_empty():
			push_error("Ungültiger Flusspfad nach dem Hochwasser (Tick %d): %s" % [tick, errors[0]])


func _build_flood_cost_map(temperature: float, groundwater_level: float) -> Dictionary:
	var cost_by_position := {}
	for path_position in map.river_path:
		cost_by_position[path_position] = tuning.flood_channel_cost
	for zone_position in _flood_zone:
		var zone_tile := map.get_tile(zone_position.x, zone_position.y)
		if zone_tile.water_state == Enums.WaterState.RIVER_DEAD:
			cost_by_position[zone_position] = tuning.flood_dead_arm_cost
		elif zone_tile.water_state == Enums.WaterState.FLOOD:
			var material_data := MaterialRegestry.get_material_data(zone_tile.material)
			var resistance := ErosionModel.effective_resistance(zone_tile, material_data, temperature, groundwater_level, tuning)
			cost_by_position[zone_position] = FloodModel.land_cost(resistance, tuning)
	return cost_by_position


func _apply_reroute(new_path: Array[Vector2i]) -> void:
	var old_positions := {}
	for old_position in map.river_path:
		old_positions[old_position] = true
	var new_positions := {}
	for new_position in new_path:
		new_positions[new_position] = true

	# Neue Flusstiles: Land oder zurückeroberter Altarm
	for new_position in new_path:
		if old_positions.has(new_position):
			continue
		var added_tile := map.get_tile(new_position.x, new_position.y)
		if added_tile.water_state == Enums.WaterState.RIVER_DEAD:
			stats.on_dead_arm_recaptured()
		else:
			stats.on_became_water(added_tile)
		ErosionModel.make_water(added_tile, tuning)

	# Altarm-Liste bereinigen, dann den verlassenen Lauf als Altarm eintragen
	var remaining_dead_positions: Array[Vector2i] = []
	for dead_position in _dead_arm_positions:
		if map.get_tile(dead_position.x, dead_position.y).water_state == Enums.WaterState.RIVER_DEAD:
			remaining_dead_positions.append(dead_position)

	var abandoned_count := 0
	for old_position in map.river_path:
		if new_positions.has(old_position):
			continue
		ErosionModel.make_dead_arm(map.get_tile(old_position.x, old_position.y), tuning)
		remaining_dead_positions.append(old_position)
		abandoned_count += 1

	_dead_arm_positions = remaining_dead_positions
	stats.on_avulsion(abandoned_count, tick)
	map.river_path = new_path


func _clear_flood_tiles() -> void:
	for zone_position in _flood_zone:
		var zone_tile := map.get_tile(zone_position.x, zone_position.y)
		if zone_tile.water_state == Enums.WaterState.FLOOD:
			zone_tile.water_state = Enums.WaterState.NONE
	_flood_zone.clear()


# ---------- Alltag des Flusses ----------

func _update_vegetation(vegetation_level: float) -> void:
	var interval := maxi(tuning.vegetation_interval_ticks, 1)
	if tick % interval != 0:
		return
	var response := 1.0 - pow(1.0 - tuning.vegetation_response, interval)
	for tile: Tile in map.tiles.values():
		if tile.water_state != Enums.WaterState.NONE:
			continue
		var target := ClimateModel.vegetation_target(tile.max_vegetation_potential, vegetation_level)
		tile.vegetation_density = ClimateModel.vegetation_step(tile.vegetation_density, target, response)


func _erode_banks(river_shape: RiverGeometry.RiverShape, temperature: float, groundwater_level: float) -> Array[Vector2i]:
	var weight_sum_by_land_tile := {}
	var strongest_weight_by_land_tile := {}
	_strongest_source_by_land_tile.clear()

	var path := map.river_path
	for path_index in path.size():
		var curve_strength := river_shape.strength_at(path_index)
		for neighbor in map.get_neighbors(path[path_index].x, path[path_index].y):
			if neighbor.water_state != Enums.WaterState.NONE:
				continue
			var neighbor_position := Vector2i(neighbor.axial_q, neighbor.axial_r)
			var side := river_shape.side_of(path_index, neighbor_position)
			var erosion_weight := RiverGeometry.erosion_weight(side, curve_strength)
			weight_sum_by_land_tile[neighbor_position] = weight_sum_by_land_tile.get(neighbor_position, 0.0) + erosion_weight
			if erosion_weight > strongest_weight_by_land_tile.get(neighbor_position, -1.0):
				strongest_weight_by_land_tile[neighbor_position] = erosion_weight
				_strongest_source_by_land_tile[neighbor_position] = path[path_index]

	var crossed_positions: Array[Vector2i] = []
	for land_position: Vector2i in weight_sum_by_land_tile:
		var tile := map.get_tile(land_position.x, land_position.y)
		var material_data := MaterialRegestry.get_material_data(tile.material)
		var resistance := ErosionModel.effective_resistance(tile, material_data, temperature, groundwater_level, tuning)
		var jitter := ErosionModel.jitter_factor(_rng, tuning)
		tile.bank_balance += ErosionModel.erosion_gain(simulation_settings, tuning, resistance,
				weight_sum_by_land_tile[land_position], 1.0, jitter)
		if ErosionModel.becomes_water(tile.bank_balance):
			crossed_positions.append(land_position)
	return crossed_positions


func move_river(crossed_positions: Array[Vector2i]) -> void:
	crossed_positions.sort_custom(_compare_by_balance)
	var path_changed := false
	for land_position in crossed_positions:
		var tile := map.get_tile(land_position.x, land_position.y)
		if tile.water_state != Enums.WaterState.NONE:
			continue

		var cutoff := RiverPath.cut_through(map, map.river_path, land_position, tuning.cutoff_min_loop_tiles)
		if cutoff.is_cut():
			_apply_cutoff(cutoff)
			path_changed = true
			continue

		var new_path := _try_move(land_position)
		if new_path.is_empty():
			tile.bank_balance = minf(tile.bank_balance, RETRY_BALANCE)
		else:
			_apply_path(new_path)
			path_changed = true

	if path_changed and OS.is_debug_build():
		var errors := RiverPath.validate(map)
		if not errors.is_empty():
			push_error("Ungültiger Flusspfad nach Tick %d: %s" % [tick, errors[0]])


func silt_dead_arms() -> void:
	var remaining_positions: Array[Vector2i] = []
	for dead_position in _dead_arm_positions:
		var tile := map.get_tile(dead_position.x, dead_position.y)
		var silt_loss := ErosionModel.dead_arm_silt_loss(simulation_settings, tuning)
		tile.bank_balance -= silt_loss * ErosionModel.jitter_factor(_rng, tuning)
		if ErosionModel.becomes_land(tile.bank_balance):
			ErosionModel.make_land(tile)
		else:
			remaining_positions.append(dead_position)
	_dead_arm_positions = remaining_positions


func _compare_by_balance(first_position: Vector2i, second_position: Vector2i) -> bool:
	var first_balance := map.get_tile(first_position.x, first_position.y).bank_balance
	var second_balance := map.get_tile(second_position.x, second_position.y).bank_balance
	if first_balance != second_balance:
		return first_balance > second_balance
	return first_position.y < second_position.y or (first_position.y == second_position.y and first_position.x < second_position.x)


func _try_move(land_position: Vector2i) -> Array[Vector2i]:
	var path := map.river_path
	var index_by_position := RiverPath.index_map(path)
	var candidate_indices: Array[int] = []

	if _strongest_source_by_land_tile.has(land_position):
		var source_position: Vector2i = _strongest_source_by_land_tile[land_position]
		if index_by_position.has(source_position):
			candidate_indices.append(index_by_position[source_position])
	for direction in MapData.AXIAL_DIRECTIONS:
		var neighbor_position: Vector2i = land_position + direction
		if index_by_position.has(neighbor_position):
			var neighbor_index: int = index_by_position[neighbor_position]
			if not candidate_indices.has(neighbor_index):
				candidate_indices.append(neighbor_index)

	for path_index in candidate_indices:
		var new_path := RiverPath.replace_tile(map, path, path_index, land_position)
		if not new_path.is_empty():
			return new_path
	var no_move: Array[Vector2i] = []
	return no_move


func _apply_path(new_path: Array[Vector2i]) -> void:
	var old_positions := {}
	for position in map.river_path:
		old_positions[position] = true
	var new_positions := {}
	for position in new_path:
		new_positions[position] = true

	for position in new_path:
		if not old_positions.has(position):
			var added_tile := map.get_tile(position.x, position.y)
			ErosionModel.make_water(added_tile, tuning)
			stats.on_became_water(added_tile)
	for position in map.river_path:
		if not new_positions.has(position):
			var freed_tile := map.get_tile(position.x, position.y)
			ErosionModel.make_land(freed_tile)
			stats.on_became_land(freed_tile)
	map.river_path = new_path


func _apply_cutoff(cutoff: RiverPath.CutResult) -> void:
	var connector_tile := map.get_tile(cutoff.connector.x, cutoff.connector.y)
	ErosionModel.make_water(connector_tile, tuning)
	stats.on_became_water(connector_tile)

	for dead_position in cutoff.dead_tiles:
		var dead_tile := map.get_tile(dead_position.x, dead_position.y)
		ErosionModel.make_dead_arm(dead_tile, tuning)
		_dead_arm_positions.append(dead_position)

	stats.on_cut_off(cutoff.dead_tiles.size(), tick)
	map.river_path = cutoff.new_path
