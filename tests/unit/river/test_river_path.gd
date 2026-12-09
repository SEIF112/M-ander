extends TestBase
class_name TestRiverPath

func _init():
	_name = "River path"

func run() -> void:
	test_hex_line()
	test_build_path()
	test_validator()
	test_generated_rivers()
	test_replace_tile()


func _pts(values: Array) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for v in values:
		result.append(v)
	return result


func _adjacent_chain(path: Array[Vector2i]) -> bool:
	for i in range(1, path.size()):
		if HexMath.hex_distance(path[i - 1], path[i]) != 1:
			return false
	return true


func _unique(path: Array[Vector2i]) -> bool:
	var seen := {}
	for p in path:
		if seen.has(p):
			return false
		seen[p] = true
	return true


func _has(errors: PackedStringArray, fragment: String) -> bool:
	for e in errors:
		if e.contains(fragment):
			return true
	return false


func _map_with(coords: Array) -> MapData:
	var map := MapData.new()
	map.generate_empty(8, 6)
	map.river_path = _pts(coords)
	RiverPath.mark_water(map, SimulationTuning.new())
	return map


func test_hex_line() -> void:
	assert_equal(HexMath.hex_distance(Vector2i(3, 0), Vector2i(5, 1)), 3, "Hex distance of two tiles")
	assert_equal(HexMath.hex_distance(Vector2i(2, 2), Vector2i(2, 2)), 0, "Distance to itself is 0")
	var line := HexMath.hex_line(Vector2i(3, 0), Vector2i(5, 1))
	assert_equal(line.size(), 4, "Line length is distance + 1")
	assert_equal(line[0], Vector2i(3, 0), "Line starts at a")
	assert_equal(line[line.size() - 1], Vector2i(5, 1), "Line ends at b")
	assert_equal(_adjacent_chain(line), true, "Every tile of a line neighbors the previous one")
	assert_equal(HexMath.hex_line(Vector2i(1, 1), Vector2i(1, 1)).size(), 1, "A line from a tile to itself has one tile")

	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var all_ok := true
	for i in 200:
		var a := Vector2i(rng.randi_range(-10, 10), rng.randi_range(0, 15))
		var b := Vector2i(rng.randi_range(-10, 10), rng.randi_range(0, 15))
		var l := HexMath.hex_line(a, b)
		if l.size() != HexMath.hex_distance(a, b) + 1 or not _adjacent_chain(l) or l[0] != a or l[l.size() - 1] != b:
			all_ok = false
	assert_equal(all_ok, true, "200 random lines are gap-free and connect their endpoints")


func test_build_path() -> void:
	var straight := RiverPath.build_path(_pts([Vector2i(3, 0), Vector2i(3, 1), Vector2i(2, 2)]))
	assert_equal(straight.size(), 3, "Neighboring points stay as they are")

	var gap := RiverPath.build_path(_pts([Vector2i(3, 0), Vector2i(5, 1)]))
	assert_equal(gap.size(), 4, "A gap between two points is filled with tiles")
	assert_equal(_adjacent_chain(gap), true, "The filled path is gap-free")

	var hairpin := RiverPath.build_path(_pts([Vector2i(3, 0), Vector2i(5, 0), Vector2i(3, 0), Vector2i(2, 1)]))
	assert_equal(_unique(hairpin), true, "A loop is cut out of the path")
	assert_equal(_adjacent_chain(hairpin), true, "The path is still gap-free after cutting a loop")
	assert_equal(hairpin[0], Vector2i(3, 0), "The source stays the first tile")
	assert_equal(hairpin[hairpin.size() - 1], Vector2i(2, 1), "The mouth stays the last tile")
	assert_equal(hairpin.size(), 2, "Only the two tiles without the loop remain")

	assert_equal(RiverPath.build_path(_pts([])).size(), 0, "No points give an empty path")


func test_validator() -> void:
	var good := [Vector2i(3, 0), Vector2i(3, 1), Vector2i(2, 2), Vector2i(2, 3), Vector2i(1, 4), Vector2i(1, 5)]
	var good_errors := RiverPath.validate(_map_with(good))
	assert_equal(good_errors.size(), 0, "A correct path has no errors " + (good_errors[0] if good_errors.size() > 0 else ""))

	var gap := [Vector2i(3, 0), Vector2i(3, 1), Vector2i(2, 3), Vector2i(1, 4), Vector2i(1, 5)]
	assert_equal(_has(RiverPath.validate(_map_with(gap)), "Lücke"), true, "A gap in the path is detected")

	var duplicate := [Vector2i(3, 0), Vector2i(3, 1), Vector2i(3, 0), Vector2i(3, 1), Vector2i(2, 2), Vector2i(2, 3), Vector2i(1, 4), Vector2i(1, 5)]
	assert_equal(_has(RiverPath.validate(_map_with(duplicate)), "doppelt"), true, "A tile used twice is detected")

	var no_source := [Vector2i(3, 1), Vector2i(2, 2), Vector2i(2, 3), Vector2i(1, 4), Vector2i(1, 5)]
	assert_equal(_has(RiverPath.validate(_map_with(no_source)), "Quelle"), true, "A source not in the first row is detected")

	var no_mouth := [Vector2i(3, 0), Vector2i(3, 1), Vector2i(2, 2), Vector2i(2, 3), Vector2i(1, 4)]
	assert_equal(_has(RiverPath.validate(_map_with(no_mouth)), "Mündung"), true, "A mouth not in the last row is detected")

	var extra := _map_with(good)
	extra.get_tile(6, 3).water_state = Enums.WaterState.RIVER_ACTIVE
	assert_equal(_has(RiverPath.validate(extra), "widersprechen"), true, "Water outside the path is detected")

	var missing := _map_with(good)
	missing.get_tile(2, 2).water_state = Enums.WaterState.NONE
	assert_equal(_has(RiverPath.validate(missing), "widersprechen"), true, "A path tile without water is detected")


