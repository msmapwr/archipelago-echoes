extends Control

signal menu_requested

const Guidance = preload("res://scripts/core/mission_guidance.gd")
var unit_library: PanelContainer
var _library_paused_world := false
var contact_icon: Control
var library_shade: ColorRect
var fire_control_actions: HBoxContainer
var assign_target_button: Button
var clear_target_button: Button

@onready var terminal: Control = $ScreenContainer/ScreenViewport/Terminal
@onready var radar: Control = terminal.get_node("Content/RadarFrame/Radar")
@onready var details: VBoxContainer = terminal.get_node("Content/DetailsFrame/DetailsScroll/Details")
@onready var mode_status: Label = terminal.get_node("Header/ModeStatus")
@onready var mission_status: Label = details.get_node("MissionStatus")
@onready var contact_status: Label = details.get_node("ContactStatus")
@onready var contact_details: Label = details.get_node("ContactDetails")
@onready var selection_details: Label = details.get_node("SelectionDetails")
@onready var gun_status: Label = details.get_node("GunStatus")
@onready var ship_controls: VBoxContainer = details.get_node("ShipControls")
@onready var ship_details: Label = ship_controls.get_node("ShipDetails")
@onready var navigation_status: Label = ship_controls.get_node("NavigationStatus")
@onready var flight_controls: VBoxContainer = details.get_node("FlightControls")
@onready var flight_details: Label = flight_controls.get_node("FlightDetails")
@onready var debrief: VBoxContainer = details.get_node("Debrief")
@onready var debrief_details: Label = debrief.get_node("DebriefDetails")
@onready var action_status: Label = details.get_node("ActionStatus")
@onready var event_details: Label = details.get_node("EventDetails")
@onready var pause_status: Button = terminal.get_node("Footer/PauseStatus")
@onready var time_scale_button: Button = terminal.get_node("Footer/TimeScale")
@onready var time_status: Label = terminal.get_node("Footer/TimeStatus")
@onready var radar_range_button: Button = terminal.get_node("Footer/RadarRange")

var _feedback_message: String = ""
var _feedback_until_msec: int = 0

var selected_contact_id: String = ""
var aim_mode_button: Button
var lock_button: Button
var aim_controls: HBoxContainer
var ammunition_selector: OptionButton
var gun_group_selector: OptionButton
var correction_controls: HBoxContainer
var _next_auto_scan_seconds: float = 30.0
var _displayed_second: int = -1
var objective_title: Label
var objective_hint: Label
var archive: Control
var _archive_paused_world: bool = false
var guidance: Dictionary = {}
const Formation = preload("res://scripts/core/air_formation.gd")
var service_row := HBoxContainer.new()
var air_toggle := CheckBox.new()
var wing_orders := HBoxContainer.new()
var cover_button := Button.new()
var recall_button := Button.new()
var priority_button := Button.new()
var scout_button := Button.new()
var sortie_configuration: VBoxContainer
var sortie_details: Label
var standby_checkbox: CheckBox
var standby_button: Button
var cancel_return_button: Button
var ship_route_append: CheckBox
var trim_ship_route_button: Button
var ship_route_button: Button
var cancel_ship_route_button: Button
var ship_route_status: Label
const REPAIR_LABELS := {"hull":"舰体/炮组", "fire":"灭火", "flood":"堵漏", "engine":"动力"}
var repair_selector: OptionButton
var under_keel: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_theme()
	_build_guidance_ui()
	_build_sortie_ui()
	_build_unit_library()
	_build_fire_control_ui()
	_build_navigation_readout()
	_connect_buttons()
	radar.contact_selected.connect(_on_contact_selected)
	radar.contact_deselected.connect(_on_contact_deselected)
	radar.waypoint_requested.connect(func(position_km: Vector2) -> void:
		if radar.flight_navigation: MissionController.set_aircraft_waypoint(position_km)
		elif radar.ship_waypoint_input: MissionController.set_ship_waypoint(position_km, ship_route_append.button_pressed))
	radar.ship_waypoint_append_requested.connect(func(position_km: Vector2) -> void:
		if radar.ship_waypoint_input: MissionController.set_ship_waypoint(position_km, true))
	MissionController.state_changed.connect(_refresh_ui)
	MissionController.feedback_changed.connect(_on_feedback_changed)
	WorldClock.time_advanced.connect(_on_world_time_advanced)
	WorldState.ship_command_changed.connect(_on_ship_command_changed)
	WorldState.navigation_blocked.connect(_on_navigation_blocked)
	EventBus.event_recorded.connect(_on_event_recorded)
	EventBus.mode_changed.connect(_refresh_mode)
	if not DataManager.errors.is_empty() or WorldState.map == null:
		contact_status.text = "系统故障 / DATA ERROR"
		action_status.text = "请检查 Godot 输出中的数据加载错误"
		return
	_next_auto_scan_seconds = WorldClock.elapsed_seconds + 30.0
	MissionController.scan()
	_refresh_ui()
	_on_world_time_advanced(WorldClock.elapsed_seconds)
	_on_event_recorded({})

func _build_fire_control_ui() -> void:
	fire_control_actions = HBoxContainer.new()
	fire_control_actions.name = "FireControlActions"
	fire_control_actions.add_theme_constant_override("separation", 6)
	details.add_child(fire_control_actions)
	details.move_child(fire_control_actions, details.get_node("RadarActions").get_index() + 1)
	assign_target_button = Button.new()
	assign_target_button.text = "② 指派 → 甲板炮"
	assign_target_button.custom_minimum_size.y = 38
	assign_target_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	assign_target_button.pressed.connect(func() -> void: MissionController.assign_fire_control_target(selected_contact_id))
	fire_control_actions.add_child(assign_target_button)
	clear_target_button = Button.new()
	clear_target_button.text = "撤销指派"
	clear_target_button.custom_minimum_size.y = 38
	clear_target_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_target_button.pressed.connect(func() -> void: MissionController.clear_fire_control_target())
	fire_control_actions.add_child(clear_target_button)
	ammunition_selector = OptionButton.new()
	ammunition_selector.name = "Ammunition"
	ammunition_selector.custom_minimum_size.y = 38
	for label in ["AP", "SAP", "HE"]: ammunition_selector.add_item(label)
	ammunition_selector.item_selected.connect(func(index: int) -> void: MissionController.set_ammunition(["ammo.ap", "ammo.sap", "ammo.he"][index]))
	fire_control_actions.add_child(ammunition_selector)
	aim_mode_button = Button.new()
	aim_mode_button.name = "AimMode"
	aim_mode_button.custom_minimum_size.y = 38
	aim_mode_button.pressed.connect(func() -> void: MissionController.set_fire_control_aim_mode("lead" if MissionController.fire_control_aim_mode == "observed" else "observed"))
	aim_controls = HBoxContainer.new()
	aim_controls.name = "AimControls"
	details.add_child(aim_controls)
	details.move_child(aim_controls, fire_control_actions.get_index() + 1)
	aim_mode_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aim_controls.add_child(aim_mode_button)
	lock_button = Button.new()
	lock_button.name = "Lock"
	lock_button.custom_minimum_size.y = 38
	lock_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lock_button.pressed.connect(func() -> void: MissionController.set_fire_control_lock(not MissionController.fire_control_locked))
	aim_controls.add_child(lock_button)
	gun_group_selector = OptionButton.new()
	gun_group_selector.name = "GunGroup"
	gun_group_selector.custom_minimum_size.y = 38
	for group in MissionController.gun_groups(): gun_group_selector.add_item(group.label)
	gun_group_selector.item_selected.connect(func(index: int) -> void: MissionController.select_gun_group(MissionController.gun_groups()[index].mount_id))
	aim_controls.add_child(gun_group_selector)
	aim_controls.move_child(gun_group_selector, 0)
	correction_controls = HBoxContainer.new()
	correction_controls.name = "CorrectionControls"
	details.add_child(correction_controls)
	details.move_child(correction_controls, aim_controls.get_index() + 1)
	for direction in ["left", "right", "short", "long", "reset"]:
		var button := Button.new()
		button.name = direction
		button.text = {"left":"左 50m", "right":"右 50m", "short":"近 50m", "long":"远 50m", "reset":"归零"}[direction]
		button.custom_minimum_size.y = 32
		button.tooltip_text = "校射：按当前己舰至最后观测目标的方向调整下一发；不改变已发射炮弹或装填。"
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(MissionController.adjust_fire_control_correction.bind(direction))
		correction_controls.add_child(button)
	# Keep combat commands visible before the optional full structural preview.
	details.move_child(contact_icon, correction_controls.get_index() + 1)

func _build_navigation_readout() -> void:
	var row := HBoxContainer.new()
	row.name = "ShipRouteControls"
	ship_controls.add_child(row)
	ship_controls.move_child(row, ship_controls.get_node("NavigationStatus").get_index())
	ship_route_button = Button.new()
	ship_route_button.text = "海图航点"
	ship_route_button.toggle_mode = true
	ship_route_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ship_route_button.toggled.connect(func(_enabled: bool) -> void: _refresh_ui(); details.get_parent().set_deferred("scroll_vertical", 0); radar.grab_focus())
	row.add_child(ship_route_button)
	cancel_ship_route_button = Button.new()
	cancel_ship_route_button.text = "撤销 / 停车"
	cancel_ship_route_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_ship_route_button.pressed.connect(func() -> void: MissionController.cancel_ship_waypoint())
	row.add_child(cancel_ship_route_button)
	var edit_row := HBoxContainer.new()
	edit_row.name = "ShipRouteEdit"
	ship_controls.add_child(edit_row)
	ship_controls.move_child(edit_row, row.get_index() + 1)
	ship_route_append = CheckBox.new()
	ship_route_append.text = "追加航点"
	ship_route_append.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit_row.add_child(ship_route_append)
	trim_ship_route_button = Button.new()
	trim_ship_route_button.text = "撤回末点"
	trim_ship_route_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trim_ship_route_button.pressed.connect(func() -> void: MissionController.remove_last_ship_waypoint())
	edit_row.add_child(trim_ship_route_button)
	ship_route_status = Label.new()
	ship_route_status.mouse_filter = Control.MOUSE_FILTER_PASS
	ship_route_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ship_route_status.add_theme_font_size_override("font_size", 16)
	ship_controls.add_child(ship_route_status)
	ship_controls.move_child(ship_route_status, edit_row.get_index() + 1)
	under_keel = Label.new()
	under_keel.mouse_filter = Control.MOUSE_FILTER_PASS
	under_keel.position = Vector2(12, 8)
	under_keel.add_theme_font_size_override("font_size", 15)
	radar.add_child(under_keel)
	terminal.get_node("Header/Brand").add_theme_font_size_override("font_size", 19)
	contact_status.add_theme_font_size_override("font_size", 23)
	for label in [contact_details, selection_details, ship_details, flight_details]: label.add_theme_font_size_override("font_size", 18)
	mission_status.add_theme_color_override("font_color", Color("#738f7b"))
	contact_icon.custom_minimum_size.y = 90

