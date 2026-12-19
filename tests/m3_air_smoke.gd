extends SceneTree

var errors: PackedStringArray = []
var mission: Node
var world: Node
var clock: Node
var game: Node

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, reason: String) -> void:
	if not value: errors.append(reason)

func launch() -> void:
	mission.restart_scenario()
	check(mission.prepare_sortie() and mission.set_air_exercise(true) and mission.launch_sortie(), "exercise launch")
	clock.advance(5)
	check(mission.aircraft_airborne, "airborne")

func _run() -> void:
	mission = root.get_node("MissionController")
	world = root.get_node("WorldState")
	clock = root.get_node("WorldClock")
	game = root.get_node("GameManager")
	launch()
	clock.set_time_scale(50)
	for tick in range(300):
		clock._physics_process(0.02)
		if clock.time_scale == 1.0: break
	check(clock.time_scale == 1 and mission.order_wing_recon(), "accelerated approach stops at wing window")
	check(mission.begin_return("ship"), "early return")
	clock.advance(200)
	if not mission.deck_block_reason().is_empty(): clock.advance(30)
	check(mission.land_aircraft() and mission.complete_mission() and not mission.air_report().damaged, "early withdrawal")
	launch()
	check(not mission.order_wing_recon() and mission.air_report().wing, "out of range preserves wing")
	mission.aircraft_position_km = world.contact_position_km + Vector2(0, 8)
	check(mission.order_wing_recon() and game.target_identified and mission._enemy_navigation.withdrawing, "wing reports and changes surface behavior")
	check(not mission.order_wing_recon() and not mission.order_cover(), "single wing commitment")
	launch()
	check(mission.begin_return("ship") and not mission.land_aircraft(), "deck initially closed")
	clock.advance(30)
	check(mission.land_aircraft(), "deck reopens")
	launch()
	mission.aircraft_position_km = world.contact_position_km
	clock.advance(1)
	game.set_paused(true)
	check(not clock.advance(100) and not mission.order_cover() and mission.air_report().seconds == 30, "pause")
	game.set_paused(false)
	check(mission.order_cover() and not mission.order_cover(), "one cover order")
	clock.advance(31)
	check(mission.air_report().cleared and not mission.air_report().damaged, "covered intercept")
	check(mission.perform_recon() and not mission.perform_recon(), "one visual report")
	check(mission.begin_return("ship"), "return")
	clock.advance(300)
	check(mission.land_aircraft() and mission.complete_mission(), "protected return and settlement")
	launch()
	var cruise: float = mission.aircraft_speed_knots
	mission.aircraft_position_km = world.contact_position_km
	clock.advance(32)
	check(mission.air_report().damaged and mission.aircraft_speed_knots < cruise, "damage reduces speed")
	check(mission.begin_return("ship") and mission.cancel_return() and mission.air_report().damaged, "damage persists")
	mission.aircraft_position_km = world.ship_position_km
	world.set_ship_command(0, 10)
	check(mission.begin_return("ship") and not mission.land_aircraft(), "damaged landing restricted")
	check(mission.request_ship_standby() and mission.land_aircraft(), "stopped carrier accepts damaged plane")
	launch()
	mission.aircraft_position_km = world.contact_position_km
	clock.advance(100)
	check(game.last_death_reason == "intercepted" and not mission.aircraft_airborne, "second hit destroys plane")
	launch()
	mission.begin_return("ship")
	mission.apply_navigation_damage({"damage":100})
	clock.advance(1)
	check(mission.aircraft_destination == "airfield", "automatic diversion")
	mission.aircraft_position_km = mission.airfield_position_km
	check(mission.land_aircraft(), "airport ignores carrier cycle")
	mission.restart_scenario()
	check(mission.air_report().is_empty() and mission.aircraft_speed_knots == cruise, "retry clears exercise")
	var bridge: Control = load("res://scenes/main/crt_main.tscn").instantiate()
	root.add_child(bridge)
	bridge._button("PhaseActions/Prepare").emit_signal("pressed")
	bridge.air_toggle.button_pressed = true
	bridge._button("PhaseActions/Launch").emit_signal("pressed")
	clock.advance(5)
	bridge._button("PhaseActions/Return").emit_signal("pressed")
	check(bridge._button("PhaseActions/Land").disabled and "甲板" in bridge.guidance.landing_reason, "closed deck guidance")
	clock.advance(30)
	check(not bridge._button("PhaseActions/Land").disabled, "landing control follows deck")
	bridge.cancel_return_button.emit_signal("pressed")
	mission.aircraft_position_km = world.contact_position_km
	clock.advance(1)
	check(not bridge.cover_button.disabled and "倒计时" in bridge.guidance.warning, "cover control and warning")
	bridge.cover_button.emit_signal("pressed")
	check(mission.air_report().covering and "僚机出动" in bridge._archive_history(), "order archived")
	bridge.free()
	for reason in errors: printerr("FAIL: " + reason)
	if errors.is_empty(): print("M3 air smoke passed")
	quit(0 if errors.is_empty() else 1)
