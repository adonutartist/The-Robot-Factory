extends CanvasLayer
signal dialogue_finished

@export var voice_sound: AudioStream
@export_range(1.0, 100.0) var characters_per_second: float = 35.0
@export var zoom_multiplier: float = 1.35
@export var cinematic_duration: float = 0.3

var active: bool = false
var _lines: Array = []
var _page: int = 0
var _typing: bool = false
var _closing: bool = false
var _entering: bool = false
var _wait: float = 0.0
var _camera: Camera2D
var _camera_zoom: Vector2
var _camera_position: Vector2

@onready var top_bar: ColorRect = $Screen / TopBar
@onready var bottom_bar: ColorRect = $Screen / BottomBar
@onready var bubble: PanelContainer = $Screen / Bubble
@onready var text_label: Label = %Text
@onready var voice: AudioStreamPlayer = $Voice

func _ready() -> void:
	voice.stream = voice_sound if voice_sound != null else GameTones.make_tone(530, 0.045, 690)
	%Continue.pressed.connect(advance)
	bubble.hide()

func play_lines(lines: Array, speaker: String = "Yo", focus: Node2D = null, pan_duration: float = -1.0) -> bool:
	if active or lines.is_empty(): return false
	active = true
	_entering = true
	_closing = false
	_lines = lines.duplicate()
	InputLocks.acquire(&"dialogue")
	var players := get_tree().get_nodes_in_group(&"player")
	_camera = null
	if not players.is_empty():
		_camera = players[0].get_node_or_null("Camera2D") as Camera2D
	var duration := pan_duration if pan_duration > 0 else cinematic_duration
	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(top_bar, "offset_bottom", 24.0, duration)
	tween.tween_property(bottom_bar, "offset_top", -24.0, duration)
	if is_instance_valid(_camera):
		_camera_zoom = _camera.zoom
		_camera_position = _camera.position
		tween.tween_property(_camera, "zoom", _camera_zoom * zoom_multiplier, duration)
		if is_instance_valid(focus):
			tween.tween_property(_camera, "global_position", focus.global_position, duration)
	await tween.finished
	%Speaker.text = speaker
	bubble.show()
	_entering = false
	_show_page(0)
	await dialogue_finished
	return true

func _show_page(index: int) -> void:
	_page = index
	text_label.text = str(_lines[index])
	text_label.visible_characters = 0
	_typing = true
	_wait = 0.0
	%Continue.hide()

func _process(delta: float) -> void:
	if not active or not _typing: return
	_wait -= delta
	if _wait > 0: return
	text_label.visible_characters += 1
	var count := text_label.visible_characters
	if count >= text_label.text.length():
		_typing = false
		%Continue.show()
		return
	var character := text_label.text.substr(count - 1, 1)
	_wait = 1.0 / characters_per_second
	if character in [".", "!", "?"]: _wait += 0.18
	elif character == ",": _wait += 0.08
	elif character.strip_edges() != "" and count % 2 == 0:
		voice.pitch_scale = randf_range(0.9, 1.22)
		voice.play()

func _input(event: InputEvent) -> void:
	if not active: return
	if event.is_action_pressed(&"interact") and not event.is_echo():
		get_viewport().set_input_as_handled()
		advance()
	elif event.is_action(&"interact"):
		get_viewport().set_input_as_handled()
	else:
		for action in [&"left", &"right", &"up", &"down"]:
			if event.is_action(action):
				get_viewport().set_input_as_handled()

func advance() -> void:
	if not active or _entering or _closing: return
	if _typing:
		text_label.visible_characters = -1
		_typing = false
		voice.stop()
		%Continue.show()
	elif _page + 1 < _lines.size():
		_show_page(_page + 1)
	else:
		_closing = true
		_finish.call_deferred()

func _finish() -> void:
	bubble.hide()
	voice.stop()
	var tween := create_tween().set_parallel(true)
	tween.tween_property(top_bar, "offset_bottom", 0.0, cinematic_duration)
	tween.tween_property(bottom_bar, "offset_top", 0.0, cinematic_duration)
	if is_instance_valid(_camera):
		tween.tween_property(_camera, "zoom", _camera_zoom, cinematic_duration)
		tween.tween_property(_camera, "position", _camera_position, cinematic_duration)
	await tween.finished
	active = false
	_closing = false
	InputLocks.release(&"dialogue")
	dialogue_finished.emit()