func _build_unit_library() -> void:
	library_shade = ColorRect.new()
	library_shade.color = Color(0, 0.015, 0.008, 0.88)
	library_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	library_shade.hide()
	terminal.add_child(library_shade)
	unit_library = preload("res://scenes/unit_showcase.tscn").instantiate()
	unit_library.hide()
	terminal.add_child(unit_library)
	unit_library.close_requested.connect(close_unit_library)
	var button := Button.new()
	button.text = "图鉴 / F2"
	button.pressed.connect(toggle_unit_library)
	terminal.get_node("Footer").add_child(button)
	contact_icon = preload("res://scripts/ui/unit_icon.gd").new()
	contact_icon.custom_minimum_size = Vector2(150, 150)
	contact_icon.pixels = 140
	contact_icon.hide()
	details.add_child(contact_icon)
	details.move_child(contact_icon, contact_details.get_index() + 1)

func toggle_unit_library() -> void:
	if archive.visible:
		return
	if unit_library.visible:
		close_unit_library()
		return
	_library_paused_world = not get_tree().paused
	if _library_paused_world:
		GameManager.set_paused(true)
	unit_library.show()
	library_shade.show()
	library_shade.move_to_front()
	unit_library.move_to_front()
	terminal.get_node("GlassOverlay").move_to_front()
	unit_library.family_picker.grab_focus()
	DebugLog.write("info", "ui_library_opened", {"owns_pause": _library_paused_world}, true)
	_refresh_ui()

func close_unit_library() -> void:
	unit_library.hide()
	library_shade.hide()
	if _library_paused_world and GameManager.mode not in ["settlement", "campaign_failed"]:
		GameManager.set_paused(false)
	_library_paused_world = false
	DebugLog.write("info", "ui_library_closed", {}, true)
	_refresh_ui()

func _build_guidance_ui() -> void:
	var strip := VBoxContainer.new()
	strip.name = "ObjectiveStrip"
	strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	strip.offset_left = 18
	strip.offset_top = 55
	strip.offset_right = -18
	strip.offset_bottom = 116
	strip.add_theme_constant_override("separation", 3)
	terminal.add_child(strip)
	objective_title = Label.new()
	objective_title.add_theme_font_size_override("font_size", 18)
	objective_title.add_theme_color_override("font_color", Color("#d1e7cc"))
	strip.add_child(objective_title)
	objective_hint = Label.new()
	objective_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_hint.add_theme_font_size_override("font_size", 15)
	objective_hint.add_theme_color_override("font_color", Color("#a2c0a9"))
	strip.add_child(objective_hint)
	archive = Control.new()
	archive.name = "CommandArchive"
	archive.set_script(preload("res://scripts/ui/command_archive.gd"))
	terminal.add_child(archive)
	archive.close_requested.connect(close_archive)
	terminal.get_node("Footer/CommandArchive").pressed.connect(toggle_archive)

