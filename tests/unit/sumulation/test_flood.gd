extends TestBase
class_name TestFlood

const NECK_POSITION := Vector2i(1, 4)


func _init():
	_name = "Flood and river reroute"


func run() -> void:
	test_zone()
	test_costs_and_decision()
	test_flood_frequency()
	test_flood_lifecycle()
	test_reroute_through_neck()
	test_no_reroute_for_small_saving()
	test_river_can_reclaim_its_old_bed()
	test_floods_in_long_run()
	test_determinism_with_floods()


func _build_gooseneck_map() -> MapData:
	var map := MapData.new()
	map.generate_empty(8, 8)
	map.river_path.assign(TestRiverCutoff.GOOSENECK_PATH)
	RiverPath.mark_water(map, SimulationTuning.new())
	return map


func _quiet_tuning() -> SimulationTuning:
	var tuning := SimulationTuning.new()
	tuning.flood_chance_per_year = 0.0
	tuning.flood_min_saving = 4.0
	tuning.flood_radius = 1
	return tuning


func _count_tiles(map: MapData, water_state: Enums.WaterState) -> int:
	var count := 0
	for tile: Tile in map.tiles.values():
		if tile.water_state == water_state:
			count += 1
	return count


func _closest_path_distance(tile_position: Vector2i, path: Array[Vector2i]) -> int:
	var closest_distance := 1000
	for path_position in path:
		closest_distance = mini(closest_distance, HexMath.hex_distance(tile_position, path_position))
	return closest_distance


func _make_changer(seed_value: int, flood_chance_per_year: float) -> MapChanger:
	var generation_settings := MapGenerationSettings.new()
	generation_settings.seed_value = seed_value
	generation_settings.river_amplitude = 5.0
	var simulation_settings := SimulationSettings.new()
	var tuning := SimulationTuning.new()
	tuning.flood_chance_per_year = flood_chance_per_year
	var map := MapGenerator.generate(generation_settings, simulation_settings, tuning)
	return MapChanger.new(map, simulation_settings, tuning)


func test_zone() -> void:
	var map := _build_gooseneck_map()
	var path_lookup := RiverPath.index_map(map.river_path)
	for radius in [0, 1, 2]:
		var zone := FloodModel.collect_zone(map, radius)
		var zone_lookup := {}
		var all_within_radius := true
		for zone_position in zone:
			zone_lookup[zone_position] = true
			var distance := _closest_path_distance(zone_position, map.river_path)
			if distance < 1 or distance > radius:
				all_within_radius = false
		assert_equal(all_within_radius, true, "Zone radius %d: every tile lies on a ring around the river, none on the river itself" % radius)
		assert_equal(zone_lookup.size(), zone.size(), "Zone radius %d: no tile appears twice" % radius)

		var neighbors_included := true
		if radius >= 1:
			for path_position in map.river_path:
				for neighbor in map.get_neighbors(path_position.x, path_position.y):
					var neighbor_position := Vector2i(neighbor.axial_q, neighbor.axial_r)
					if not path_lookup.has(neighbor_position) and not zone_lookup.has(neighbor_position):
						neighbors_included = false
		assert_equal(neighbors_included, true, "Zone radius %d: all direct neighbors of the river are flooded" % radius)
	assert_equal(FloodModel.collect_zone(map, 0).size(), 0, "Radius 0 floods nothing")


func test_costs_and_decision() -> void:
	var tuning := SimulationTuning.new()
	tuning.flood_min_saving = 4.0
	assert_equal(FloodModel.land_cost(10.0, tuning) < FloodModel.land_cost(90.0, tuning), true, "Harder ground is more expensive to cut through")
	assert_equal(FloodModel.land_cost(0.0, tuning) > tuning.flood_channel_cost, true, "Even soft land is more expensive than the existing channel")
	assert_equal(FloodModel.should_reroute(20.0, 15.0, tuning), true, "A saving above the minimum triggers a reroute")
	assert_equal(FloodModel.should_reroute(20.0, 16.0, tuning), true, "A saving exactly at the minimum triggers a reroute")
	assert_equal(FloodModel.should_reroute(20.0, 17.0, tuning), false, "A saving below the minimum does not")