func test_generated_rivers() -> void:
	var sim := SimulationSettings.new()
	var tuning := SimulationTuning.new()
	var all_valid := true
	var first_error := ""
	for seed_value in [1, 2, 3, 42, 99, 12345]:
		for amplitude in [0.0, 3.0, 6.0]:
			var gen := MapGenerationSettings.new()
			gen.seed_value = seed_value
			gen.river_amplitude = amplitude
			var errors := RiverPath.validate(MapGenerator.generate(gen, sim, tuning))
			if errors.size() > 0:
				all_valid = false
				if first_error.is_empty():
					first_error = "(seed %d, amplitude %.1f: %s)" % [seed_value, amplitude, errors[0]]
	assert_equal(all_valid, true, "Start rivers are valid for many seeds and amplitudes " + first_error)

	var gen := MapGenerationSettings.new()
	gen.seed_value = 7
	var a := MapGenerator.generate(gen, sim, tuning)
	var b := MapGenerator.generate(gen, sim, tuning)
	assert_equal(a.river_path == b.river_path, true, "Same seed gives the same path")

	gen.river_amplitude = 0.0
	var straight := MapGenerator.generate(gen, sim, tuning)
	gen.river_amplitude = 6.0
	var curvy := MapGenerator.generate(gen, sim, tuning)
	assert_equal(curvy.river_path.size() > straight.river_path.size(), true, "A stronger meander makes a longer river")

func test_replace_tile() -> void:
	var base := _pts([Vector2i(3, 0), Vector2i(3, 1), Vector2i(2, 2), Vector2i(2, 3), Vector2i(1, 4), Vector2i(1, 5)])
	var map := _map_with(base)

	# Ausbuchtung: das Tile rechts neben (3,1) ersetzt es, zwei Lücken werden gefüllt
	var bulged := RiverPath.replace_tile(map, map.river_path, 1, Vector2i(4, 1))
	assert_equal(bulged.size(), 8, "A bulge to the side lengthens the path by two tiles")
	assert_equal(bulged.has(Vector2i(4, 1)), true, "The new tile is part of the path")
	assert_equal(bulged.has(Vector2i(3, 1)), false, "The replaced tile is freed")
	assert_equal(RiverPath.is_simple_chain(map, bulged), true, "The new path is gap-free and unique")
	assert_equal(bulged[0], Vector2i(3, 0), "The source stays the first tile")
	assert_equal(bulged[bulged.size() - 1], Vector2i(1, 5), "The mouth stays the last tile")

	# Quelle und Mündung sind fest
	assert_equal(RiverPath.replace_tile(map, map.river_path, 0, Vector2i(4, 0)).is_empty(), true, "The source cannot be replaced")
	assert_equal(RiverPath.replace_tile(map, map.river_path, 5, Vector2i(2, 5)).is_empty(), true, "The mouth cannot be replaced")

	# ungültige Kandidaten
	assert_equal(RiverPath.replace_tile(map, map.river_path, 1, Vector2i(2, 2)).is_empty(), true, "A tile that is already in the path is rejected")
	assert_equal(RiverPath.replace_tile(map, map.river_path, 1, Vector2i(6, 3)).is_empty(), true, "A tile that does not touch the replaced one is rejected")

	# Kurve: das gegenüberliegende Eck des Rhombus, keine Lücken, Länge bleibt gleich
	var bend := _map_with([Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(4, 1), Vector2i(3, 2), Vector2i(3, 3), Vector2i(2, 4), Vector2i(2, 5)])
	var flipped := RiverPath.replace_tile(bend, bend.river_path, 2, Vector2i(3, 1))
	assert_equal(flipped.size(), 8, "Flipping a corner keeps the length")
	assert_equal(flipped.has(Vector2i(3, 1)), true, "The opposite corner is now water")
	assert_equal(flipped.has(Vector2i(4, 0)), false, "The old corner is freed")

	# genau hinter dem Tile (kollinear) gibt es keinen Anschluss
	var line := _map_with([Vector2i(3, 0), Vector2i(3, 1), Vector2i(4, 1), Vector2i(4, 2), Vector2i(3, 3), Vector2i(3, 4), Vector2i(2, 5)])
	assert_equal(RiverPath.replace_tile(line, line.river_path, 1, Vector2i(3, 2)).is_empty(), true, "A tile straight ahead cannot be connected")
