extends CanvasLayer
signal transition_started(scene_path: String)
signal transition_finished(scene_path: String)

@export_range(0.05, 1.0, 0.05) var fade_duration: float = 0.25

var is_transitioning: bool = true

@onready var fade: ColorRect = $Fade

func _ready() -> void:
	_reveal_initial_scene.call_deferred()

func _reveal_initial_scene() -> void:
	await get_tree().process_frame
	_set_player_input(false)
	await _fade_to(0.0)
	_set_player_input(true)
	is_transitioning = false

func travel_to(scene_path: String, door_path: NodePath, sound: DoorAudio.DoorType) -> void:
	if scene_path == "res://Scenes/LastDayintheoffice.tscn" and (ShiftManager.day != 4 or ShiftManager.final_office_entered): return
	var source := get_tree().current_scene
	if source != null and source.scene_file_path == "res://Scenes/Office.tscn" and scene_path == "res://Scenes/room.tscn" and not ShiftManager.can_leave_office: return
	if is_transitioning or InputLocks.is_locked():
		return
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("SceneTransition: invalid destination: " + scene_path)
		return
	var destination := packed.instantiate()
	var door := destination.get_node_or_null(door_path) as Marker2D
	var player := destination.get_node_or_null("Player") as Player
	if door == null or door.get_node_or_null("Spawn") == null or player == null:
		push_error("SceneTransition: destination needs a Player and a door with Spawn: " + scene_path)
		destination.free()
		return
	is_transitioning = true
	_set_player_input(false)
	player.movement_enabled = false
	transition_started.emit(scene_path)
	DoorAudio.play_door(sound)
	await _fade_to(1.0)
	var result := get_tree().change_scene_to_node(destination)
	if result != OK:
		destination.free()
		push_error("SceneTransition: scene change failed: " + error_string(result))
		await _fade_to(0.0)
		_set_player_input(true)
		is_transitioning = false
		return
	await get_tree().scene_changed
	var spawn := door.get_node("Spawn") as Marker2D
	player.global_position = spawn.global_position
	var facing: Vector2 = door.get("arrival_facing")
	player.set_facing(facing)
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera != null:
		camera.reset_smoothing()
	await get_tree().physics_frame
	await _fade_to(0.0)
	_set_player_input(true)
	is_transitioning = false
	transition_finished.emit(scene_path)

func _set_player_input(enabled: bool) -> void:
	for node in get_tree().get_nodes_in_group(&"player"):
		if node is Player:
			node.set_movement_enabled(enabled)

func cover_screen() -> bool:
	if is_transitioning:
		return false
	is_transitioning = true
	_set_player_input(false)
	await _fade_to(1.0)
	return true

func reveal_screen() -> void:
	await _fade_to(0.0)
	_set_player_input(true)
	is_transitioning = false

func _fade_to(alpha: float) -> void:
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(fade, "color:a", alpha, fade_duration)
	await tween.finished
	if is_zero_approx(alpha):
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
