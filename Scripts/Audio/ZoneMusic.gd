extends Node
@export var music: AudioStream
@export_range(-40.0, 0.0, 0.5) var volume_db: float = -14.0
@export_range(0.1, 3.0, 0.1) var fade_duration: float = 0.6

func _ready() -> void:
	MusicManager.play_zone(music, volume_db, fade_duration)