func _build_sortie_ui() -> void:
	sortie_configuration = VBoxContainer.new()
	sortie_configuration.name = "SortieConfiguration"
	details.add_child(sortie_configuration)
	details.move_child(sortie_configuration, details.get_node("PhaseActions").get_index())
	sortie_details = Label.new()
	sortie_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sortie_details.add_theme_color_override("font_color", Color("#b9d7bc"))
	sortie_configuration.add_child(sortie_details)
	standby_checkbox = CheckBox.new()
	standby_checkbox.text = "飞机升空后母舰停车待命"
	standby_checkbox.toggled.connect(func(enabled: bool) -> void: MissionController.set_sortie_ship_standby(enabled))
	sortie_configuration.add_child(standby_checkbox)
	air_toggle.toggled.connect(func(enabled: bool) -> void:
		if not MissionController.set_air_exercise(enabled): _refresh_sortie_configuration())
	sortie_configuration.add_child(air_toggle)
	sortie_configuration.add_child(service_row)
	for job: String in Formation.JOB_NAMES:
		var action := Button.new()
		action.name = job
		action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action.pressed.connect(MissionController.request_service.bind(job))
		service_row.add_child(action)
	flight_controls.add_child(wing_orders)
	flight_controls.move_child(wing_orders, 0)
	cover_button.pressed.connect(func() -> void: MissionController.order_cover())
	scout_button.pressed.connect(func() -> void: MissionController.order_wing_recon())
	priority_button.pressed.connect(func() -> void: MissionController.toggle_deck_priority())
	recall_button.text = "召回 W2"
	recall_button.tooltip_text = "立即中止僚机行动并返舰，本架次无法再派遣"
	recall_button.pressed.connect(func() -> void: MissionController.recall_wing())
	for button in [cover_button, scout_button, recall_button, priority_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wing_orders.add_child(button)
	scout_button.text = "僚机侦察 · 9 km"
	var flight_requests := HBoxContainer.new()
	flight_requests.add_theme_constant_override("separation", 6)
	flight_controls.add_child(flight_requests)
	standby_button = Button.new()
	standby_button.text = "请求母舰停车"
	standby_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	standby_button.pressed.connect(func() -> void: MissionController.request_ship_standby())
	flight_requests.add_child(standby_button)
	cancel_return_button = Button.new()
	cancel_return_button.text = "取消返航"
	cancel_return_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_return_button.pressed.connect(func() -> void: MissionController.cancel_return())
	flight_requests.add_child(cancel_return_button)

func guidance_state() -> Dictionary:
	var state := {"mode": GameManager.mode, "identified": GameManager.target_identified, "recovered": GameManager.player_recovered, "settled": GameManager.task_settled, "scans": MissionController.contact_scan_count, "contact_visible": MissionController.contact_visible, "launched": MissionController.sorties_launched > 0, "airborne": MissionController.aircraft_airborne, "switch_seconds": MissionController.switch_seconds_remaining, "ship_afloat": GameManager.ship_afloat, "ship_speed": WorldState.ship_speed_knots, "ship_health": MissionController.ship_health, "tracking": MissionController.enemy_tracking_ship, "contact_distance": MissionController.aircraft_position_km.distance_to(MissionController.contact_navigation_point()), "ship_distance": MissionController.aircraft_position_km.distance_to(WorldState.ship_position_km), "airfield_distance": MissionController.aircraft_position_km.distance_to(MissionController.airfield_position_km), "flight_speed": MissionController.aircraft_speed_knots, "fuel_seconds": MissionController.aircraft_fuel_seconds, "destination": MissionController.aircraft_destination, "death_reason": GameManager.last_death_reason}

	state.fire_control_enabled = true
	state.fire_control_assigned = not MissionController.fire_control_target_id.is_empty()
	state.fire_control_reason = MissionController.ship_gun_block_reason()
	state.fire_control_lead = MissionController.fire_control_aim_mode == "lead"
	state.fire_control_motion_ready = MissionController.fire_control_solution().valid
	state.fire_control_locked = MissionController.fire_control_locked
	state.fire_control_lock_status = MissionController.lock_status
	state.fire_control_ammunition = MissionController.selected_ammunition_id
	state.fire_control_group = MissionController.active_gun_mount().display_name
	state.fire_control_impact = MissionController.last_gun_impact if MissionController.last_gun_impact.get("order_id", "") == MissionController.fire_control_order_id else {}
	state.enemy_alive = MissionController.enemy_alive
	state.contact_maneuver = MissionController.contact_maneuver_status()
	state.navigation_warning = WorldState.navigation_risk().warning
	state.navigation_grounded = WorldState.ship_grounded
	state.navigation_loss = MissionController.ship_loss_cause
	state.air = MissionController.air_report()
	state.bombs = MissionController.aircraft_bombs
	state.repeat_available = MissionController.can_repeat_sortie()
	state.launch_block = MissionController.relaunch_reason()
	state.deck_block = MissionController.deck_block_reason()
	state.support_selected = selected_contact_id == MissionController.SupportContact.ID
	state.support_report = MissionController.support_report()
	state.propulsion_damaged = MissionController.propulsion_damaged
	state.ship_fire = MissionController.ship_fire
	state.ship_flooding = MissionController.ship_flooding
	state.ship_route_remaining = WorldState.ship_route_points.size()
	state.ship_route_active = WorldState.ship_waypoint_active
	state.ship_route_status = WorldState.ship_waypoint_status
	return state

func _process(_delta: float) -> void:
	# Real time keeps the receipt readable at x50 and expires it while paused.
	if not _feedback_message.is_empty() and Time.get_ticks_msec() >= _feedback_until_msec:
		_feedback_message = ""
		_refresh_guidance()

func _refresh_guidance() -> void:
	guidance = Guidance.project(guidance_state())
	objective_title.text = "当前目标 / " + guidance.title
	objective_hint.text = guidance.next
	if not guidance.warning.is_empty():
		objective_hint.text = guidance.warning
	if guidance.warning.is_empty() and GameManager.mode not in ["campaign_failed", "settlement"] and Time.get_ticks_msec() < _feedback_until_msec:
		objective_hint.text = "操作回执 / " + _feedback_message
		objective_hint.add_theme_color_override("font_color", Color("#ffe0a0"))
	objective_hint.tooltip_text = objective_hint.text + "\n" + guidance.next + "\n" + guidance.fire_control_hint
	objective_hint.add_theme_font_size_override("font_size", 17)
	objective_hint.add_theme_color_override("font_color", Color("#e8b968") if not guidance.warning.is_empty() or Time.get_ticks_msec() < _feedback_until_msec else Color("#a2c0a9"))

func toggle_archive() -> void:
	if unit_library != null and unit_library.visible:
		return
	if archive.visible:
		close_archive()
		return
	var paused_before := get_tree().paused
	var fire_control_reason_before := MissionController.ship_gun_block_reason()
	_archive_paused_world = not paused_before
	if _archive_paused_world:
		GameManager.set_paused(true)
	_refresh_guidance()
	archive.present(_archive_briefing(), _archive_progress(), _archive_history(), paused_before, GameManager.mode in ["settlement", "campaign_failed"], _archive_fire_control(fire_control_reason_before))
	DebugLog.write("info", "ui_archive_opened", {"paused_before": paused_before, "fire_control_reason_before": fire_control_reason_before}, true)
	_refresh_ui()

func close_archive(resume_owned_pause: bool = true) -> void:
	archive.hide()
	if resume_owned_pause and _archive_paused_world and GameManager.mode not in ["settlement", "campaign_failed"]:
		GameManager.set_paused(false)
	_archive_paused_world = false
	DebugLog.write("info", "ui_archive_closed", {"resume_owned_pause": resume_owned_pause}, true)
	terminal.get_node("Footer/CommandArchive").grab_focus()
	_refresh_ui()

func _archive_briefing() -> String:
	var task: TaskDefinition = DataManager.definitions.get(GameManager.current_task_id) as TaskDefinition
	if task == null:
		return "命令数据不可用。关闭档案后可返回主菜单重新开始。"
	var ship: GameDefinition = DataManager.definitions.get(task.ship_id)
	var aircraft: GameDefinition = DataManager.definitions.get(task.aircraft_id)
	return "%s\n%s\n\n%s\n\n目标 / %s\n舰船 / %s\n飞机 / %s\n\n%s" % [task.command_source, task.display_name, task.briefing, task.objective, ship.display_name if ship != null else "资料缺失", aircraft.display_name if aircraft != null else "资料缺失", task.operational_notes]

func _archive_progress() -> String:
	var lines: PackedStringArray = ["当前阶段 / " + guidance.title, guidance.next, ""]
	var names := ["取得雷达观测", "确认指定接触", "飞机实际升空", "指挥官安全回收", "提交任务报告"]
	for index in range(names.size()):
		lines.append("%s  %s" % ["[已完成]" if guidance.milestones[index] else "[待完成]", names[index]])
	lines.append("\n舰体 %.0f%% · 舰炮总余弹 %d · 出击 %d 次\n回收地点 / %s\n模拟耗时 / %s · 海域种子 / %d" % [MissionController.ship_health, MissionController.total_ship_ammo(), MissionController.sorties_launched, {"ship": "母舰", "friendly_airfield": "友方机场", "rescue": "救援"}.get(GameManager.recovery_site, "尚未回收"), WorldClock.formatted_time(), WorldState.scenario_seed])
	if not guidance.warning.is_empty():
		lines.append("\n" + guidance.warning)
	var air := MissionController.air_report()
	if air.has("tracks"):
		if air.waves > 0:
			lines.append("累计遭遇 %d 波拦截" % air.waves)
		lines.append("对海命中 %d 次 · 航空伤害 %d" % [air.strike.strikes, air.strike.damage_done])
		lines.append("W2 %s · %s · 余油 %.1f 分 · 编队回传 %d 次" % [air.wing_status, "受损" if air.wing_damaged else "未受损", air.wing_fuel / 60, air.reports])
	if MissionController.aircraft_airborne:
		lines.append("直线回收估算 %.1f 分，燃油剩余 %.1f 分；估算不包含移动回收点与后续操纵。" % [guidance.return_seconds / 60.0, MissionController.aircraft_fuel_seconds / 60.0])
	return "\n".join(lines)

func _archive_history() -> String:
	var lines: PackedStringArray = []
	for event in EventBus.history:
		if event.get("kind", "") == "contact_updated":
			continue
		var seconds := int(event.get("simulation_seconds", 0.0))
		lines.append("T+%02d:%02d  %s" % [floori(float(seconds) / 60.0), seconds % 60, _event_line(event)])
		if lines.size() > 40:
			lines.remove_at(0)
	return "行动记录 / 最近 40 条（重复复测省略）\n\n" + ("尚无记录。" if lines.is_empty() else "\n".join(lines))

func _archive_fire_control(reason_before_open: String) -> String:
	var solution := MissionController.fire_control_solution()
	var lines: PackedStringArray = ["甲板炮 / " + ("未指派" if MissionController.fire_control_target_id.is_empty() else "A1 · " + MissionController.fire_control_order_id), "打开档案前 / " + ("可手动射击" if reason_before_open.is_empty() else reason_before_open), "阅读期间不能射击；关闭后重新验证条件。交战不是本关胜利条件。", ""]
	lines.insert(2, "瞄准 / " + ("运动提前量" if MissionController.fire_control_aim_mode == "lead" else "最后观测"))
	lines.insert(3, _motion_description(solution))
	lines.insert(4, "照射 / " + MissionController.lock_status)
	lines.insert(5, "下一发 / " + DataManager.get_definition(MissionController.selected_ammunition_id).display_name)
	for group in MissionController.gun_groups():
		lines.insert(6, "%s / 余弹 %d · 装填 %.0f 秒 · %s" % [group.label, group.ammo, group.reload_remaining, str(group.ammunition_id).trim_prefix("ammo.").to_upper()])
	var entries: PackedStringArray = []
	for event in EventBus.history:
		var kind: String = event.get("kind", "")
		if kind.begins_with("fire_control_") or kind.begins_with("gun_projectile_") or kind == "ship_gun_rejected" or (kind == "weapon_fired" and event.details.get("weapon_id", "") == "weapon.deck_gun"):
			var seconds := floori(float(event.get("simulation_seconds", 0)))
			entries.append("T+%02d:%02d · %s" % [floori(float(seconds) / 60.0), seconds % 60, _event_line(event)])
			if kind == "weapon_fired" and event.details.get("aim_mode", "") == "lead":
				var aim: Vector2 = event.details.get("aim_position_km", Vector2.ZERO)
				entries[entries.size() - 1] += "\n  解算快照 / %s · 瞄准 (%.3f, %.3f) km" % [_motion_description(event.details.get("solution", {})), aim.x, aim.y]
			if kind == "weapon_fired" and event.details.has("ammunition"):
				entries[entries.size() - 1] += "\n  弹种快照 / %s · 穿甲 %.0f mm" % [event.details.ammunition.label, event.details.ammunition.penetration_mm]
	for index in range(maxi(0, entries.size() - 40), entries.size()): lines.append(entries[index])
	return "\n".join(lines)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_1, KEY_2] and GameManager.mode == "bridge" and not archive.visible and not unit_library.visible:
		var index := 0 if event.keycode == KEY_1 else 1
		var groups := MissionController.gun_groups()
		if index < groups.size(): MissionController.select_gun_group(groups[index].mount_id)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		toggle_unit_library()
		get_viewport().set_input_as_handled()
		return
	if unit_library != null and unit_library.visible:
		if event.is_action_pressed("ui_cancel"):
			close_unit_library()
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause_simulation"):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		toggle_archive()
		get_viewport().set_input_as_handled()
	elif archive != null and archive.visible and (event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev") or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		archive.cycle_focus(event.is_action_pressed("ui_focus_prev") or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_left"))
		get_viewport().set_input_as_handled()
	elif archive != null and archive.visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause_simulation")):
		if event.is_action_pressed("ui_cancel"):
			close_archive()
		get_viewport().set_input_as_handled()

func _connect_buttons() -> void:
	_button("RadarActions/NextSweep").pressed.connect(_on_scan_pressed)
	_button("RadarActions/ToggleEmission").pressed.connect(func() -> void: MissionController.set_radar_emitting(not MissionController.radar_emitting))
	_button("RadarActions/Identify").pressed.connect(func() -> void: MissionController.identify_contact(selected_contact_id if not selected_contact_id.is_empty() else MissionController.CONTACT_ID))
	_button("RadarActions/Fire").pressed.connect(func() -> void: MissionController.fire_ship_gun())
	_button("ShipControls/HeadingControls/TurnPort").pressed.connect(func() -> void: MissionController.command_ship(WorldState.ship_heading_degrees - 15.0, WorldState.ship_speed_knots))
	_button("ShipControls/HeadingControls/TurnStarboard").pressed.connect(func() -> void: MissionController.command_ship(WorldState.ship_heading_degrees + 15.0, WorldState.ship_speed_knots))
	_button("ShipControls/SpeedControls/SlowDown").pressed.connect(func() -> void: MissionController.command_ship(WorldState.ship_heading_degrees, maxf(0.0, WorldState.ship_speed_knots - WorldState.navigation_speed_step())))
	_button("ShipControls/SpeedControls/SpeedUp").pressed.connect(func() -> void: MissionController.command_ship(WorldState.ship_heading_degrees, minf(WorldState.navigation_speed_limit(), WorldState.ship_speed_knots + WorldState.navigation_speed_step())))
	repair_selector = OptionButton.new()
	for caption in ["维修舰体/炮组", "灭火", "堵漏"]: repair_selector.add_item(caption)
	if MissionController.dual_contacts: repair_selector.add_item("修复动力")
	ship_controls.add_child(repair_selector)
	ship_controls.move_child(repair_selector, ship_controls.get_node("DamageControl").get_index())
	_button("ShipControls/DamageControl/Repair").pressed.connect(func() -> void: MissionController.start_damage_control(["hull", "fire", "flood", "engine"][repair_selector.selected]))
	_button("FlightControls/FlightHeadingControls/FlightPort").pressed.connect(func() -> void: MissionController.set_aircraft_heading(MissionController.aircraft_heading_degrees - 15.0))
	_button("FlightControls/FlightHeadingControls/FlightStarboard").pressed.connect(func() -> void: MissionController.set_aircraft_heading(MissionController.aircraft_heading_degrees + 15.0))
	_button("FlightControls/FlightNavControls/NavContact").pressed.connect(func() -> void: MissionController.set_aircraft_destination("contact"))
	_button("FlightControls/FlightNavControls/NavShip").pressed.connect(func() -> void: MissionController.set_aircraft_destination("ship"))
	_button("FlightControls/FlightNavControls/NavAirfield").pressed.connect(func() -> void: MissionController.set_aircraft_destination("airfield"))
	_button("FlightControls/FlightActions/Recon").pressed.connect(func() -> void: MissionController.perform_recon())
	_button("FlightControls/FlightActions/Attack").pressed.connect(func() -> void: MissionController.aircraft_attack())
	_button("PhaseActions/Prepare").pressed.connect(func() -> void: MissionController.prepare_sortie())
	_button("PhaseActions/Launch").pressed.connect(func() -> void: MissionController.launch_sortie())
	_button("PhaseActions/Cancel").pressed.connect(func() -> void: MissionController.cancel_sortie())
	_button("PhaseActions/Return").pressed.connect(func() -> void: MissionController.begin_return())
	_button("PhaseActions/Land").pressed.connect(func() -> void: MissionController.land_aircraft())
	_button("PhaseActions/Settle").pressed.connect(func() -> void: MissionController.complete_mission())
	_button("PhaseActions/Restart").pressed.connect(_on_restart_pressed)
	_button("PhaseActions/MainMenu").pressed.connect(func() -> void: menu_requested.emit())
	pause_status.pressed.connect(_toggle_pause)
	time_scale_button.pressed.connect(_toggle_time_scale)
	radar_range_button.pressed.connect(_toggle_radar_range)

