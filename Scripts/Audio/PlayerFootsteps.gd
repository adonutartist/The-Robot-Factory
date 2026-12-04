extends AudioStreamPlayer2D
class_name PlayerFootsteps

signal step_played

@export_range(4.0, 100.0, 1.0) var step_distance: float = 32.0
@export_range(0.0, 0.2, 0.01) var pitch_variation: float = 0.04

var _distance_since_step: float = 0.0

func update_movement(displacement: Vector2, vertical_ratio: float, walking: bool) -> void:
	if not walking or displacement.length_squared() < 0.0001:
		reset_stride()
		return
		_distance_since_step += Vector2(displacement.x, displacement.y / vertical_ratio).length()
		if _distance_since_step >= step_distance:
			_distance_since_step = fmod(_distance_since_step, step_distance)
			if stream != null:
				pitch_scale = randf_range(1.0 - pitch_variation, 1.0 + pitch_variation)
				play()
				step_played.emit()

func reset_stride() -> void:
	_distance_since_step = 0.0
