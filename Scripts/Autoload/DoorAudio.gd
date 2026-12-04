extends Node
enum DoorType[ROOM_OFFICE, LAB]

@export var room_office_sound: AudioStream
@export var lab_sound: AudioStream
@export_range(-40.0, 6.0, 0.5) var volume_db: float = 0.0

@onready var audio_player: AudioStreamPlayer = $AudioStreamPlayer

func play_door(door_type: DoorType) -> void:
	var sound: AudioStream = lab_sound if door_type == DoorType.LAB else room_office_sound
	if sound == null:
		return
	audio_player.stream = sound
	audio_player.volume_db = volume_db
	audio_player.play()
