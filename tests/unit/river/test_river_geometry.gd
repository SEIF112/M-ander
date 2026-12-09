extends TestBase
class_name TestRiverGeometry

func _init():
	_name = "River geometry"

func _near(a: float, b: float, eps := 0.0001) -> bool:
	return absf(a - b) < eps

func _max_abs(values: PackedFloat64Array) -> float:
	var best := 0.0
	for v in values:
		best = maxf(best, absf(v))
	return best

func _mirror_pos(p: Vector2i) -> Vector2i:
	return Vector2i(-p.x - p.y, p.y)

func _mirror(path: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for p in path:
		result.append(_mirror_pos(p))
	return result

func run() -> void:
	test_curvature()
	test_smoothing()
	test_weights()
	test_bend()
	test_straight_river()


func test_curvature() -> void:
	var line := PackedVector2Array()
	for i in 10:
		line.append(Vector2(0.0, i))
	assert_equal(_max_abs(RiverGeometry.curvature(line, 2)) < 0.0001, true, "A straight line has no curvature")

	var circle := PackedVector2Array()
	for i in 20:
		circle.append(Vector2(cos(0.2 * i), sin(0.2 * i)) * 10.0)
	var k := RiverGeometry.curvature(circle, 2)
	assert_equal(_near(k[10], sin(0.4), 0.001), true, "Clockwise on screen is a right turn, curvature is the sine of the turning angle")
	assert_equal(_near(k[0], 0.0), true, "The first point has no curvature")
	assert_equal(_near(k[19], 0.0), true, "The last point has no curvature")

	var reversed := PackedVector2Array()
	for i in range(19, -1, -1):
		reversed.append(circle[i])
	assert_equal(_near(RiverGeometry.curvature(reversed, 2)[10], -sin(0.4), 0.001), true, "The opposite direction turns left: negative curvature")

	assert_equal(_near(RiverGeometry.curve_strength(2.0, 0.5), 1.0), true, "Strength clamps at +1")
	assert_equal(_near(RiverGeometry.curve_strength(-2.0, 0.5), -1.0), true, "Strength clamps at -1")
	assert_equal(_near(RiverGeometry.curve_strength(0.25, 0.5), 0.5), true, "Strength scales linearly")
	assert_equal(is_finite(RiverGeometry.curve_strength(1.0, 0.0)), true, "k_ref of 0 does not divide by zero")


func test_smoothing() -> void:
	var zigzag := PackedVector2Array()
	for i in 14:
		zigzag.append(Vector2(0.5 if i % 2 == 1 else 0.0, 0.866 * i))
	assert_equal(_max_abs(RiverGeometry.curvature(zigzag, 1)) > 0.5, true, "Without smoothing the zigzag of a straight river looks like a sharp bend")
	var smoothed := RiverGeometry.smooth(zigzag, 2)
	assert_equal(_max_abs(RiverGeometry.curvature(smoothed, 1)) < 0.001, true, "Smoothing removes the zigzag")
	assert_equal(smoothed.size(), zigzag.size(), "Smoothing keeps the number of points")


func test_weights() -> void:
	assert_equal(_near(RiverGeometry.erosion_weight(-1, 1.0), 2.0), true, "Outer bank erodes double at full curve")
	assert_equal(_near(RiverGeometry.erosion_weight(1, 1.0), 0.0), true, "Inner bank does not erode at full curve")
	assert_equal(_near(RiverGeometry.erosion_weight(-1, 0.0), 1.0), true, "Straight river erodes both banks equally")
	assert_equal(_near(RiverGeometry.erosion_weight(0, 1.0), 1.0), true, "A tile ahead of the river erodes neutrally")
	assert_equal(_near(RiverGeometry.erosion_weight(-1, 0.5) + RiverGeometry.erosion_weight(1, 0.5), 2.0), true, "Total erosion of both banks is preserved")
	assert_equal(_near(RiverGeometry.deposition_weight(1, 1.0), 1.0), true, "Right inner bank deposits")
	assert_equal(_near(RiverGeometry.deposition_weight(-1, 1.0), 0.0), true, "Outer bank does not deposit")
	assert_equal(_near(RiverGeometry.deposition_weight(-1, -1.0), 1.0), true, "Left inner bank deposits")


## Ostwärts, dann südost, südwest und westwärts: eine Rechtskurve von 270 Grad
func _bend_path() -> Array[Vector2i]:
	var path: Array[Vector2i] = [Vector2i(2, 0)]
	var moves: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0)]
	for move: Vector2i in moves:
		for i in 3:
			path.append(path[path.size() - 1] + move)
	return path


func test_bend() -> void:
	var path := _bend_path()
	var shape := RiverGeometry.analyze(path, 2, 2, 0.5)
	var outer := Vector2i(6, 3)   # östlich von path[6] = (5,3), der Fluss fließt dort nach Süden
	var inner := Vector2i(4, 3)   # westlich

	assert_equal(shape.strength_at(6) > 0.5, true, "A right bend has a strongly positive curvature")
	assert_equal(shape.side_of(6, outer), -1, "East of a river running south is its left side")
	assert_equal(shape.side_of(6, inner), 1, "West of a river running south is its right side")
	var w_outer := RiverGeometry.erosion_weight(shape.side_of(6, outer), shape.strength_at(6))
	var w_inner := RiverGeometry.erosion_weight(shape.side_of(6, inner), shape.strength_at(6))
	assert_equal(w_outer > w_inner, true, "The outer bank erodes more than the inner bank")
	assert_equal(_near(w_inner, 0.0), true, "At full curvature the inner bank does not erode")

	var mirrored := RiverGeometry.analyze(_mirror(path), 2, 2, 0.5)
	assert_equal(mirrored.strength_at(6) < -0.5, true, "The mirrored bend turns left: negative curvature")
	assert_equal(mirrored.side_of(6, _mirror_pos(outer)), 1, "Mirrored: the outer bank is now on the right")
	var w_mirrored := RiverGeometry.erosion_weight(mirrored.side_of(6, _mirror_pos(outer)), mirrored.strength_at(6))
	assert_equal(_near(w_mirrored, w_outer), true, "The mirrored outer bank erodes exactly as much")


func test_straight_river() -> void:
	var path: Array[Vector2i] = []
	for i in 12:
		path.append(Vector2i(3 - int(i / 2.0), i))   # südost und südwest im Wechsel
	var shape := RiverGeometry.analyze(path, 2, 2, 0.5)
	assert_equal(_max_abs(shape.strengths) < 0.001, true, "A straight river on the hex grid has no curvature")
