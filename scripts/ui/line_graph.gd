class_name LineGraph
extends Control

var x_values := PackedFloat32Array()
var y_values := PackedFloat32Array()
var x_title := "Zeit (Jahre)"
var y_title := "Verlorene Fläche (Tiles)"

var _marker_sets: Array[Dictionary] = []


func _ready() -> void:
	resized.connect(queue_redraw)


func set_data(new_x_values: PackedFloat32Array, new_y_values: PackedFloat32Array) -> void:
	x_values = new_x_values
	y_values = new_y_values
	queue_redraw()


## Senkrechte Linien an den angegebenen x-Werten (z.B. Zeitpunkte von Ereignissen)
func add_markers(x_positions: PackedFloat32Array, color: Color) -> void:
	_marker_sets.append({"x_positions": x_positions, "color": color})
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var font_size := get_theme_default_font_size()
	var plot := Rect2(Vector2(64, 28), size - Vector2(84, 76))
	if plot.size.x <= 10 or plot.size.y <= 10:
		return

	draw_rect(plot, Color(0.13, 0.13, 0.13))
	draw_string(font, Vector2(plot.position.x, 18), y_title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, Vector2(plot.position.x, size.y - 8), x_title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)

	var max_x := 0.001
	var max_y := 1.0
	for x_value in x_values:
		max_x = maxf(max_x, x_value)
	for y_value in y_values:
		max_y = maxf(max_y, y_value)

	for grid_index in range(5):
		var fraction := grid_index / 4.0
		var pixel_y := plot.end.y - plot.size.y * fraction
		draw_line(Vector2(plot.position.x, pixel_y), Vector2(plot.end.x, pixel_y), Color(1, 1, 1, 0.12))
		draw_string(font, Vector2(4, pixel_y + 5), "%d" % roundi(max_y * fraction), HORIZONTAL_ALIGNMENT_RIGHT, 52, font_size)
		var pixel_x := plot.position.x + plot.size.x * fraction
		draw_string(font, Vector2(pixel_x - 20, plot.end.y + 20), "%.1f" % (max_x * fraction), HORIZONTAL_ALIGNMENT_CENTER, 40, font_size)

	for marker_set in _marker_sets:
		var marker_positions: PackedFloat32Array = marker_set["x_positions"]
		var marker_color: Color = marker_set["color"]
		for marker_x in marker_positions:
			var marker_pixel_x := plot.position.x + plot.size.x * marker_x / max_x
			draw_line(Vector2(marker_pixel_x, plot.position.y), Vector2(marker_pixel_x, plot.end.y), marker_color, 1.0)

	draw_rect(plot, Color(0.6, 0.6, 0.6), false, 1.0)

	if x_values.size() < 2:
		return
	var points := PackedVector2Array()
	for index in x_values.size():
		points.append(Vector2(
			plot.position.x + plot.size.x * x_values[index] / max_x,
			plot.end.y - plot.size.y * y_values[index] / max_y))
	draw_polyline(points, Color(0.3, 0.7, 1.0), 2.0, true)
