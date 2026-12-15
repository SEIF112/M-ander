extends TestBase
class_name TestRiverCutoff

const NECK_POSITION := Vector2i(1, 4)
const GOOSENECK_PATH: Array[Vector2i] = [
	Vector2i(3, 0), Vector2i(2, 1), Vector2i(1, 2), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3),
	Vector2i(4, 3), Vector2i(5, 3), Vector2i(5, 4), Vector2i(5, 5), Vector2i(4, 5), Vector2i(3, 5),
	Vector2i(2, 5), Vector2i(1, 5), Vector2i(1, 6), Vector2i(0, 7),
]


func _init():
	_name = "River cut-off and oxbow"


func run() -> void:
	test_cut_through_function()
	test_cutoff_in_map_changer()
	test_oxbow_silts_up()
	test_dead_arm_is_never_a_connector()
	test_long_run_report()


func _build_gooseneck_map() -> MapData:
	var map := MapData.new()
	map.generate_empty(8, 8)
	map.river_path.assign(GOOSENECK_PATH)
	RiverPath.mark_water(map, SimulationTuning.new())
	return map


func _count_tiles(map: MapData, water_state: Enums.WaterState) -> int:
	var count := 0
	for tile: Tile in map.tiles.values():
		if tile.water_state == water_state:
			count += 1
	return count


func _make_changer(seed_value: int, river_amplitude: float) -> MapChanger:
	var generation_settings := MapGenerationSettings.new()
	generation_settings.seed_value = seed_value
	generation_settings.river_amplitude = river_amplitude
	var simulation_settings := SimulationSettings.new()
	var tuning := SimulationTuning.new()
	var map := MapGenerator.generate(generation_settings, simulation_settings, tuning)
	return MapChanger.new(map, simulation_settings, tuning)


func test_cut_through_function() -> void:
	var map := _build_gooseneck_map()
	assert_equal(RiverPath.validate(map).size(), 0, "The hand-built goose neck is a valid river")

	var cutoff := RiverPath.cut_through(map, map.river_path, NECK_POSITION, 8)
	assert_equal(cutoff.is_cut(), true, "A land tile touching both legs of a long loop cuts it off")
	assert_equal(cutoff.dead_tiles.size(), 9, "The nine tiles of the loop become the oxbow")
	assert_equal(cutoff.new_path.size(), 8, "The new path is source leg, neck tile and mouth leg")
	assert_equal(cutoff.new_path.has(NECK_POSITION), true, "The neck tile is part of the new path")
	assert_equal(cutoff.new_path[0], Vector2i(3, 0), "The source stays the first tile")
	assert_equal(cutoff.new_path[cutoff.new_path.size() - 1], Vector2i(0, 7), "The mouth stays the last tile")
	assert_equal(RiverPath.is_simple_chain(map, cutoff.new_path), true, "The shortened path is gap-free and unique")

	assert_equal(RiverPath.cut_through(map, map.river_path, NECK_POSITION, 10).is_cut(), false, "A loop below the minimum size is not cut")
	assert_equal(RiverPath.cut_through(map, map.river_path, Vector2i(4, 4), 8).is_cut(), false, "A tile touching only a small loop does not cut")
	assert_equal(RiverPath.cut_through(map, map.river_path, Vector2i(1, 3), 8).is_cut(), false, "A tile that is already part of the path cannot cut")


func test_cutoff_in_map_changer() -> void:
	var map := _build_gooseneck_map()
	var changer := MapChanger.new(map, SimulationSettings.new(), SimulationTuning.new())
	var neck_tile := map.get_tile(NECK_POSITION.x, NECK_POSITION.y)
	neck_tile.bank_balance = 0.5
	var crossed_positions: Array[Vector2i] = [NECK_POSITION]
	changer.move_river(crossed_positions)

	assert_equal(map.river_path.size(), 8, "The river is shorter after the cut-off")
	assert_equal(neck_tile.water_state, Enums.WaterState.RIVER_ACTIVE, "The neck tile is now river")
	assert_equal(_count_tiles(map, Enums.WaterState.RIVER_DEAD), 9, "Nine tiles are now an oxbow")
	assert_equal(changer.dead_arm_count(), 9, "The changer keeps track of the oxbow tiles")
	assert_equal(changer.stats.cutoff_count, 1, "One cut-off is counted")
	assert_equal(changer.stats.water_now, 8, "The water counter drops by the oxbow size")
	assert_equal(RiverPath.validate(map).size(), 0, "The path is valid after the cut-off")