func _toggle_radar_range() -> void:
	radar.set_display_range(12.5 if radar.display_range_km == 25.0 else 25.0)
	_refresh_ui()

func _button(path: String) -> Button:
	return details.get_node(path) as Button

func _apply_theme() -> void:
	var ui_theme := Theme.new()
	var terminal_font := SystemFont.new()
	terminal_font.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Microsoft YaHei"])
	ui_theme.default_font = terminal_font
	ui_theme.default_font_size = 18
	ui_theme.set_color("font_color", "Button", Color("#c3d9c3"))
	ui_theme.set_color("font_hover_color", "Button", Color("#eff9e8"))
	ui_theme.set_color("font_pressed_color", "Button", Color("#07140e"))
	ui_theme.set_color("font_disabled_color", "Button", Color("#6f8474"))
	ui_theme.set_font_size("font_size", "Button", 18)
	ui_theme.set_stylebox("normal", "Button", _button_style(Color("#152720"), Color("#4a6e58")))
	ui_theme.set_stylebox("hover", "Button", _button_style(Color("#28513a"), Color("#a5efb2")))
	ui_theme.set_stylebox("pressed", "Button", _button_style(Color("#8be6a3"), Color("#8be6a3")))
	ui_theme.set_stylebox("disabled", "Button", _button_style(Color("#142119"), Color("#354c3b")))
	ui_theme.set_stylebox("scroll", "VScrollBar", _scroll_style(Color("#15231b")))
	ui_theme.set_stylebox("grabber", "VScrollBar", _scroll_style(Color("#526d58")))
	ui_theme.set_stylebox("grabber_highlight", "VScrollBar", _scroll_style(Color("#8ad59c")))
	ui_theme.set_stylebox("grabber_pressed", "VScrollBar", _scroll_style(Color("#a5efb2")))
	var focus := _button_style(Color.TRANSPARENT, Color("#edc37e"))
	focus.draw_center = false
	ui_theme.set_stylebox("focus", "Button", focus)
	terminal.theme = ui_theme
	for path in ["RadarActions/Fire", "FlightControls/FlightActions/Attack", "PhaseActions/Launch"]:
		var action := _button(path)
		action.add_theme_stylebox_override("normal", _button_style(Color("#382723"), Color("#a66b57")))
		action.add_theme_stylebox_override("hover", _button_style(Color("#694036"), Color("#edb081")))
		action.add_theme_color_override("font_color", Color("#f2d0ac"))
	for path in ["PhaseActions/Prepare", "PhaseActions/Return", "PhaseActions/Settle"]:
		var action := _button(path)
		action.add_theme_stylebox_override("normal", _button_style(Color("#3b3423"), Color("#9b8658")))
		action.add_theme_color_override("font_color", Color("#e5d6ac"))

