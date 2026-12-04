extends Area2D
@export var focus_path: NodePath = NodePath("../Furnitures/Boss")

var _player: Node2D
var _requested: bool = false

func _ready() -> void:
	ShiftManager.phase_changed.connect(_update_appearance)
	_update_appearance()
	body_entered.connect(func(body: Node2D):
		if body.is_in_group(&"player"): _player = body)
	body_exited.connect(func(body: Node2D):
		if body == _player: _player = null)

func _process(delta: float) -> void:
	if _requested or not is_instance_valid(_player): return
	if not ShiftManager.office_arrival_seen or ShiftManager.office_closed or ShiftManager.boss_seen_day == ShiftManager.day: return
	if InputLocks.is_locked() or SceneTransition.is_transitioning or not ShiftManager.campaign_started: return
	_requested = true
	_run.call_deferred()

func _run() -> void:
	await ShiftManager.play_boss_dialogue(get_node_or_null(focus_path) as Node2D)
	_requested = false

func _update_appearance() -> void:
	var boss := get_node_or_null(focus_path) as Sprite2D
	if boss != null:
		var forms := [preload("res://Assets/Room/Fabrica/Boss day 1.png"), preload("res://Assets/Room/Fabrica/Boss day 2.png"), preload("res://Assets/Room/Fabrica/boos day 3.png")]
		boss.texture = forms[clampi(ShiftManager.day - 1, 0, forms.size() - 1)]
		boss.offset.y = (64.0 - boss.texture.get_height()) * 0.5