func test_oxbow_silts_up() -> void:
	var map := _build_gooseneck_map()
	var simulation_settings := SimulationSettings.new()
	simulation_settings.sediment_amount = 10.0
	var tuning := SimulationTuning.new()
	tuning.river_depth = 1.0
	tuning.jitter = 0.2
	tuning.dead_silt_rate = 0.01
	var changer := MapChanger.new(map, simulation_settings, tuning)

	map.get_tile(NECK_POSITION.x, NECK_POSITION.y).bank_balance = 0.5
	var crossed_positions: Array[Vector2i] = [NECK_POSITION]
	changer.move_river(crossed_positions)
	var oxbow_positions: Array[Vector2i] = []
	for tile: Tile in map.tiles.values():
		if tile.water_state == Enums.WaterState.RIVER_DEAD:
			oxbow_positions.append(Vector2i(tile.axial_q, tile.axial_r))

	for round_number in 3:
		changer.silt_dead_arms()
	assert_equal(changer.dead_arm_count(), 9, "The oxbow does not silt up within a few ticks")

	for round_number in 30:
		changer.silt_dead_arms()
	assert_equal(changer.dead_arm_count(), 0, "After enough ticks the oxbow is gone")
	var all_land := true
	for position in oxbow_positions:
		var tile := map.get_tile(position.x, position.y)
		if tile.water_state != Enums.WaterState.NONE or tile.bank_balance != -1.0:
			all_land = false
	assert_equal(all_land, true, "Silted oxbow tiles are land with a fresh balance")
	assert_equal(RiverPath.validate(map).size(), 0, "The river is still valid")


func test_dead_arm_is_never_a_connector() -> void:
	var map := MapData.new()
	map.generate_empty(8, 6)
	map.river_path.assign([Vector2i(3, 0), Vector2i(3, 1), Vector2i(2, 2), Vector2i(2, 3), Vector2i(1, 4), Vector2i(1, 5)])
	RiverPath.mark_water(map, SimulationTuning.new())

	var bulge := RiverPath.replace_tile(map, map.river_path, 1, Vector2i(4, 1))
	assert_equal(bulge.is_empty(), false, "Without an oxbow the bulge is possible")
	map.get_tile(4, 0).water_state = Enums.WaterState.RIVER_DEAD
	var blocked := RiverPath.replace_tile(map, map.river_path, 1, Vector2i(4, 1))
	assert_equal(blocked.is_empty(), true, "An oxbow tile is not used as a connecting tile")


func test_long_run_report() -> void:
	var everything_consistent := true
	var first_problem := ""
	for seed_value in [11, 21, 33]:
		var changer := _make_changer(seed_value, 5.0)
		var start_length := changer.map.river_path.size()
		for _tick_number in 364 * 20:
			changer.step()
		var active_count := _count_tiles(changer.map, Enums.WaterState.RIVER_ACTIVE)
		var dead_count := _count_tiles(changer.map, Enums.WaterState.RIVER_DEAD)
		var consistent := RiverPath.validate(changer.map).is_empty() \
				and active_count == changer.map.river_path.size() \
				and active_count == changer.stats.water_now \
				and dead_count == changer.dead_arm_count()
		if not consistent:
			everything_consistent = false
			if first_problem.is_empty():
				first_problem = "(seed %d)" % seed_value
		print("Seed %d after 20 years: cut-offs %d, path length %d -> %d, oxbow tiles %d, new water tiles %d" % [
			seed_value, changer.stats.cutoff_count, start_length, changer.map.river_path.size(),
			dead_count, changer.stats.eroded_events])
	assert_equal(everything_consistent, true, "Path, tile states and counters agree after 20 years " + first_problem)
