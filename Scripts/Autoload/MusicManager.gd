extends Node
var _active_player: AudioStreamPlayer
var _current_stream: AudioStream
var _fade: Tween

@onready var players: Array[AudioStreamPlayer] = [$MusicA, $MusicB]

func _ready() -> void:
	for player in players:
		player.finished.connect(_on_track_finished.bind(player))

func play_zone(music: AudioStream, volume_db: float = -14.0, duration: float = 0.6) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	if music != null and music == _current_stream and _active_player.playing:
		_fade_players(_active_player, volume_db, duration)
		return
	_current_stream = music
	if music == null:
		_active_player = null
		_fade_players(null, volume_db, duration)
		return
	var incoming: AudioStreamPlayer = players[1] if _active_player == players[0] else players[0]
	incoming.stop()
	incoming.stream = music
	incoming.volume_linear = 0.0
	incoming.play()
	_active_player = incoming
	_fade_players(incoming, volume_db, duration)

func _fade_players(incoming: AudioStreamPlayer, volume_db: float, duration: float) -> void:
	_fade = create_tween().set_parallel(true)
	for player in players:
		var target_volume := db_to_linear(volume_db) if player == incoming else 0.0
		_fade.tween_property(player, "volume_linear", target_volume, duration)
	_fade.chain().tween_callback(_stop_inactive_players)

func _stop_inactive_players() -> void:
	for player in players:
		if player != _active_player:
			player.stop()
			player.stream = null

func _on_track_finished(player: AudioStreamPlayer) -> void:
	if player == _active_player and _current_stream != null:
		player.play()
