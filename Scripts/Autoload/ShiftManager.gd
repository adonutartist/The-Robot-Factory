extends Node
signal stats_changed
signal phase_changed
signal office_state_changed(closed: bool)

enum Phase{READY, WORKING, SESSION_CLOSED, ENDING_DAY, SUMMARY, GAME_OVER}

@export var default_catalog: InspectionCatalog

var models: Array[InspectionModel] = []
var active_zone: String = ""
@export_file("*.json") var campaign_file: String = "res://Data/Campaign/three_days.json"
var daily_rent: int = 20
var reward_per_correct: int = 5
var total_days: int = 4
var final_office_entered: bool = false
var day_income: int = 0
var clock_minute: float = 480.0
var office_closed: bool = false
var campaign_started: bool = false
var _starting_from_menu: bool = false
var boss_seen_day: int = 0
var office_arrival_seen: bool = false
var office_entered_day: int = 0
var home_dialogue_day: int = 0
var discarded_parts: int = 0
var late_robot_pending: bool = false
var late_robot_seen_day: int = 0
var campaign: Dictionary = {}
var floor_robot_decisions: Dictionary = {}
var floor_robot_total: int = 0
var phase: Phase = Phase.READY
var day: int = 1
var money: int = 0
var model_index: int = 0
var accepted_count: int = 0
var rejected_count: int = 0
var current_part: int = 0
var part_answers: Array[int] = [-1, -1, -1]
var part_results: Array[int] = [-1, -1, -1]
var model_resolved: bool = false
var results: Array[Dictionary] = []

@onready var terminal: CanvasLayer = $WorkTerminal
@onready var summary: CanvasLayer = $ShiftSummary
@onready var ending: CanvasLayer = $GameEnding

func _ready() -> void :
	campaign = JSON.parse_string(FileAccess.get_file_as_string(campaign_file))
	daily_rent = int(campaign.get("daily_rent", 20))
	reward_per_correct = int(campaign.get("reward_per_correct", 5))
	total_days = clampi(int(campaign.get("total_days", 4)), 1, 4)
	money = int(campaign.get("starting_money", 0))
	clock_minute = float(campaign.get("start_minute", 480))
	SceneTransition.transition_finished.connect(_on_zone_entered)
	ending.restart_requested.connect(restart_campaign)
	terminal.part_judged.connect(judge_part)
	terminal.next_model_requested.connect(advance_model)
	if default_catalog != null:
		models = default_catalog.models.duplicate()
		active_zone = default_catalog.zone_name
	terminal.session_finished.connect(finish_session)
	summary.next_shift_requested.connect(begin_next_shift)
	_sync_hud()
	_start_campaign.call_deferred()

func can_start_session() -> bool:
	return day < 4 and phase == Phase.READY and campaign_started and not office_closed and not SceneTransition.is_transitioning and not InputLocks.is_locked()

func can_leave_office() -> bool:
	return office_closed or phase == Phase.SESSION_CLOSED

func _on_zone_entered(scene_path: String) -> void :
	if scene_path == "res://Scenes/LastDayintheoffice.tscn":
		final_office_entered = true
		office_entered_day = day
	elif scene_path == "res://Scenes/Office.tscn":
		office_entered_day = day
	elif scene_path == "res://Scenes/room.tscn" and office_entered_day == day and can_leave_office():
		home_dialogue_day = day
		await _play_day_dialogue("return_home", "Yo")

func can_rest() -> bool:
	return day < 4 and office_closed and clock_minute >= float(campaign.get("closing_minute", 720)) and phase in [Phase.READY, Phase.SESSION_CLOSED] and campaign_started and not SceneTransition.is_transitioning and not InputLocks.is_locked()

func start_session(catalog: InspectionCatalog = null) -> bool:
	if not can_start_session():
		return false
	var selected_catalog: InspectionCatalog = catalog if catalog != null else default_catalog
	if selected_catalog != null:
		models = selected_catalog.models.duplicate()
		active_zone = selected_catalog.zone_name
	_reset_part_results()
	phase = Phase.WORKING
	_set_player_input(false)
	_present_current_model()
	phase_changed.emit()
	return true

func judge_part(is_good: bool) -> void :
	if phase != Phase.WORKING or office_closed or InputLocks.is_locked() or model_resolved or model_index >= models.size():
		return
	if not is_good: discarded_parts += 1
	var correct: = is_good == models[model_index].is_part_good(current_part)
	if correct:
		money += reward_per_correct
		day_income += reward_per_correct
	FeedbackAudio.play_feedback(correct)
	_sync_hud()
	part_answers[current_part] = int(is_good)
	part_results[current_part] = int(correct)
	var successes: = part_results.count(1)
	var mistakes: = part_results.count(0)
	model_resolved = successes >= 2 or mistakes >= 2
	if model_resolved:
		var passed: = successes >= 2
		results.append({"model": models[model_index].model_name, "zone": active_zone, 
			"accepted": passed, "answers": part_answers.duplicate(), "part_results": part_results.duplicate()})
		if passed: accepted_count += 1
		else: rejected_count += 1
	else:
		current_part += 1
	terminal.show_evaluation(current_part, part_results, successes >= 2, model_resolved)

