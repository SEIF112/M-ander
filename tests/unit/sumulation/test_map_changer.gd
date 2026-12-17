extends TestBase
class_name TestMapChanger

func _init():
	_name = "Map changer (path model)"

func run() -> void:
	test_path_stays_valid()
	test_state_invariants()
	test_soft_moves_faster_than_hard()
	test_determinism()
	test_growth_report()


func _make_changer(seed_value: int) -> MapChanger:
	var gen := MapGenerationSettings.new()
	gen.seed_value = seed_value
	var sim := SimulationSettings.new()
	var tuning := SimulationTuning.new()
	return MapChanger.new(MapGenerator.generate(gen, sim, tuning), sim, tuning)


func test_path_stays_valid() -> void:
	var changer := _make_changer(11)
	var start_path := changer.map.river_path.duplicate()
	var always_valid := true
	var first_error := ""
	for i in 364 * 2:
		changer.step()
		var errors := RiverPath.validate(changer.map)
		if not errors.is_empty() and always_valid:
			always_valid = false
			first_error = "(Tick %d: %s)" % [changer.tick, errors[0]]
	assert_equal(always_valid, true, "The river path is valid after every tick " + first_error)
	var path := changer.map.river_path
	assert_equal(path[0], start_path[0], "The source never moves")
	assert_equal(path[path.size() - 1], start_path[start_path.size() - 1], "The mouth never moves")
	assert_equal(path != start_path, true, "The river has moved after two years")


func test_state_invariants() -> void:
	var changer := _make_changer(11)
	for i in 364 * 3:
		changer.step()
	var water := 0
	var balances_ok := true
	var vegetation_ok := true
	for tile: Tile in changer.map.tiles.values():
		if tile.water_state == Enums.WaterState.RIVER_ACTIVE:
			water += 1
			if tile.bank_balance < 0.0:
				balances_ok = false
		elif tile.water_state == Enums.WaterState.NONE and tile.bank_balance >= 0.0:
			balances_ok = false
		if tile.vegetation_density < 0.0 or tile.vegetation_density > 1.0:
			vegetation_ok = false
	assert_equal(balances_ok, true, "Water has a balance >= 0 and land a balance < 0")
	assert_equal(vegetation_ok, true, "Vegetation density stays within 0..1")
	assert_equal(water, changer.map.river_path.size(), "Water tiles equal the path length")
	assert_equal(changer.stats.water_now, water, "Stats water counter matches the real number of water tiles")


func _new_water_for(material: Enums.TileMaterial, years: int) -> int:
	var gen := MapGenerationSettings.new()
	gen.seed_value = 21
	gen.base_material = material
	for m in Enums.TileMaterial.values():
		gen.enabled_materials[m] = (m == material)
	var sim := SimulationSettings.new()
	var tuning := SimulationTuning.new()
	tuning.flood_chance_per_year = 0.0
	var changer := MapChanger.new(MapGenerator.generate(gen, sim, tuning), sim, tuning)
	for i in tuning.ticks_per_year * years:
		changer.step()
	return changer.stats.eroded_events


func test_soft_moves_faster_than_hard() -> void:
	var sand := _new_water_for(Enums.TileMaterial.SAND, 5)
	var stone := _new_water_for(Enums.TileMaterial.STONE, 5)
	print("New water tiles after 5 years: sand ", sand, ", stone ", stone)
	assert_equal(sand > stone, true, "A river in soft ground moves faster than in hard ground")


func test_determinism() -> void:
	var a := _make_changer(5)
	var b := _make_changer(5)
	for i in 400:
		a.step()
		b.step()
	assert_equal(a.map.river_path == b.map.river_path, true, "Same seed gives the same river")
	var diffs := 0
	for key: Vector2i in a.map.tiles:
		var ta: Tile = a.map.tiles[key]
		var tb: Tile = b.map.tiles[key]
		if ta.water_state != tb.water_state or ta.bank_balance != tb.bank_balance:
			diffs += 1
	assert_equal(diffs, 0, "Same seed gives the same tile states")


## Messung zum Einstellen: Pfadlänge über die Zeit. Prüft nur, dass der Pfad gültig bleibt.
func test_growth_report() -> void:
	var all_valid := true
	for seed_value in [11, 21]:
		var changer := _make_changer(seed_value)
		var line := "Seed %d: path length at start %d" % [seed_value, changer.map.river_path.size()]
		for year in range(1, 11):
			for i in 364:
				changer.step()
			if year == 1 or year == 3 or year == 10:
				line += " | year %d: %d (new water tiles %d)" % [year, changer.map.river_path.size(), changer.stats.eroded_events]
		print(line)
		if not RiverPath.validate(changer.map).is_empty():
			all_valid = false
	assert_equal(all_valid, true, "The river stays valid for 10 years")