func _scroll_style(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(2)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	return style

func _button_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	return style

func _unhandled_input(event: InputEvent) -> void:
	if unit_library.visible:
		return
	if archive != null and archive.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		radar.clear_selection()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause_simulation"):
		_toggle_pause()
		get_viewport().set_input_as_handled()

func _toggle_pause() -> void:
	if archive.visible or unit_library.visible or GameManager.mode in ["settlement", "campaign_failed"]:
		return
	GameManager.set_paused(not get_tree().paused)
	_refresh_ui()

func _toggle_time_scale() -> void:
	if archive.visible or unit_library.visible or GameManager.mode in ["settlement", "campaign_failed"]:
		return
	WorldClock.set_time_scale(10.0 if WorldClock.time_scale == 1.0 else 50.0 if WorldClock.time_scale == 10.0 else 1.0)
	_refresh_ui()

func _on_world_time_advanced(total_seconds: float) -> void:
	var second := floori(total_seconds)
	if second != _displayed_second:
		_displayed_second = second
		time_status.text = WorldClock.formatted_time()
	if total_seconds >= _next_auto_scan_seconds:
		_next_auto_scan_seconds = total_seconds + 30.0
		if MissionController.radar_emitting and GameManager.mode != "settlement" and GameManager.mode != "campaign_failed":
			MissionController.scan()

func _on_scan_pressed() -> void:
	if not get_tree().paused:
		MissionController.scan()
		_next_auto_scan_seconds = WorldClock.elapsed_seconds + 30.0

func _on_restart_pressed() -> void:
	_feedback_until_msec = 0
	_feedback_message = ""
	if archive.visible:
		close_archive(false)
	repair_selector.select(0)
	selected_contact_id = ""
	radar.clear_selection()
	MissionController.restart_scenario(MissionController.dual_contacts)
	_next_auto_scan_seconds = 30.0
	_on_event_recorded({})
	_refresh_ui()

func _on_contact_selected(id: String) -> void:
	DebugLog.write("info", "ui_contact_selected", {"contact_id": id}, true)
	selected_contact_id = id
	radar.support_selected = id == MissionController.SupportContact.ID
	_refresh_ui()

func _on_contact_deselected() -> void:
	DebugLog.write("info", "ui_contact_deselected", {}, true)
	selected_contact_id = ""
	_refresh_ui()

func _on_ship_command_changed(_heading: float, _speed: float) -> void:
	navigation_status.text = "暂停中 · 航行命令将在继续后执行" if get_tree().paused else "航行命令已生效"
	_refresh_ui()

func _on_navigation_blocked(_position: Vector2) -> void:
	navigation_status.text = "航路受阻，舰艇已停车 · 请调整航向"
	_refresh_ui()

func _on_feedback_changed(message: String) -> void:
	action_status.text = message
	action_status.tooltip_text = message
	action_status.add_theme_font_size_override("font_size", 19)
	action_status.add_theme_color_override("font_color", Color("#ffe0a0"))
	_feedback_message = message
	_feedback_until_msec = Time.get_ticks_msec() + 10000
	_refresh_guidance()

func _refresh_mode(_previous: String, current: String) -> void:
	var actions := details.get_node("PhaseActions")
	var flying := current in ["cockpit", "returning"]
	if flying and actions.get_index() > flight_controls.get_index():
		details.move_child(actions, flight_controls.get_index())
	elif not flying and actions.get_index() < flight_controls.get_index():
		details.move_child(actions, sortie_configuration.get_index())
	details.get_parent().set_deferred("scroll_vertical", 0)
	_refresh_ui()

func _refresh_ui() -> void:
	if not is_node_ready():
		return
	var mode: String = GameManager.mode
	var mode_labels := {
		"bridge": "CIC / 舰桥",
		"configuration": "FLIGHT DECK / 出击配置",
		"switching": "TRANSFER / 指挥权移交",
		"cockpit": "COCKPIT / 座舱",
		"returning": "RETURN / 返航",
		"recovered": "RECOVERED / 安全回收",
		"settlement": "AFTER ACTION / 任务结算",
		"campaign_failed": "SIGNAL LOST / 战役失败",
	}
	mode_status.text = mode_labels.get(mode, mode)
	_refresh_guidance()
	mission_status.text = "任务 01  /  确认 A1 · 指挥官安全返航"
	if mode == "settlement":
		mission_status.text = "任务完成  /  情报确认 · 指挥官安全回收"
	elif mode == "campaign_failed":
		mission_status.text = "战役结束  /  指挥官失联"
	elif mode == "switching":
		mission_status.text = "指挥权移交 / 剩余 %.1f 秒" % MissionController.switch_seconds_remaining
	_refresh_contact()
	_refresh_ship()
	_refresh_flight()
	_refresh_debrief()
	_refresh_radar()
	_refresh_gun_status()
	_refresh_sortie_configuration()
	ship_controls.visible = mode == "bridge" or mode == "configuration" or mode == "switching"
	contact_status.visible = mode == "bridge"
	contact_details.visible = contact_status.visible
	flight_controls.visible = mode == "cockpit" or mode == "returning"
	debrief.visible = mode == "settlement" or mode == "campaign_failed"
	details.get_node("RadarActions").visible = mode == "bridge"
	selection_details.visible = mode == "bridge"
	gun_status.visible = mode == "bridge"
	var repeat := MissionController.can_repeat_sortie()
	_button("PhaseActions/Prepare").visible = mode == "bridge" and (not GameManager.player_recovered or repeat)
	_button("PhaseActions/Prepare").text = "再次出击" if repeat else "配置出击"
	_button("PhaseActions/Launch").visible = mode == "configuration"
	_button("PhaseActions/Cancel").visible = mode == "configuration" or mode == "switching"
	_button("PhaseActions/Return").visible = mode == "cockpit"
	_button("PhaseActions/Land").visible = mode == "returning"
	_button("PhaseActions/Settle").visible = (mode == "bridge" or mode == "recovered") and GameManager.player_recovered
	var incomplete_recovery := mode == "recovered" and not GameManager.target_identified
	_button("PhaseActions/Restart").visible = mode == "settlement" or mode == "campaign_failed" or incomplete_recovery
	_button("PhaseActions/MainMenu").visible = mode == "settlement" or mode == "campaign_failed" or incomplete_recovery
	_button("RadarActions/NextSweep").disabled = get_tree().paused
	_button("RadarActions/ToggleEmission").disabled = get_tree().paused
	_button("RadarActions/ToggleEmission").text = "雷达静默" if MissionController.radar_emitting else "开启雷达"
	_button("RadarActions/Identify").disabled = get_tree().paused
	_button("RadarActions/Fire").disabled = get_tree().paused or radar.support_selected
	for path in ["PhaseActions/Prepare", "PhaseActions/Launch", "PhaseActions/Cancel", "PhaseActions/Return", "PhaseActions/Land", "FlightControls/FlightActions/Recon", "FlightControls/FlightActions/Attack"]:
		_button(path).disabled = get_tree().paused
	_button("PhaseActions/Launch").disabled = get_tree().paused or not MissionController.relaunch_reason().is_empty()
	_button("PhaseActions/Settle").disabled = get_tree().paused or not GameManager.target_identified
	_button("PhaseActions/Land").disabled = get_tree().paused or not guidance.can_land
	cancel_return_button.disabled = get_tree().paused
	cancel_return_button.visible = mode == "returning"
	standby_button.disabled = not GameManager.ship_afloat or WorldState.ship_speed_knots == 0.0
	var ended := mode in ["settlement", "campaign_failed"]
	pause_status.text = "行动结束 · 保持暂停" if ended else "已暂停 · 点击继续" if get_tree().paused else "运行中 · 空格暂停"
	pause_status.disabled = ended or archive.visible or unit_library.visible
	time_scale_button.disabled = pause_status.disabled
	time_scale_button.text = "时间 ×%.0f" % WorldClock.time_scale
	radar_range_button.text = "量程 %.1f km" % radar.display_range_km
	action_status.text = MissionController.last_message

func _refresh_sortie_configuration() -> void:
	sortie_configuration.visible = GameManager.mode == "configuration" or GameManager.mode == "switching"
	air_toggle.visible = not MissionController.can_repeat_sortie()
	service_row.visible = MissionController.can_repeat_sortie()
	if service_row.visible:
		for action: Button in service_row.get_children():
			var job := str(action.name)
			var reason := MissionController.service_block(job)
			action.text = "%s×%d %ds" % [Formation.JOB_NAMES[job], MissionController.encounter.stock[job], Formation.JOB_SECONDS[job]]
			action.disabled = get_tree().paused or not reason.is_empty()
			action.tooltip_text = reason if not reason.is_empty() else {"fuel":"在舰飞机各补最多 5 分钟燃油", "bomb":"座机补挂一枚对海弹", "repair":"修复在舰飞机并恢复航速"}[job]
	air_toggle.disabled = GameManager.mode != "configuration" or get_tree().paused or GameManager.player_recovered
	air_toggle.set_pressed_no_signal(not MissionController.air_report().is_empty())
	air_toggle.text = "空中演练 [%s] · 僚机 / 拦截 / 甲板周期" % ("开" if air_toggle.button_pressed else "关")
	if MissionController.dual_contacts: air_toggle.text = "空中演练 [%s] · 双机拦截 / 编队回收" % ("开" if air_toggle.button_pressed else "关")
	standby_checkbox.disabled = GameManager.mode != "configuration"
	standby_checkbox.set_pressed_no_signal(MissionController.sortie_ship_standby)
	var task: TaskDefinition = DataManager.definitions.get(GameManager.current_task_id) as TaskDefinition
	var aircraft: AircraftDefinition = DataManager.definitions.get(task.aircraft_id) as AircraftDefinition if task != null else null
	if aircraft == null:
		sortie_details.text = "出击数据不可用；取消配置后检查任务数据。"
		return
	sortie_details.text = "出击配置 / %s\n巡航 %.0f kn · 余油 %.1f 分 · 对海弹 %d\n母舰托管 / %s\n移交期间世界继续运行，停车不免疫敌方攻击。" % [aircraft.display_name, MissionController.aircraft_speed_knots, MissionController.aircraft_fuel_seconds / 60.0, MissionController.aircraft_bombs, "实际升空后停车待命" if MissionController.sortie_ship_standby else "保持当前 %03.0f° / %.0f kn" % [WorldState.ship_heading_degrees, WorldState.ship_speed_knots]]

	if MissionController.can_repeat_sortie():
		var air := MissionController.air_report()
		var status := MissionController.relaunch_reason()
		if status.is_empty(): status = "就绪 · 沿用余油、弹药及损伤"
		if GameManager.mode == "switching": status = "正在移交指挥权，取消可返回配置"
		var patrol := ""
		if air.waves > 0 and MissionController.enemy_alive:
			patrol = " · 敌机约 %ds 后返场" % air.patrol_wait if air.patrol_wait else " · A1 有拦截风险"
		sortie_details.text = "第 %d 架次 · %s%s\n座机 %.1f 分 / 余弹 %d · W2 %s %.1f 分\n%s" % [MissionController.sorties_launched + 1, "受损" if air.damaged else "完好", patrol, MissionController.aircraft_fuel_seconds / 60, MissionController.aircraft_bombs, ("受损" if air.wing_damaged else "低油") + "停飞" if air.wing_state == "landed" and (air.wing_damaged or air.wing_fuel <= 120) else air.wing_status, air.wing_fuel / 60, status]

func _refresh_gun_status() -> void:
	var reason := MissionController.ship_gun_block_reason()
	var mount := MissionController.active_gun_mount()
	var groups := MissionController.gun_groups()
	for index in range(groups.size()):
		if groups[index].mount_id == MissionController.selected_mount_id: gun_group_selector.select(index)
	gun_group_selector.disabled = not GameManager.player_alive or not GameManager.ship_afloat
	gun_group_selector.tooltip_text = "1 / 2 切换炮组。两组共用 A1 指派；切换不刷新装填，解除当前照射。"
	for group in groups: gun_group_selector.tooltip_text += "\n%s：余弹 %d · 装填 %.0f 秒" % [group.label, group.ammo, group.reload_remaining]
	fire_control_actions.visible = GameManager.mode == "bridge"
	ammunition_selector.select(["ammo.ap", "ammo.sap", "ammo.he"].find(MissionController.selected_ammunition_id))
	ammunition_selector.disabled = not GameManager.player_alive or not GameManager.ship_afloat
	ammunition_selector.tooltip_text = "下一发弹种：AP 穿重甲，SAP 中轻甲，HE 薄甲。共享有限炮弹配额，切换不重置装填。"
	aim_mode_button.visible = fire_control_actions.visible
	aim_controls.visible = fire_control_actions.visible
	lock_button.text = "解除照射" if MissionController.fire_control_locked else "锁定照射"
	lock_button.disabled = not MissionController.fire_control_lock_reason().is_empty() and not MissionController.fire_control_locked
	lock_button.tooltip_text = MissionController.lock_status + "\n每 8 秒内复测；炮塔 20°/秒跟踪，不自动射击。"
	correction_controls.visible = fire_control_actions.visible
	for button in correction_controls.get_children():
		button.disabled = MissionController.fire_control_target_id.is_empty() or not GameManager.ship_afloat or not GameManager.player_alive
	aim_mode_button.disabled = not GameManager.ship_afloat or not GameManager.player_alive
	aim_mode_button.text = "瞄准：运动提前量 ↔" if MissionController.fire_control_aim_mode == "lead" else "瞄准：最后观测 ↔"
	if GameManager.target_identified: ammunition_selector.tooltip_text += "\n型号参考装甲：%.0f mm" % MissionController.enemy_armor_mm()
	var solution := MissionController.fire_control_solution()
	aim_mode_button.tooltip_text = _motion_description(solution) + "\n切换不射击、不重置装填；提前量不足时可切回最后观测。"
	var assignment_reason := MissionController.fire_control_assignment_reason(selected_contact_id)
	assign_target_button.disabled = not assignment_reason.is_empty() or not MissionController.fire_control_target_id.is_empty()
	assign_target_button.tooltip_text = assignment_reason if not assignment_reason.is_empty() else "仅建立目标指派；暂停时可排队，不会自动射击"
	clear_target_button.disabled = MissionController.fire_control_target_id.is_empty() or GameManager.mode != "bridge"
	var weapon: WeaponDefinition = DataManager.get_definition(mount.weapon_id) as WeaponDefinition
	var weapon_range := weapon.range_km if weapon != null else 0.0
	gun_status.text = "火控 / %s" % ("可开火 · %.0f km / ±%.0f°" % [weapon_range, mount.half_arc_degrees] if reason.is_empty() else reason)
	gun_status.text = mount.display_name + (" → A1 / " + MissionController.fire_control_order_id if not MissionController.fire_control_target_id.is_empty() else " / 未指派") + " · " + MissionController.selected_ammunition_id.trim_prefix("ammo.").to_upper() + "\n" + gun_status.text
	gun_status.text += "\n" + (MissionController.lock_status + " · " if MissionController.fire_control_locked or MissionController.lock_status.begins_with("失锁") else "") + _motion_description(solution)
	gun_status.text += "\n修正 %.0f m · %s" % [MissionController.fire_control_correction_km.length() * 1000, "炮弹飞行中 / %.1f 秒" % maxf(0, MissionController.projectiles[0].impact_seconds - WorldClock.elapsed_seconds) if not MissionController.projectiles.is_empty() else _impact_description(MissionController.last_gun_impact)]
	gun_status.add_theme_color_override("font_color", Color("#83e8aa") if reason.is_empty() else Color("#e8b968"))
	_button("RadarActions/Fire").text = "甲板炮·" + mount.display_name
	_button("RadarActions/Fire").tooltip_text = "%s %.0f km / 基准 %03d° ±%.0f°\n余弹 %d · %s" % [mount.display_name, weapon_range, MissionController.gun_center_heading_degrees(), mount.half_arc_degrees, MissionController.ship_ammo, "可开火" if reason.is_empty() else reason]
	radar.set_gun_solution(GameManager.mode == "bridge", reason.is_empty(), weapon_range)
	radar.fire_control_assigned = not MissionController.fire_control_target_id.is_empty()
	var prediction := solution.duplicate(true)
	if prediction.valid: prediction.aim_position_km += MissionController.fire_control_correction_km
	radar.set_fire_control_prediction(prediction if radar.fire_control_assigned and GameManager.mode == "bridge" else {})
	radar.set_gun_ballistics(MissionController.projectiles if GameManager.mode == "bridge" else [], MissionController.last_gun_impact if GameManager.mode == "bridge" else {})

func _impact_description(impact: Dictionary) -> String:
	if impact.is_empty(): return "尚无弹着"
	if not impact.get("observed", false): return "弹着结果未观测"
	var error: Vector2 = impact.get("error_km", Vector2.ZERO)
	return "%s / %.0f m · E %.0f / N %.0f" % [{"hit":"命中", "near_miss":"近失弹", "miss":"未命中"}.get(impact.get("result", ""), "弹着"), impact.get("error_meters", 0), error.x * 1000, -error.y * 1000] + (" · %s %.1f" % [impact.armor_outcome, impact.damage] if impact.has("armor_outcome") else "")

func _motion_description(solution: Dictionary) -> String:
	if not solution.get("valid", false):
		return str(solution.get("reason", "运动解算不可用"))
	return "运动 %.1f kn · %s / %.0f 秒 · 提前 %.1f 秒" % [solution.speed_knots, solution.confidence, solution.age_seconds, solution.flight_seconds]

func _refresh_contact() -> void:
	var track := MissionController.support_report()
	radar.support_track = track
	if selected_contact_id == MissionController.SupportContact.ID and track.is_empty():
		selected_contact_id = ""
		radar.support_selected = false
	if selected_contact_id == MissionController.SupportContact.ID and not track.is_empty():
		contact_icon.visible = false
		contact_status.text = "B2 / " + ("友军驱逐舰" if track.confirmed else "驱逐舰 · 待确认" if track.category else "未知回波")
		contact_details.text = "%s · %.0f 秒前 · 距观测点 %.1f km" % ["最近观测" if track.current else "失联 / 旧观测", track.age, WorldState.ship_position_km.distance_to(track.position)]
		selection_details.text = "仅 A1 可指派 · " + ("补给已用" if track.supplied else "缺员时 ≤5 kn，1 km 内补给" if track.confirmed else "复测后确认 B2")
		return
	contact_icon.visible = GameManager.target_identified and selected_contact_id == MissionController.CONTACT_ID
	if contact_icon.visible:
		var contact: ContactDefinition = DataManager.get_definition(MissionController.CONTACT_ID) as ContactDefinition
		var ship: ShipDefinition = DataManager.get_definition(contact.identified_ship_id) as ShipDefinition if contact != null else null
		if ship != null:
			contact_icon.family = ship.visual_family_id
			contact_icon.size_class = ship.size_class
			contact_icon.variant = ship.shape_variant
			contact_icon.queue_redraw()
	if not MissionController.enemy_alive:
		contact_status.text = "A1 / 目标失能"
	elif not MissionController.radar_emitting:
		contact_status.text = "A1 / 静默 · 敌方追踪中" if MissionController.enemy_tracking_ship else "A1 / 雷达静默"
	elif MissionController.contact_visible:
		contact_status.text = "A1 / 已确认" if GameManager.target_identified else "A1 / 未知回波"
	else:
		contact_status.text = "A1 / 信号丢失"
	if MissionController.radar_emitting and MissionController.enemy_tracking_ship:
		contact_status.text += " · 已暴露"
	if MissionController.contact_scan_count == 0:
		contact_details.text = "等待首轮扫描"
	else:
		var seen := floori(MissionController.last_contact_seconds)
		if GameManager.mode == "cockpit" or GameManager.mode == "returning":
			contact_details.text = "方位 %03d°   距离 %.1f km   /   %s" % [roundi(MissionController.last_contact_bearing_degrees), MissionController.last_contact_range_km, "已确认" if GameManager.target_identified else "待确认"]
		else:
			var maneuver := MissionController.contact_maneuver_status()
			contact_details.text = "方位 %03d°   距离 %.1f km\n观测 T+%02d:%02d   /   %s" % [roundi(MissionController.last_contact_bearing_degrees), MissionController.last_contact_range_km, floori(float(seen) / 60.0), seen % 60, maneuver if not maneuver.is_empty() else "稳定" if MissionController.contact_visible else "中断"]
	selection_details.text = "雷达静默 · 开机后可复测接触" if not MissionController.radar_emitting else ("已选择 A1 · 确认身份后可指派甲板炮目标" if selected_contact_id == MissionController.CONTACT_ID else "未选择接触 · 点击雷达回波")

	if MissionController.dual_contacts and selected_contact_id.is_empty() and MissionController.radar_emitting:
		selection_details.text = "点击回波 · A1 任务目标 / B2 独立复测确认"

func _refresh_ship() -> void:
	var risk: Dictionary = WorldState.navigation_risk()
	var route: Dictionary = WorldState.ship_route_solution()
	var can_command := GameManager.mode in ["bridge", "configuration", "switching"] and GameManager.ship_afloat and GameManager.player_alive
	ship_route_button.get_parent().visible = GameManager.mode == "bridge"
	ship_route_status.visible = GameManager.mode == "bridge"
	ship_route_append.get_parent().visible = GameManager.mode == "bridge" and ship_route_button.button_pressed
	ship_route_append.disabled = not can_command or WorldState.ship_grounded
	trim_ship_route_button.disabled = not can_command or not route.active
	ship_route_button.disabled = not can_command or WorldState.ship_grounded
	cancel_ship_route_button.disabled = not can_command or not route.active
	ship_route_status.text = "直线航点 · 当前航速 / 停船默认 10 kn · 到点停车"
	if route.active:
		ship_route_status.text = "余 %d 点 / %.2f km / 约 %.1f 分 · 离舰后继续" % [route.remaining, route.distance_km, route.eta_seconds / 60.0]
	elif route.status == "arrived": ship_route_status.text = "航点已抵达 / 已停车；可另选航点或手动接管"
	elif route.status == "interrupted": ship_route_status.text = "航点中断 / 已停车；检查航路后重新下令"
	if ship_route_button.button_pressed and can_command: ship_route_status.text += "\n右键 / Enter；Shift 追加；最多 8 点"
	var point_lines: PackedStringArray = ["待执行航线（各段需吃水 + 2 m）"]
	for index in range(route.points.size()):
		point_lines.append("WP%d  E %.2f / S %.2f" % [route.reached + index + 1, route.points[index].x, route.points[index].y])
	ship_route_status.tooltip_text = "\n".join(point_lines)
	_button("ShipControls/SpeedControls/SpeedUp").text = "加速 %.0f kn" % WorldState.navigation_speed_step()
	_button("ShipControls/SpeedControls/SlowDown").text = "减速 %.0f kn" % WorldState.navigation_speed_step()
	# Put recovery controls ahead of optional combat when navigation needs attention.
	var preceding: Control = mission_status if (not risk.warning.is_empty() or route.active or ship_route_button.button_pressed) and GameManager.mode == "bridge" else contact_icon
	if GameManager.mode in ["configuration", "switching"]:
		preceding = details.get_node("PhaseActions")
	var desired_index := preceding.get_index() + (0 if ship_controls.get_index() < preceding.get_index() else 1)
	if ship_controls.get_index() != desired_index: details.move_child(ship_controls, desired_index)
	under_keel.text = "水深 %.1f m  /  吃水 %.1f m" % [risk.depth_m, WorldState.ship_draft_m]
	if WorldState.ship_grounded:
		under_keel.text = "触浅 %.2f m  /  吃水 %.1f m" % [WorldState.last_navigation_impact.get("depth_m", risk.depth_m), WorldState.ship_draft_m]
	under_keel.tooltip_text = "当前船位水深 %.2f m；触浅时显示事故处水深，船位停在危险前的安全采样点。" % risk.depth_m
	under_keel.add_theme_color_override("font_color", Color("#e8b968") if not risk.warning.is_empty() else Color("#8faf9a"))
	if not risk.warning.is_empty(): navigation_status.text = ("航路受阻 · " if WorldState.ship_grounded else "") + risk.warning
	elif "搁浅" in navigation_status.text or "警报" in navigation_status.text or "海图边界" in navigation_status.text: navigation_status.text = "航道可用 · 请保持安全余深"
	ship_details.text = "航向 %03d°   航速 %.0f / %.0f kn   舰体 %.0f%%\n位置 E %05.1f / S %05.1f km   弹药 %d" % [roundi(WorldState.ship_heading_degrees), WorldState.ship_speed_knots, WorldState.ship_max_speed_knots, MissionController.ship_health, WorldState.ship_position_km.x, WorldState.ship_position_km.y, MissionController.total_ship_ammo()]
	radar.set_ship_heading(WorldState.ship_heading_degrees)
	var repairing := MissionController.repair_seconds_remaining > 0.0
	ship_controls.get_node("DamageControl").visible = MissionController.propulsion_damaged or MissionController.ship_fire or MissionController.ship_flooding or MissionController.ship_health < 100.0 or repairing or not MissionController.damaged_gun_mounts.is_empty()
	ship_controls.get_node("DamageControl/Status").text = "损管 / %.0f 秒 · 余 %d 组" % [ceilf(MissionController.repair_seconds_remaining), MissionController.repair_teams] if repairing else "损管 / 余 %d 组待命" % MissionController.repair_teams
	if not repairing and MissionController.repair_teams == 0:
		ship_controls.get_node("DamageControl/Status").text = "损管 / 本关资源已耗尽"
	_button("ShipControls/DamageControl/Repair").disabled = repairing or MissionController.repair_teams == 0 or get_tree().paused or GameManager.mode != "bridge"

	repair_selector.visible = ship_controls.get_node("DamageControl").visible
	repair_selector.disabled = repairing
	if repairing: ship_controls.get_node("DamageControl/Status").text = "%s · 余 %.0f 秒" % [REPAIR_LABELS[MissionController.repair_target], ceilf(MissionController.repair_seconds_remaining)]
	if MissionController.propulsion_damaged:
		ship_controls.get_node("DamageControl/Status").text += " · 动力受损 ≤10 kn"
	if MissionController.ship_fire or MissionController.ship_flooding:
		ship_controls.get_node("DamageControl/Status").text += " · " + ("起火 " if MissionController.ship_fire else "") + ("进水" if MissionController.ship_flooding else "")
	if not MissionController.damaged_gun_mounts.is_empty():
		ship_controls.get_node("DamageControl/Status").text += " · 受损炮组 " + ", ".join(MissionController.damaged_gun_mounts)

func _refresh_flight() -> void:
	var air := MissionController.air_report()
	var attack := _button("FlightControls/FlightActions/Attack")
	attack.text = "对海攻击"
	attack.tooltip_text = ""
	if air.has("strike"):
		var strike: Dictionary = air.strike
		attack.text = "投弹 2 km · %d 伤害" % strike.damage
		if MissionController.aircraft_bombs == 0: attack.text = "对海弹已用尽"
		if not MissionController.enemy_alive: attack.text = "A1 已失能"
		attack.tooltip_text = "本架次空中回传后 90 秒内增强。命中迫使敌机脱离，压制 A1 舰炮 %d 秒。" % strike.duration
	wing_orders.visible = not air.is_empty()
	flight_controls.get_node("FlightTitle").visible = air.is_empty()
	radar.air_track = air
	if not air.is_empty():
		cover_button.text = "掩护中" if air.covering else "僚机掩护" if air.wing else "僚机已返航"
		cover_button.disabled = get_tree().paused or not air.engaged or not air.wing
		scout_button.disabled = get_tree().paused or not air.wing or air.transmitted or GameManager.mode != "cockpit"
		recall_button.visible = air.get("can_recall", false)
		recall_button.disabled = get_tree().paused
		priority_button.visible = air.has("tracks") and not air.wing
		priority_button.disabled = get_tree().paused or not GameManager.ship_afloat or not air.get("can_prioritize", false)
		priority_button.text = "解除优先" if air.get("leader_first", false) else "座机优先"
		priority_button.tooltip_text = "让返舰僚机等待座机回收。僚机着舰后会占用甲板 20 秒"
		scout_button.tooltip_text = "9 km 内派出僚机，进入 3 km 后回传，随后返航" if air.has("tracks") else "9 km 内回传 A1 位置，僚机随后返航，无法掩护"
		if air.has("tracks"):
			scout_button.text = "侦察 9 km"
			if not air.wing: cover_button.text = "W2 " + str(air.wing_status)
			scout_button.visible = air.wing
		else:
			scout_button.visible = true
			scout_button.text = "僚机侦察 · 9 km"
	var contact_distance := MissionController.aircraft_position_km.distance_to(MissionController.contact_navigation_point())
	var ship_distance := MissionController.aircraft_position_km.distance_to(WorldState.ship_position_km)
	var airfield_distance := MissionController.aircraft_position_km.distance_to(MissionController.airfield_position_km)
	var destination_names := {"manual": "手动", "contact": "A1", "ship": "母舰", "airfield": "机场", "waypoint": "航点"}
	flight_details.text = "位置 E %05.1f / S %05.1f km   航向 %03d°\n燃油 %.0f 分   对海弹 %d   导航 %s\nA1 %.1f km  母舰 %.1f km  机场 %.1f km" % [MissionController.aircraft_position_km.x, MissionController.aircraft_position_km.y, roundi(MissionController.aircraft_heading_degrees), MissionController.aircraft_fuel_seconds / 60.0, MissionController.aircraft_bombs, destination_names.get(MissionController.aircraft_destination, "未知"), contact_distance, ship_distance, airfield_distance]
	if not air.is_empty():
		var deck := "甲板关闭 %d 秒" % air.wait if air.wait else "甲板开放 %d 秒" % air.closes
		if air.get("busy", false): deck = "僚机占用 · 等待 %d 秒" % air.wait
		flight_details.text = "%s · %.0f kn · %s\n" % ["机翼受损" if air.damaged else "机体完好", MissionController.aircraft_speed_knots, deck if GameManager.ship_afloat else "改降机场"] + flight_details.text
	if air.has("tracks"):
		var wing: String = air.wing_status + (" · 受损" if air.wing_damaged else "") + (" · 低油" if air.reserve and air.wing_airborne else "")
		var effect := ""
		if air.strike.suppressed > 0: effect = " · 压制 %ds" % air.strike.suppressed
		elif air.strike.precise and MissionController.aircraft_bombs > 0: effect = " · 校射 %ds" % air.strike.fix_seconds
		flight_details.text = "W2 %s · 余油 %.1f 分%s\n" % [wing, air.wing_fuel / 60, effect] + flight_details.text
	if GameManager.mode == "returning" and MissionController.aircraft_destination == "ship" and GameManager.ship_afloat and not MissionController.deck_block_reason().is_empty():
		flight_details.text += "\n" + MissionController.deck_block_reason()
	if MissionController.dual_contacts or not air.is_empty():
		flight_details.text = flight_details.text.replace("\nA1 ", "\nA1 观测点 ")
	_button("FlightControls/FlightNavControls/NavShip").disabled = not GameManager.ship_afloat
	_button("FlightControls/FlightNavControls/NavContact").disabled = not MissionController.enemy_alive
	var solution := MissionController.navigation_solution()
	if solution.available:
		flight_details.text += "\n%s %.1f 分 · 余油 %+.1f 分" % ["入窗估算" if MissionController.aircraft_destination in ["ship", "airfield"] else "抵达估算", float(solution.eta_seconds) / 60.0, float(solution.fuel_margin_seconds) / 60.0]
		flight_details.add_theme_color_override("font_color", Color("#e8b968") if not solution.reachable else Color("#a2c0a9"))
	else:
		flight_details.add_theme_color_override("font_color", Color("#a2c0a9"))
	if GameManager.ship_afloat and (MissionController.ship_fire or MissionController.ship_flooding):
		flight_details.text += "\n母舰险情 · " + ("火灾 " if MissionController.ship_fire else "") + ("进水" if MissionController.ship_flooding else "")
	flight_details.text += "\n母舰 %.0f%% · 损管 %s" % [MissionController.ship_health, "剩余 %.0f 秒" % ceilf(MissionController.repair_seconds_remaining) if MissionController.repair_seconds_remaining > 0.0 else "待命 %d 组" % MissionController.repair_teams]
	if WorldState.ship_waypoint_active: flight_details.text += "\n母舰航线余 %d 点 / %.1f km / 约 %.1f 分" % [WorldState.ship_route_points.size(), WorldState.ship_route_solution().distance_km, WorldState.ship_route_solution().eta_seconds / 60.0]
	if air.is_empty():
		flight_details.text += "\n右键设航点；雷达聚焦后方向键 / Enter"
	else:
		flight_details.tooltip_text = "右键设航点，雷达聚焦后方向键 / Enter"

func _refresh_debrief() -> void:
	var outcome := "任务完成" if GameManager.mode == "settlement" else "战役失败"
	var recovery := "母舰" if GameManager.recovery_site == "ship" else ("友方机场" if GameManager.recovery_site == "friendly_airfield" else "未回收")
	debrief_details.text = "结果 ........ %s\n任务目标 .... %s\n指挥官 ...... %s\n母舰舰体 .... %.0f%%\n敌舰舰体 .... %.0f%%\n甲板炮余弹 .. %d\n模拟耗时 .... %s" % [outcome, "已确认" if GameManager.target_identified else "未确认", recovery, MissionController.ship_health, MissionController.enemy_health, MissionController.total_ship_ammo(), WorldClock.formatted_time()]

	var air := MissionController.air_report()
	if not air.is_empty():
		debrief_details.text += "\n空中行动 .... %s / %s / 余油 %.1f 分" % ["已回传" if air.transmitted else "未回传", "受损" if air.damaged else "完好", MissionController.aircraft_fuel_seconds / 60]
	if air.has("tracks"): debrief_details.text += "\n拦截 %d 波 · 投弹 %d 次 · 伤害 %d" % [air.waves, air.strike.strikes, air.strike.damage_done] + "\n出击 %d 次 · 回传 %d 次 · W2 %s / %.1f 分" % [MissionController.sorties_launched, air.reports, air.wing_status, air.wing_fuel / 60]
	if MissionController.dual_contacts:
		debrief_details.text += "\nB2 护航 .... %s · 损管余 %d 组" % [MissionController.escort_status(), MissionController.repair_teams]

func _refresh_radar() -> void:
	if WorldState.map == null:
		return
	var flying: bool = MissionController.aircraft_airborne and GameManager.mode in ["cockpit", "returning"]
	var origin: Vector2 = MissionController.aircraft_position_km if flying else WorldState.ship_position_km
	radar.set_land_areas(WorldState.map.islands, origin)
	radar.set_chart_features(WorldState.map.facilities, WorldState.map.depth_contours)
	radar.set_ship_heading(MissionController.aircraft_heading_degrees if flying else WorldState.ship_heading_degrees)
	radar.set_sweep_enabled(MissionController.radar_emitting and not flying)
	radar.set_integrity(MissionController.ship_health)
	radar.set_aircraft(MissionController.aircraft_position_km, MissionController.aircraft_airborne)
	radar.set_flight_navigation(flying, WorldState.ship_position_km, GameManager.ship_afloat, MissionController.airfield_position_km, MissionController.navigation_solution())
	radar.set_ship_navigation(GameManager.mode == "bridge" and not flying and ship_route_button.button_pressed and not ship_route_button.disabled, WorldState.ship_route_solution())
	var relative := MissionController.last_contact_position_km - origin
	var bearing := fposmod(rad_to_deg(atan2(relative.x, -relative.y)), 360.0)
	radar.set_contact(MissionController.CONTACT_ID, bearing, relative.length(), MissionController.contact_visible and MissionController.enemy_alive, GameManager.target_identified)

func _on_event_recorded(_event: Dictionary) -> void:
	var lines: PackedStringArray = []
	for index in range(maxi(0, EventBus.history.size() - 3), EventBus.history.size()):
		lines.append("• " + _event_line(EventBus.history[index]))
	event_details.text = "通信日志 / RADIO LOG\n" + "\n".join(lines)

func _event_line(event: Dictionary) -> String:
	var details_data: Dictionary = event.get("details", {})
	match event.get("kind", ""):
		"fire_control_group_selected": return "切换炮组 / %s · %s" % [details_data.get("mount_id", ""), details_data.get("order_id", "")]
		"fire_control_ammunition_changed": return "下一发换弹 / %s · %s · %s" % [details_data.get("mount_id", "fore"), str(details_data.get("ammunition_id", "")).trim_prefix("ammo.").to_upper(), details_data.get("order_id", "")]
		"fire_control_locked": return "锁定照射 / %s · %s" % [details_data.get("mount_id", "fore"), details_data.get("order_id", "")]
		"fire_control_lock_lost": return "照射终止 / %s · %s · %s" % [details_data.get("mount_id", "fore"), details_data.get("order_id", ""), details_data.get("reason", "")]
		"gun_projectile_impact": return "甲板炮弹着 / %s · %s · %s · %s" % [details_data.get("mount_id", "fore"), details_data.get("shot_id", ""), details_data.get("order_id", ""), _impact_description(details_data)]
		"gun_projectile_cancelled": return "炮弹清理 / %s · %s" % [details_data.get("shot_id", ""), details_data.get("reason", "行动结束")]
		"fire_control_correction": return "校射修正 / %s · %.0f m" % [details_data.get("order_id", ""), (details_data.get("correction_km", Vector2.ZERO) as Vector2).length() * 1000]
		"fire_control_aim_mode_changed": return "甲板炮瞄准 / %s · %s" % ["运动提前量" if details_data.get("aim_mode", "observed") == "lead" else "最后观测", details_data.get("order_id", "未指派")]
		"fire_control_assigned": return "甲板炮指派 A1 / %s%s" % [details_data.get("order_id", ""), " · 暂停排队" if details_data.get("queued", false) else ""]
		"fire_control_cleared": return "甲板炮撤销 A1 / %s · %s" % [details_data.get("order_id", ""), {"player_cancelled":"玩家撤销", "target_destroyed":"目标失能", "ship_sunk":"母舰沉没", "action_ended":"行动结束", "last_point_removed":"撤回最后航点"}.get(details_data.get("reason", ""), "指派终止")]
		"fire_control_rejected": return {"clear":"火控撤销拒绝 / ", "aim_mode":"瞄准切换拒绝 / ", "correction":"校射修正拒绝 / ", "lock":"照射拒绝 / ", "ammunition":"换弹拒绝 / ", "group":"炮组拒绝 / "}.get(details_data.get("action", ""), "火控指派拒绝 / ") + str(details_data.get("order_id", "")) + " · " + str(details_data.get("reason", ""))
		"ship_gun_rejected": return "甲板炮射击拒绝 / %s · %s" % [details_data.get("order_id", "未指派"), details_data.get("reason", "")]
		"contact_discovered": return "A1 回波发现"
		"contact_updated": return "A1 方位复测"
		"contact_lost": return "A1 信号丢失"
		"radar_emission_changed": return "舰载雷达开启" if details_data.get("emitting", false) else "舰载雷达静默"
		"enemy_tracking": return "敌方截获舰载雷达" if details_data.get("source", "") == "radar" else "敌舰发现母舰"
		"enemy_tracking_lost": return "敌舰失去追踪"
		"contact_maneuver_observed": return "A1 复测 / " + str(details_data.get("description", "机动"))
		"target_identified", "aircraft_recon": return "A1 情报确认"
		"ship_navigation_command": return "航行命令 %03d° / %.0f kn" % [roundi(details_data.get("heading_degrees", 0.0)), details_data.get("speed_knots", 0.0)]
		"ship_waypoint_ordered": return "母舰航点 %s · E %.2f / S %.2f · %.0f kn" % [details_data.get("order_id", ""), details_data.get("position_km", Vector2.ZERO).x, details_data.get("position_km", Vector2.ZERO).y, details_data.get("speed_knots", 0)]
		"ship_route_appended": return "母舰追加航点 · %s / R%d · 余 %d 点" % [details_data.get("order_id", ""), details_data.get("revision", 0), details_data.get("remaining", 0)]
		"ship_route_trimmed": return "母舰撤回末点 · %s / R%d · 余 %d 点" % [details_data.get("order_id", ""), details_data.get("revision", 0), details_data.get("remaining", 0)]
		"ship_waypoint_reached": return "母舰通过 WP%d · %s · 余 %d 点" % [details_data.get("index", 0), details_data.get("order_id", ""), details_data.get("remaining", 0)]
		"ship_waypoint_arrived": return "母舰航点抵达 / 已停车 · " + details_data.get("order_id", "")
		"ship_waypoint_cancelled": return "母舰航点终止 · %s · %s" % [details_data.get("order_id", ""), {"manual_override":"手动接管", "player_cancelled":"主动撤销", "replaced":"新航点替换", "hazard":"航路受阻", "ship_sunk":"母舰沉没", "action_ended":"行动结束", "last_point_removed":"撤回最后航点"}.get(details_data.get("reason", ""), details_data.get("reason", ""))]
		"ship_waypoint_rejected": return "母舰航点拒绝 / " + details_data.get("reason", "")
		"ship_navigation_blocked": return "航路受阻，舰艇停车"
		"ship_grounded": return "母舰搁浅 · 触浅水深 %.1f m · 航速 %.0f kn" % [details_data.get("depth_m", 0), details_data.get("speed_knots", 0)]
		"ship_collision": return "母舰碰撞岸线 · 航速 %.0f kn" % details_data.get("speed_knots", 0)
		"ship_refloated": return "母舰已脱浅，驶回深水"
		"ship_navigation_rejected": return details_data.get("reason", "航行命令被拒绝")
		"navigation_warning_changed": return "航行预警 / " + details_data.get("warning", "") if not str(details_data.get("warning", "")).is_empty() else "航行预警已解除"
		"harbor_navigation_impact": return "港内触浅 / 碰撞 · 舰体 %.0f%% · P+%.0f 秒" % [details_data.get("hull", 0), details_data.get("harbor_seconds", 0)]
		"weapon_fired": return "飞机对海投弹" if details_data.get("weapon_id", "") == "aircraft.bomb" else "甲板炮射击 A1 / %s · %s · %s · 余弹 %d" % [details_data.get("mount_id", "fore"), details_data.get("order_id", ""), "运动提前量" if details_data.get("aim_mode", "observed") == "lead" else "最后观测", details_data.get("ammo_remaining", 0)]
		"aircraft_attack": return details_data.get("text", "飞机对海攻击 A1")
		"enemy_damaged": return "战斗结果尚未观测" if details_data.get("source", "") == "deck_gun_unobserved" else "A1 受损 %.0f%%" % (100.0 - details_data.get("health", 100.0))
		"ship_damaged": return "母舰受损 · 舰体 %.0f%%" % details_data.get("health", 0.0)
		"support_contact": return "B2 / " + str(details_data.message)
		"propulsion_damaged": return "动力受损 · 限速 10 kn，可投入损管"
		"propulsion_restored": return "动力恢复 · 可重新加速"
		"ship_emergency_started": return "母舰险情 / " + ("火灾：尽快灭火" if details_data.get("kind") == "fire" else "进水：尽快堵漏")
		"gun_mount_damaged": return "炮组受损 / " + str(details_data.get("mount_id", "")) + " · 切换炮组或低速损管"
		"gun_mount_repaired": return "炮组修复 / " + str(details_data.get("mount_id", ""))
		"damage_control_started": return "损管队投入 / %s · 甲板炮停用 30 秒" % REPAIR_LABELS.get(details_data.get("target", "hull"), "维修")
		"damage_control_completed": return "损管完成 · %s · 舰体 %.0f%%" % [REPAIR_LABELS.get(details_data.get("target", "hull"), "维修"), details_data.get("health", 0.0)]
		"damage_control_aborted": return "母舰沉没，损管终止"
		"aircraft_launched": return "隼影侦察机升空 · 第 %d 架次" % details_data.get("sortie", 1)
		"sortie_configured": return "出击托管：停车待命" if details_data.get("ship_standby", false) else "出击托管：保持航行"
		"ship_standby_requested": return "母舰收到空中待命请求"
		"return_cancelled": return "返航取消，恢复飞行控制"
		"aircraft_navigation_command": return "飞机导航 / " + {"manual": "手动航向", "contact": "A1", "ship": "母舰", "airfield": "机场", "waypoint": "指定航点"}.get(details_data.get("destination", ""), "未知")
		"aircraft_navigation_arrived": return "飞机已抵达导航点，仍消耗燃油"
		"aircraft_navigation_diverted": return "母舰沉没，导航改向机场"
		"aircraft_fuel_warning": return "飞机燃油预警 / 余 %.0f 秒" % details_data.get("seconds_remaining", 0.0)
		"aircraft_landed": return "飞机安全回收"
		"enemy_destroyed": return "A1 失去战斗力"
		"air_action": return "空情 / " + str(details_data.text)
		"player_death": return "指挥官失联"
		"command_accepted": return "指令部命令已接收"
		"scenario_generated": return "海域生成 · 种子 %d" % details_data.get("seed", 0)
		"harbor_departure": return "驶过港口离港线，行动开始"
		"task_settled": return "任务结算完成"
		"mode_changed": return "指挥模式切换"
		"simulation_pause_changed": return "模拟暂停" if details_data.get("paused", false) else "模拟继续"
		"scenario_started": return "首关任务开始"
		_ : return str(event.get("kind", ""))
