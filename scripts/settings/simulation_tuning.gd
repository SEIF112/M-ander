class_name SimulationTuning
extends Resource

@export_group("Zeit")
@export var ticks_per_year: int = 364
@export var ticks_per_second: float = 6.0   # bei 1x
@export var max_ticks_per_frame: int = 10

@export_group("Fluss")
@export var river_depth: float = 1.0        # bank_balance eines frischen Wassertiles
@export var k_ref: float = 0.3            # Krümmung in Tile-Breiten, ab der der Effekt voll wirkt
@export var jitter: float = 0.2             # Streuung der Erosion (±)
@export var erosion_scale: float = 5000.0
@export var deposition_rate: float = 0.0002
@export var curvature_span: int = 2
@export var smoothing_passes: int = 2     # Glättung der Flussmittellinie
@export var cutoff_min_loop_tiles: int = 8
@export var dead_silt_rate: float = 0.00005 #Verlandung pro tick

# Block "Klima"
@export var vegetation_interval_ticks: int = 7   # Vegetation wird wöchentlich angepasst

@export_group("Klima")
@export var groundwater_range := Vector2(-100.0, 0.0)  # an den Slider im Formular anpassen
@export var groundwater_softening: float = 0.3
@export var groundwater_vegetation_min: float = 0.5   # Potenzial bei trockenstem Grundwasser
@export var vegetation_response: float = 0.05         # Anteil pro Tick, mit dem die Vegetation ihr Ziel erreicht

@export_group("Überflutung")
@export var flood_duration_ticks: int = 28
@export var flood_radius: int = 2
@export var flood_chance_per_year: float = 0.3
@export var flood_channel_cost: float = 1.0
@export var flood_dead_arm_cost: float = 1.5
@export var flood_land_cost: float = 2.0
@export var flood_hardness_cost: float = 4.0
@export var flood_resistance_reference: float = 100.0
@export var flood_min_saving: float = 4.0
