extends Node
@export var reward_sound: AudioStream
@export var error_sound: AudioStream

@onready var reward_player: AudioStreamPlayer = $Reward
@onready var error_player: AudioStreamPlayer = $Error

func _ready() -> void:
	reward_player.stream = reward_sound if reward_sound != null else GameTones.make_tone(620, 0.16, 1100)
	error_player.stream = error_sound if error_sound != null else GameTones.make_tone(270, 0.18, 130)

func play_feedback(correct: bool) -> void:
	if correct: reward_player.play()
	else: error_player.play()
