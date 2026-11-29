extends CanvasItem

@export_group("Glitch Timing")
@export var glitch_interval_min: float = 1.5
@export var glitch_interval_max: float = 4.5
@export var glitch_duration_min: float = 0.06
@export var glitch_duration_max: float = 0.16

@export_group("Grid Rows")
@export var center_rows_options: Array[float] = [85.0, 100.0, 120.0]
@export var edge_rows_options: Array[float] = [24.0, 4.0, 10.0]

var _wait_timer: float = 0.0
var _next_glitch_wait: float = 2.0
var _glitch_timer: float = 0.0
var _is_glitching: bool = false

func _ready() -> void:
	_next_glitch_wait = randf_range(glitch_interval_min, glitch_interval_max)

func _process(delta: float) -> void:
	var mat := material as ShaderMaterial
	if mat == null:
		return

	if _is_glitching:
		_glitch_timer -= delta
		if _glitch_timer <= 0.0:
			_is_glitching = false
			mat.set_shader_parameter("glitch_amount", 0.0)
			_next_glitch_wait = randf_range(glitch_interval_min, glitch_interval_max)
	else:
		_wait_timer += delta
		if _wait_timer >= _next_glitch_wait:
			_wait_timer = 0.0
			_is_glitching = true
			_glitch_timer = randf_range(glitch_duration_min, glitch_duration_max)
			# 一瞬かかるグリッチの瞬間だけ密度パターンもランダムに振る
			mat.set_shader_parameter("center_grid_rows", center_rows_options.pick_random())
			mat.set_shader_parameter("edge_grid_rows", edge_rows_options.pick_random())
			mat.set_shader_parameter("glitch_amount", 1.0)