func test_flood_frequency() -> void:
	var tuning := SimulationTuning.new()
	tuning.flood_chance_per_year = 1.0
	var events := EventManager.new(7, tuning)
	var started := 0
	for tick_number in tuning.ticks_per_year * 50:
		if events.roll_flood_start():
			events.start_flood()
			started += 1
		events.count_down()
	assert_equal(started >= 25 and started <= 70, true, "One flood per year on average gives about 46 floods in 50 years (got %d)" % started)

	tuning.flood_chance_per_year = 0.0
	var quiet_events := EventManager.new(7, tuning)
	var quiet_started := 0
	for tick_number in tuning.ticks_per_year * 20:
		if quiet_events.roll_flood_start():
			quiet_started += 1
	assert_equal(quiet_started, 0, "A chance of 0 never floods")


func test_flood_lifecycle() -> void:
	var changer := _make_changer(11, 0.0)
	changer.tuning.flood_duration_ticks = 60
	var start_path := changer.map.river_path.duplicate()

	changer.begin_flood()
	assert_equal(changer.is_flooding(), true, "The flood begins")
	assert_equal(_count_tiles(changer.map, Enums.WaterState.FLOOD) > 0, true, "Land around the river is flooded")
	assert_equal(RiverPath.validate(changer.map).size(), 0, "Flood tiles do not break the path rules")

	for tick_number in 10:
		changer.step()
	assert_equal(changer.map.river_path == start_path, true, "The river does not move while the flood lasts")
	assert_equal(changer.is_flooding(), true, "The flood is still going after 10 ticks")

	for tick_number in 60:
		changer.step()
	assert_equal(changer.is_flooding(), false, "The flood ends after its duration")
	assert_equal(_count_tiles(changer.map, Enums.WaterState.FLOOD), 0, "No flood tiles remain after the flood")
	assert_equal(changer.stats.flood_count, 1, "One flood is counted")
	assert_equal(RiverPath.validate(changer.map).size(), 0, "The river is valid after the flood")


func test_reroute_through_neck() -> void:
	var map := _build_gooseneck_map()
	var changer := MapChanger.new(map, SimulationSettings.new(), _quiet_tuning())

	changer.begin_flood()
	assert_equal(map.get_tile(NECK_POSITION.x, NECK_POSITION.y).water_state, Enums.WaterState.FLOOD, "The neck tile is flooded")
	changer.end_flood(10.0, 0.5)

	var expected_path: Array[Vector2i] = [Vector2i(3, 0), Vector2i(2, 1), Vector2i(1, 2), Vector2i(1, 3),
			NECK_POSITION, Vector2i(1, 5), Vector2i(1, 6), Vector2i(0, 7)]
	assert_equal(map.river_path == expected_path, true, "The river takes the shortcut through the neck")
	assert_equal(_count_tiles(map, Enums.WaterState.RIVER_DEAD), 9, "The abandoned loop is an oxbow of nine tiles")
	assert_equal(changer.dead_arm_count(), 9, "The changer keeps track of the oxbow")
	assert_equal(_count_tiles(map, Enums.WaterState.FLOOD), 0, "No flood tiles remain")
	assert_equal(changer.stats.avulsion_count, 1, "One reroute is counted")
	assert_equal(changer.stats.cutoff_count, 0, "A reroute is not counted as a cut-off")
	assert_equal(changer.stats.water_now, 8, "The water counter follows the new path length")
	assert_equal(RiverPath.validate(map).size(), 0, "The path is valid after the reroute")


func test_no_reroute_for_small_saving() -> void:
	var map := _build_gooseneck_map()
	var tuning := _quiet_tuning()
	tuning.flood_min_saving = 100.0
	var changer := MapChanger.new(map, SimulationSettings.new(), tuning)

	changer.begin_flood()
	changer.end_flood(10.0, 0.5)
	assert_equal(map.river_path == TestRiverCutoff.GOOSENECK_PATH, true, "Without enough saving the river keeps its course")
	assert_equal(changer.stats.avulsion_count, 0, "No reroute is counted")
	assert_equal(changer.dead_arm_count(), 0, "No oxbow is created")
	assert_equal(_count_tiles(map, Enums.WaterState.FLOOD), 0, "The flood tiles are land again")
	assert_equal(RiverPath.validate(map).size(), 0, "The river is still valid")