func advance_model() -> void :
	if phase != Phase.WORKING or not model_resolved: return
	model_index += 1
	_reset_part_results()
	_present_current_model()

func _reset_part_results() -> void :
	current_part = 0
	part_answers.fill(-1)
	part_results.fill(-1)
	model_resolved = false

func finish_session(show_dialogue: bool = true) -> void :
	if phase != Phase.WORKING:
		return
	phase = Phase.SESSION_CLOSED
	terminal.close_terminal()
	_set_player_input(true)
	phase_changed.emit()
	if show_dialogue:
		await _play_day_dialogue("after_work", "Yo")

func rest() -> void :
	if not can_rest():
		return
	var previous_phase: = phase
	phase = Phase.ENDING_DAY
	phase_changed.emit()
	var covered: bool = await SceneTransition.cover_screen()
	if not covered:
		phase = previous_phase
		phase_changed.emit()
		return
	phase = Phase.SUMMARY
	summary.present_summary(day, accepted_count, rejected_count, (maxi(0, floor_robot_total - floor_robot_decisions.size()) if day == 3 else (0 if day == 2 else maxi(0, models.size() - results.size()))), day_income, daily_rent, day >= total_days, money)
	phase_changed.emit()

func begin_next_shift() -> void :
	if phase != Phase.SUMMARY: return
	phase = Phase.ENDING_DAY
	summary.hide()
	money -= daily_rent
	_sync_hud()
	if day >= total_days:
		InputLocks.acquire(&"ending")
		await SceneTransition.reveal_screen()
		var key: = "ending_debt" if money < 0 else "ending_paid"
		await DialogueManager.play_lines(_format_lines(campaign.get(key, [])), "Yo")
		phase = Phase.GAME_OVER
		ending.present_ending(day, money)
		phase_changed.emit()
		return
	day += 1
	model_index = 0
	accepted_count = 0
	rejected_count = 0
	day_income = 0
	discarded_parts = 0
	floor_robot_decisions.clear()
	floor_robot_total = 0
	late_robot_pending = false
	results.clear()
	_reset_part_results()
	clock_minute = float(campaign.get("start_minute", 480))
	office_closed = false
	office_state_changed.emit(false)
	_sync_hud()
	await SceneTransition.reveal_screen()
	phase = Phase.READY
	phase_changed.emit()
	await _play_opening()

func _present_current_model() -> void :
	var model: InspectionModel = models[model_index] if model_index < models.size() else null
	terminal.present_model(model, model_index, models.size(), day)

func _sync_hud() -> void :
	HUD.set_money_text("$ %d" % money)
	HUD.set_time_text("%02d:%02d" % [int(clock_minute) / 60, int(clock_minute) % 60])
	HUD.money_value.modulate = Color("ff9c9c") if money < 0 else Color.WHITE
	stats_changed.emit()

func _set_player_input(enabled: bool) -> void :
	for player in get_tree().get_nodes_in_group(&"player"):
		player.set_movement_enabled(enabled)

func _process(delta: float) -> void :
	if day >= 4 or not campaign_started or office_closed or phase not in [Phase.READY, Phase.WORKING, Phase.SESSION_CLOSED]: return
	if InputLocks.is_locked() or SceneTransition.is_transitioning: return
	var previous: = int(clock_minute)
	clock_minute = minf(float(campaign.get("closing_minute", 720)), clock_minute + delta * float(campaign.get("game_minutes_per_second", 2.0)))
	if int(clock_minute) != previous: _sync_hud()
	if clock_minute >= float(campaign.get("closing_minute", 720)):
		late_robot_pending = day == 1 or (day == 2 and discarded_parts >= 1)
		office_closed = true
		office_state_changed.emit(true)
		_close_office.call_deferred()

func _close_office() -> void :
	if phase == Phase.WORKING: finish_session(false)
	await DialogueManager.play_lines(_format_lines(campaign.get("closing", [])), "Yo")

func _start_campaign() -> void :
	while get_tree().current_scene == null or SceneTransition.is_transitioning:
		await get_tree().process_frame
	if get_tree().current_scene.is_in_group(&"front_end"):
		HUD.hide()
		return
	if campaign_started: return
	HUD.show()
	campaign_started = true
	await _play_opening()

func start_game_from_menu() -> void :
	if campaign_started or _starting_from_menu: return
	_starting_from_menu = true
	var covered: bool = await SceneTransition.cover_screen()
	if not covered:
		_starting_from_menu = false
		return
	var error: = get_tree().change_scene_to_file("res://Scenes/room.tscn")
	if error != OK:
		await SceneTransition.reveal_screen()
		_starting_from_menu = false
		push_error("Failed to open the game: " + error_string(error))
		return
	await get_tree().scene_changed
	InputLocks.release(&"front_end")
	HUD.show()
	await SceneTransition.reveal_screen()
	_starting_from_menu = false
	await _start_campaign()

