extends Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var simulation_manager := SimulationManager

	var main_row := HBoxContainer.new()
	main_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 16)
	add_child(main_row)

	var graph_column := VBoxContainer.new()
	graph_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graph_column.size_flags_stretch_ratio = 2.0
	main_row.add_child(graph_column)

	var lost_area_graph := LineGraph.new()
	lost_area_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lost_area_graph.y_title = "Verlorene Fläche (Tiles)"
	graph_column.add_child(lost_area_graph)

	var water_graph := LineGraph.new()
	water_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	water_graph.y_title = "Wasser im Fluss (Tiles)"
	graph_column.add_child(water_graph)

	var legend := Label.new()
	legend.text = "Senkrechte Linien: orange = Abschnürung, violett = Umleitung, türkis = Hochwasser"
	graph_column.add_child(legend)

	var side_column := VBoxContainer.new()
	side_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_row.add_child(side_column)

	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_column.add_child(info)

	var to_menu_button := Button.new()
	to_menu_button.text = "Zurück zum Hauptmenü"
	to_menu_button.pressed.connect(_on_menu_pressed)
	side_column.add_child(to_menu_button)

	if simulation_manager.has_run() and not simulation_manager.run_finished:
		var to_simulation_button := Button.new()
		to_simulation_button.text = "Zurück zur Simulation"
		to_simulation_button.pressed.connect(_on_back_to_simulation_pressed)
		side_column.add_child(to_simulation_button)

	if not simulation_manager.has_run():
		info.text = "Keine Simulation vorhanden."
		return
	_fill(lost_area_graph, water_graph, info)


func _fill(lost_area_graph: LineGraph, water_graph: LineGraph, info: Label) -> void:
	var simulation_manager := SimulationManager
	var changer := simulation_manager.changer
	var stats := changer.stats
	var ticks_per_year := float(simulation_manager.simulation_tuning.ticks_per_year)

	var years := PackedFloat32Array()
	var lost_area_values := PackedFloat32Array()
	var water_values := PackedFloat32Array()
	for sample_index in stats.sample_ticks.size():
		years.append(stats.sample_ticks[sample_index] / ticks_per_year)
		lost_area_values.append(stats.sample_lost[sample_index])
		water_values.append(stats.sample_water[sample_index])

	# aktuellen Stand als letzten Punkt anhängen, ohne die Statistik zu verändern
	var last_sample_index := stats.sample_ticks.size() - 1
	if stats.sample_ticks[last_sample_index] != changer.tick:
		years.append(changer.tick / ticks_per_year)
		lost_area_values.append(stats.lost_area())
		water_values.append(stats.water_now)

	lost_area_graph.set_data(years, lost_area_values)
	water_graph.set_data(years, water_values)
	water_graph.add_markers(_ticks_to_years(stats.cutoff_ticks, ticks_per_year), Color(1.0, 0.6, 0.2, 0.8))
	water_graph.add_markers(_ticks_to_years(stats.avulsion_ticks, ticks_per_year), Color(0.8, 0.4, 1.0, 0.8))
	water_graph.add_markers(_ticks_to_years(stats.flood_ticks, ticks_per_year), Color(0.5, 0.9, 1.0, 0.4))

	info.text = "Auswertung\n\nGesamtzeit: %.1f Jahre\nErodierte Fläche: %d Tiles\nVerlorene Fläche: %d Tiles\nAusbreitung links: %.1f Tiles\nAusbreitung rechts: %.1f Tiles\nWasser: %d Tiles (Start: %d)\nAbschnürungen: %d\nHochwasser: %d\nUmleitungen: %d\nSeed: %d\n" % [
		simulation_manager.elapsed_years(), stats.eroded_events, stats.lost_area(),
		stats.spread_left(), stats.spread_right(),
		stats.water_now, stats.start_water.size(),
		stats.cutoff_count, stats.flood_count, stats.avulsion_count,
		changer.map.seed]


func _ticks_to_years(ticks: PackedInt32Array, ticks_per_year: float) -> PackedFloat32Array:
	var years := PackedFloat32Array()
	for tick_value in ticks:
		years.append(tick_value / ticks_per_year)
	return years


func _on_menu_pressed() -> void:
	SimulationManager.discard_run()
	ScreenManager.switch_to(SceneRegistry.SceneKey.MAIN_MENU)


func _on_back_to_simulation_pressed() -> void:
	SimulationManager.resume_pending = true
	ScreenManager.switch_to(SceneRegistry.SceneKey.SIMULATION_MAIN)
