extends SceneTree

var mission: Node
var world: Node
var clock: Node
var game: Node
var errors: PackedStringArray = []

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	if not ok: errors.append(description)

func launch() -> void:
	mission.restart_scenario(true)
	check(mission.prepare_sortie() and mission.set_air_exercise(true) and mission.launch_sortie(), "launch formation")
	clock.advance(5)

func approach() -> void:
	for tick in range(360):
		clock.advance(1)
		if mission.air_report().engaged: break
	check(mission.air_report().tracks.size() == 2, "two threats")

func _run() -> void:
	mission = root.get_node("MissionController")
	world = root.get_node("WorldState")
	clock = root.get_node("WorldClock")
	game = root.get_node("GameManager")
	launch()
	approach()
	var original: Dictionary = mission.air_report()
	check(original.tracks[0].id == "E1" and original.tracks[1].id == "E2", "stable identities")
	game.set_paused(true)
	check(not clock.advance(90) and mission.air_report() == original, "all tracks frozen")
	game.set_paused(false)
	check(mission.order_cover(), "cover dispatched")
	clock.advance(30)
	var after: Dictionary = mission.air_report()
	check(after.tracks.size() == 1 and after.tracks[0].id == "E2" and not after.damaged, "physical intercept removes only E1")
	check(after.wing_position != original.wing_position and not mission.order_cover(), "one wing flight")
	clock.advance(46)
	check(mission.air_report().damaged and game.player_alive, "remaining attacker can damage plane")
	clock.advance(62)
	check(game.last_death_reason == "intercepted", "repeat attack kills")
	launch()
	approach()
	clock.advance(32)
	check(mission.air_report().tracks[0].id == "E2" and mission.air_report().damaged, "next threat changes")
	clock.advance(45)
	check(game.last_death_reason == "intercepted", "two different attackers")
	launch()
	for tick in range(300):
		clock.advance(1)
		if mission.aircraft_position_km.distance_to(world.contact_position_km) <= 9: break
	check(mission.order_wing_recon(), "dispatch W2")
	check(not game.target_identified and not mission.air_report().wing, "no immediate identification")
	check(mission.begin_return("ship") and mission.toggle_deck_priority(), "reserve deck")
	clock.advance(100)
	check(game.target_identified and mission.air_report().transmitted, "wing returns independent fix")
	clock.advance(200)
	check(mission.air_report().wing_status == "待降", "wing yields deck")
	check(mission.land_aircraft("ship"), "player first")
	clock.advance(20)
	check(mission.air_report().wing_status == "已回收", "wing follows after turnaround")
	check(mission.complete_mission(), "settle")
	launch()
	var bridge: Control = load("res://scenes/main/crt_main.tscn").instantiate()
	root.add_child(bridge)
	approach()
	check("E1" in bridge.guidance.warning and "E2" in bridge.guidance.warning, "dual HUD")
	bridge.cover_button.emit_signal("pressed")
	check(not bridge.priority_button.disabled, "priority control available")
	bridge.priority_button.emit_signal("pressed")
	check(mission.air_report().leader_first and "座机优先" in bridge._archive_history(), "priority archived")
	bridge.priority_button.emit_signal("pressed")
	mission.apply_navigation_damage({"damage":100})
	clock.advance(1)
	check(mission.air_report().wing_status == "改降" and bridge.priority_button.disabled, "diversion")
	clock.advance(1)
	check(mission.air_report().tracks.size() == 2, "diversion cannot remove an interceptor")
	bridge.free()
	mission.restart_scenario()
	check(mission.air_report().is_empty(), "reset")
	var formation = load("res://scripts/core/air_formation.gd").new()
	formation.elapsed = 115
	formation.launch(Vector2.ZERO)
	formation.dispatch("return")
	formation.update_wing(1, Vector2.ZERO, 0, Vector2.ZERO, false, Vector2.ZERO, true, Vector2.ONE, 15)
	check(formation.wing_state == "hold" and formation.deck_wait() == 0, "high speed forces hold")
	formation.update_wing(1, Vector2.ZERO, 0, Vector2.ZERO, false, Vector2.ZERO, true, Vector2.ONE)
	check(formation.deck_wait() == 35 and "僚机" in formation.deck_reason(0), "turnaround crosses maintenance")
	formation.elapsed = 150
	check(formation.deck_reason(0).is_empty(), "joint closure ends")
	for reason in errors: printerr("FAIL: " + reason)
	if errors.is_empty(): print("M3 formation smoke passed")
	quit(0 if errors.is_empty() else 1)