func test_river_can_reclaim_its_old_bed() -> void:
	var map := _build_gooseneck_map()
	var tuning := _quiet_tuning()
	var changer := MapChanger.new(map, SimulationSettings.new(), tuning)
	changer.begin_flood()
	changer.end_flood(10.0, 0.5)
	assert_equal(changer.dead_arm_count(), 9, "Setup: the loop is an oxbow after the first flood")

	# Zweites Hochwasser: der Altarm ist jetzt billiger als der Hals, aus Land wird kein Flussbett
	tuning.flood_radius = 4
	tuning.flood_dead_arm_cost = 0.1
	tuning.flood_land_cost = 10.0
	tuning.flood_min_saving = 0.05
	changer.begin_flood()
	changer.end_flood(10.0, 0.5)

	assert_equal(map.river_path == TestRiverCutoff.GOOSENECK_PATH, true, "The river reclaims its old bed")
	assert_equal(map.get_tile(NECK_POSITION.x, NECK_POSITION.y).water_state, Enums.WaterState.RIVER_DEAD, "The neck tile is now the oxbow")
	assert_equal(changer.dead_arm_count(), 1, "The dead arm list only contains the neck tile")
	assert_equal(changer.stats.water_now, 16, "The water counter matches the long river again")
	assert_equal(changer.stats.avulsion_count, 2, "Both reroutes are counted")
	assert_equal(RiverPath.validate(map).size(), 0, "The path is valid after reclaiming")


func test_floods_in_long_run() -> void:
	var everything_consistent := true
	var first_problem := ""
	for seed_value in [11, 21, 33]:
		var changer := _make_changer(seed_value, 1.0)
		var start_length := changer.map.river_path.size()
		for year_number in 25:
			for tick_number in changer.tuning.ticks_per_year:
				changer.step()
			if not RiverPath.validate(changer.map).is_empty() and everything_consistent:
				everything_consistent = false
				first_problem = "(seed %d, year %d)" % [seed_value, year_number + 1]

		var active_count := _count_tiles(changer.map, Enums.WaterState.RIVER_ACTIVE)
		var dead_count := _count_tiles(changer.map, Enums.WaterState.RIVER_DEAD)
		var counters_match := active_count == changer.map.river_path.size() \
				and active_count == changer.stats.water_now \
				and dead_count == changer.dead_arm_count()
		if not counters_match and everything_consistent:
			everything_consistent = false
			first_problem = "(seed %d: counters differ)" % seed_value
		print("Seed %d after 25 years: floods %d, reroutes %d, cut-offs %d, path length %d -> %d, oxbow tiles %d" % [
			seed_value, changer.stats.flood_count, changer.stats.avulsion_count, changer.stats.cutoff_count,
			start_length, changer.map.river_path.size(), dead_count])
	assert_equal(everything_consistent, true, "With many floods path, tile states and counters stay consistent " + first_problem)


func test_determinism_with_floods() -> void:
	var first := _make_changer(5, 2.0)
	var second := _make_changer(5, 2.0)
	for tick_number in first.tuning.ticks_per_year * 15:
		first.step()
		second.step()
	assert_equal(first.stats.flood_count > 0, true, "The determinism test really contains floods")
	assert_equal(first.map.river_path == second.map.river_path, true, "Same seed gives the same river with floods")
	var differences := 0
	for tile_position: Vector2i in first.map.tiles:
		var first_tile: Tile = first.map.tiles[tile_position]
		var second_tile: Tile = second.map.tiles[tile_position]
		if first_tile.water_state != second_tile.water_state or first_tile.bank_balance != second_tile.bank_balance:
			differences += 1
	assert_equal(differences, 0, "Same seed gives the same tile states with floods")
