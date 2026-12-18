extends SceneTree

var failures: PackedStringArray = []

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func _run() -> void:
	var mission: Node = root.get_node("MissionController")
	var world: Node = root.get_node("WorldState")
	var clock: Node = root.get_node("WorldClock")
	var game: Node = root.get_node("GameManager")
	world.scenario_seed = 270928
	var impact_health := -1.0
	for scale in [1, 10, 50]:
		mission.restart_scenario()
		mission.enemy_alive = false
		clock.set_time_scale(scale)
		var island: Dictionary = world.map.islands[0]
		world.ship_position_km = island.center - Vector2(island.radius_km + 0.55, 0)
		world.set_ship_command(90, 14)
		for tick in range(int(150 / scale)): clock._physics_process(1.0)
		var impact: Dictionary = world.last_navigation_impact
		check(world.ship_grounded and mission.ship_flooding and impact.get("at_seconds", 0) > 0, "moving ship hits shoal")
		check(is_equal_approx(mission.ship_health, 100 - impact.damage - (150 - impact.at_seconds) * 0.12), "breach duration at scale %d" % scale)
		if impact_health < 0: impact_health = mission.ship_health
		check(absf(impact_health - mission.ship_health) < 0.05, "same elapsed flooding across clock scales")
		var before: float = mission.ship_health
		game.set_paused(true)
		check(not clock.advance(10) and mission.ship_health == before, "immediate pause comparison")
		game.set_paused(false)
		check(mission.start_damage_control("flood"), "assign leak repair")
		clock.advance(60)
		check(is_equal_approx(mission.ship_health, before - 3.6) and not mission.ship_flooding, "repair boundary")
	mission.restart_scenario(true)
	var bridge: Control = load("res://scenes/main/crt_main.tscn").instantiate()
	root.add_child(bridge)
	await process_frame
	var radar: Control = bridge.radar
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = radar._support_point()
	radar._gui_input(click)
	check(bridge.selected_contact_id == "contact.bravo", "click B2")
	bridge._button("RadarActions/Identify").emit_signal("pressed")
	check(mission.support.confirmed and not game.target_identified, "B2 cannot credit A1")
	check(not mission.assign_fire_control_target("contact.bravo"), "no friendly fire order")
	check(mission.identify_contact() and mission.assign_fire_control_target("contact.alpha"), "independent A1 order")
	var old: Vector2 = mission.support_report().position
	mission.support.position = world.map.islands[0].center
	mission.scan()
	check(not mission.support_report().current and mission.support_report().position == old and mission.contact_visible, "blocked B2 freezes only B2")
	mission.support.position = old
	mission.scan()
	check(mission.support_report().current and mission.fire_control_target_id == "contact.alpha", "reacquisition preserves order")
	click.position = radar._contact_position()
	radar._gui_input(click)
	check(bridge.selected_contact_id == "contact.alpha" and not radar.support_selected, "switch back to A1")
	click.position = radar._support_point()
	radar._gui_input(click)
	check(bridge.selected_contact_id == "contact.bravo" and mission.fire_control_target_id == "contact.alpha", "selection never transfers fire order")
	mission.support.position = world.contact_position_km
	mission.scan()
	click.position = radar._contact_position()
	radar._gui_input(click)
	check(bridge.selected_contact_id == "contact.alpha", "overlapping track switches to A1")
	radar._gui_input(click)
	check(bridge.selected_contact_id == "contact.bravo", "overlapping track switches to B2")
	mission.support.position = old
	mission.set_radar_emitting(false)
	check(not mission.support_report().current, "radio silence")
	mission.set_radar_emitting(true)
	var rated: float = world.ship_max_speed_knots
	world.set_ship_command(0, 15)
	mission.apply_navigation_damage({"damage": 32})
	check(world.ship_speed_knots == 10 and not world.set_ship_command(0, 15), "engine speed cap")
	world.set_ship_command(0, 0)
	check(mission.start_damage_control("engine"), "assign engine")
	mission.enemy_alive = false
	clock.advance(30)
	check(world.ship_max_speed_knots == rated and mission.ship_flooding, "engine independent of flooding")
	check(mission.start_damage_control("flood"), "assign second team")
	clock.advance(300)
	check(mission.support.supplied and mission.repair_teams == 1 and not mission.ship_flooding, "one transfer after rendezvous")
	clock.advance(100)
	check(mission.repair_teams == 1 and "补给" in bridge._archive_history(), "no duplicate supply")
	bridge._on_restart_pressed()
	check(mission.support != null and not mission.support.confirmed and not mission.support.supplied and not mission.propulsion_damaged, "dual retry clears state")
	mission.restart_scenario()
	check(bridge.selected_contact_id.is_empty() and radar.support_track.is_empty(), "removed contact clears selection")
	bridge.free()
	var fuel: Array[float] = []
	var hull: Array[float] = []
	for extra in [0, 60]:
		mission.restart_scenario(true)
		mission.scan()
		check(mission.identify_contact("contact.bravo") and mission.identify_contact(), "both identifications")
		check(mission.set_radar_emitting(false), "silence before handover")
		mission._start_ship_emergency("fire")
		check(mission.prepare_sortie() and mission.launch_sortie(), "launch with fire")
		clock.advance(5)
		check(mission.aircraft_airborne and mission.ship_fire, "emergency survives handover")
		var last_fix: Vector2 = mission.last_contact_position_km
		if extra > 0:
			check(mission.set_aircraft_destination("contact"), "navigate to prior fix")
			clock.advance(extra)
			check(mission.navigation_solution("contact").position_km == last_fix, "air navigation holds last observation")
		check(mission.begin_return("ship"), "begin return")
		clock.advance(extra + 1)
		check(mission.land_aircraft("ship") and mission.ship_fire, "recover with fire")
		fuel.append(mission.aircraft_fuel_seconds)
		hull.append(mission.ship_health)
		check(mission.complete_mission(), "settle dual exercise")
	check(fuel[0] > fuel[1] and hull[0] > hull[1], "prolonged sortie costs fuel and hull")
	mission.restart_scenario(true)
	mission.scan()
	mission.identify_contact("contact.bravo")
	world.contact_position_km = mission.support.position + Vector2(0, 1)
	clock.advance(1)
	check(mission._enemy_navigation.withdrawing, "A1 reacts to nearby escort")
	mission.ship_health = 1
	mission._start_ship_emergency("fire")
	clock.advance(20)
	check(not game.ship_afloat and game.mode == "campaign_failed", "uncontrolled emergency sinks carrier")
	mission.restart_scenario()
	check(mission.support_report().is_empty(), "original single contact")
	for message in failures: printerr("FAIL: " + message)
	if failures.is_empty(): print("M2 support smoke test passed")
	quit(0 if failures.is_empty() else 1)