func _format_lines(lines: Array) -> Array:
	var output: Array = []
	for line in lines:
		output.append(str(line).replace("{day}", str(day)).replace("{money}", str(money)).replace("{debt}", str(maxi( - money, 0))).replace("{rent}", str(daily_rent)).replace("{reward}", str(reward_per_correct)))
	return output

func _play_day_dialogue(key: String, speaker: String, focus: Node2D = null) -> void :
	var days: Array = campaign.get("days", [])
	if day <= days.size():
		await DialogueManager.play_lines(_format_lines(days[day - 1].get(key, [])), speaker, focus)

func _play_opening() -> void :
	daily_rent = int(campaign.get("final_day_rent", 6666)) if day == 4 else int(campaign.get("daily_rent", 20))
	await $RentNotice.play_notice(day, daily_rent, str(campaign.get("rent_announcement", "RENT FOR TODAY")))
	var player: = get_tree().get_first_node_in_group(&"player") as Node2D
	await _play_day_dialogue("opening_debt" if money < 0 else "opening", "Yo", player if day == 4 else null)

func play_boss_dialogue(focus: Node2D = null) -> void :
	if office_closed or boss_seen_day == day or InputLocks.is_locked(): return
	boss_seen_day = day
	await _play_day_dialogue("boss", "Boss", focus)

func restart_campaign() -> void :
	if phase != Phase.GAME_OVER: return
	ending.hide()
	InputLocks.release(&"ending")
	day = 1
	final_office_entered = false
	daily_rent = int(campaign.get("daily_rent", 20))
	money = int(campaign.get("starting_money", 0))
	day_income = 0
	discarded_parts = 0
	floor_robot_decisions.clear()
	floor_robot_total = 0
	late_robot_pending = false
	model_index = 0
	accepted_count = 0
	rejected_count = 0
	results.clear()
	_reset_part_results()
	clock_minute = float(campaign.get("start_minute", 480))
	office_closed = false
	boss_seen_day = 0
	office_arrival_seen = false
	office_entered_day = 0
	home_dialogue_day = 0
	late_robot_seen_day = 0
	campaign_started = false
	phase = Phase.READY
	office_state_changed.emit(false)
	_sync_hud()
	get_tree().change_scene_to_file("res://Scenes/room.tscn")
	await get_tree().scene_changed
	await _start_campaign()

func play_late_robot(focus: Node2D) -> void :
	if not office_closed or not late_robot_pending or late_robot_seen_day == day or InputLocks.is_locked(): return
	late_robot_seen_day = day
	var lines: Array = campaign.get("day_2_late_robot_dialogue", []) if day == 2 else campaign.get("day_1_late_robot_dialogue", campaign.get("late_robot_dialogue", []))
	await DialogueManager.play_lines(_format_lines(lines), "Robot", focus)

func start_line_session() -> bool:
	if day != 2 or not can_start_session(): return false
	active_zone = "Assembly 2"
	phase = Phase.WORKING
	_set_player_input(false)
	phase_changed.emit()
	return true

func judge_line_model(accepted: bool, moving: bool) -> bool:
	if day != 2 or phase != Phase.WORKING or office_closed or InputLocks.is_locked() or SceneTransition.is_transitioning: return false
	var correct: = accepted == not moving
	if correct:
		money += reward_per_correct
		day_income += reward_per_correct
	if accepted: accepted_count += 1
	else:
		rejected_count += 1
		discarded_parts += 1
	results.append({"model": "Model %03d" % (model_index + 1), "zone": active_zone, "accepted": accepted, "moving": moving, "correct": correct})
	model_index += 1
	FeedbackAudio.play_feedback(correct)
	_sync_hud()
	return true

func register_floor_robots(count: int) -> void :
	if day == 3: floor_robot_total = count

func judge_floor_robot(robot_id: String, accepted: bool) -> bool:
	if day != 3 or not campaign_started or office_closed or phase not in [Phase.READY, Phase.WORKING]: return false
	if InputLocks.is_locked() or SceneTransition.is_transitioning or floor_robot_decisions.has(robot_id) or robot_id.is_empty(): return false
	if floor_robot_total <= 0 or floor_robot_decisions.size() >= floor_robot_total: return false
	active_zone = "Assembly 3"
	phase = Phase.WORKING
	floor_robot_decisions[robot_id] = 1 if accepted else 0
	if accepted: accepted_count += 1
	else:
		rejected_count += 1
		discarded_parts += 1

	money += reward_per_correct
	day_income += reward_per_correct
	model_index += 1
	results.append({"model": robot_id, "zone": active_zone, "accepted": accepted})
	FeedbackAudio.play_feedback(true)
	_sync_hud()
	phase_changed.emit()
	if floor_robot_decisions.size() == floor_robot_total: finish_session(false)
	return true

func complete_finale() -> void :
	if day != 4 or phase == Phase.GAME_OVER: return
	phase = Phase.GAME_OVER
	InputLocks.acquire(&"ending")
	ending.present_finale()
	phase_changed.emit()
