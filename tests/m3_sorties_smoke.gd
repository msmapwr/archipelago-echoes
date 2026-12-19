extends SceneTree

var failures: PackedStringArray = []

func check(ok: bool, reason: String) -> void:
	if not ok: failures.append(reason)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var mission: Node = root.get_node("MissionController")
	var clock: Node = root.get_node("WorldClock")
	var game: Node = root.get_node("GameManager")
	var world: Node = root.get_node("WorldState")
	mission.restart_scenario(true)
	var ui: Control = load("res://scenes/main/crt_main.tscn").instantiate()
	root.add_child(ui)
	mission.identify_contact()
	check(mission.prepare_sortie() and mission.set_air_exercise(true) and mission.launch_sortie(), "first launch")
	clock.advance(5)
	clock.advance(10)
	var wing_before: float = mission.air_report().wing_fuel
	game.set_paused(true)
	check(not mission.recall_wing() and not clock.advance(30), "paused command")
	game.set_paused(false)
	ui.recall_button.emit_signal("pressed")
	check(not mission.recall_wing() and "召回" in ui._archive_history(), "recall archived once")
	mission.begin_return("ship")
	clock.advance(20)
	check(mission.air_report().wing_state == "landed" and mission.air_report().wing_fuel < wing_before, "wing fuel")
	var wing_landed: float = mission.air_report().wing_fuel
	clock.advance(25)
	check(mission.land_aircraft("ship") and mission.air_report().wing_fuel == wing_landed, "deck does not consume fuel")
	var fuel: float = mission.aircraft_fuel_seconds
	mission.aircraft_bombs = 0
	check(ui._button("PhaseActions/Prepare").visible and mission.prepare_sortie(), "second configuration")
	check(not mission.set_air_exercise(false) and not mission.launch_sortie(), "no reset or early launch")
	clock.advance(20)
	check(mission.launch_sortie(), "begin repeat transfer")
	var deck_before: float = mission.encounter.elapsed
	clock.advance(2)
	check(mission.encounter.elapsed == deck_before + 2, "partial transfer advances deck once")
	check(mission.cancel_sortie() and mission.cancel_sortie(), "cancel during transfer")
	check(game.player_recovered and game.recovery_site == "ship" and mission.sorties_launched == 1, "retain recovery until actual launch")
	check(mission.prepare_sortie() and mission.launch_sortie(), "resume")
	clock.advance(5)
	check(mission.aircraft_airborne and not game.player_recovered and game.recovery_site.is_empty() and not mission.complete_mission(), "second sortie must return")
	check(mission.sorties_launched == 2 and mission.aircraft_fuel_seconds == fuel and mission.aircraft_bombs == 0, "no free stores")
	check(mission.air_report().wing and mission.air_report().wing_fuel == wing_landed, "wing relaunch")
	clock.advance(1)
	check(mission.begin_return("ship") and mission.land_aircraft() and mission.complete_mission(), "second recovery and settlement")
	check("第 2 架次" in ui._archive_history(), "sortie history")
	mission.restart_scenario(true)
	mission.identify_contact()
	mission.prepare_sortie()
	mission.set_air_exercise(true)
	mission.launch_sortie()
	clock.advance(5)
	mission.recall_wing()
	mission.begin_return("ship")
	clock.advance(55)
	check(mission.land_aircraft("ship") and mission.prepare_sortie(), "service configuration")
	check(not mission.request_service("fuel"), "occupied deck")
	clock.advance(20)
	var group = mission.encounter
	var cruise: float = mission.aircraft_speed_knots
	var capacity: float = root.get_node("DataManager").get_definition("aircraft.kestrel").fuel_minutes * 60
	group.wing_fuel = 100
	group.wing_damaged = true
	group.damaged = true
	mission.aircraft_speed_knots *= 0.75
	check(not mission.request_service("bomb") and not mission.request_service("unknown"), "invalid stores")
	mission.aircraft_bombs = 0
	game.set_paused(true)
	check(not mission.request_service("fuel"), "paused service")
	game.set_paused(false)
	ui.service_row.get_node("fuel").pressed.emit()
	check(group.stock.fuel == 1 and not mission.request_service("repair") and not mission.launch_sortie(), "exclusive job")
	clock.advance(29)
	check(group.wing_fuel == 100 and mission.cancel_sortie(), "no early fuel")
	game.set_paused(true)
	check(not clock.advance(5) and group.wing_fuel == 100, "pause freezes service")
	game.set_paused(false)
	clock.advance(1)
	check(group.wing_fuel == 400 and mission.aircraft_fuel_seconds == capacity, "bridge completion and cap")
	check(mission.prepare_sortie() and mission.request_service("bomb"), "rearm")
	clock.advance(20)
	check(mission.aircraft_bombs == 1 and not mission.launch_sortie(), "closed deck after rearm")
	clock.advance(25)
	mission.aircraft_bombs = 0
	check(not mission.request_service("bomb") and mission.request_service("repair"), "stock depletion")
	clock.advance(65)
	check(not group.damaged and not group.wing_damaged and mission.aircraft_speed_knots == cruise, "repair across large tick")
	check("甲板抢修完成" in ui._archive_history() and mission.launch_sortie(), "service archived")
	clock.advance(5)
	check(group.wing_available and group.wing_fuel == 400, "repaired wing flies")
	check(mission.aircraft_fuel_seconds == capacity, "transfer uses no fuel")
	clock.advance(1)
	var diverted_fuel: float = group.wing_fuel
	group.dispatch("airport")
	group.wing_damaged = true
	mission.begin_return("ship")
	check(mission.land_aircraft("ship") and mission.prepare_sortie(), "solo return")
	clock.advance(group.deck_wait())
	check(mission.request_service("fuel"), "last fuel pack " + mission.last_message)
	clock.advance(30)
	check(group.wing_fuel == diverted_fuel and group.wing_damaged and group.wing_state == "airport", "no service off ship")
	check(group.stock.fuel == 0 and not mission.request_service("fuel"), "fuel exhausted")
	ui.free()
	var formation = load("res://scripts/core/air_formation.gd").new()
	formation.launch(Vector2.ZERO)
	formation.wing_fuel = 125
	formation.leader_first = true
	formation.dispatch("scout")
	formation.update_wing(1, Vector2.ZERO, 0, Vector2(4,0), true, Vector2(3,0), true, Vector2(6,0))
	check(formation.reserve_called and not formation.leader_first and formation.wing_state == "return", "low fuel forces return")
	formation.update_wing(1, Vector2.ZERO, 0, Vector2(4,0), true, Vector2(3,0), true, Vector2(6,0), 20)
	check(formation.wing_state == "divert", "reachable alternate")
	formation.wing_fuel = 0.5
	formation.update_wing(1, Vector2.ZERO, 0, Vector2.ZERO, true, Vector2.ZERO, true, Vector2(6,0))
	formation.finish("ship")
	formation.launch(Vector2.ZERO)
	check(formation.wing_state == "lost" and not formation.wing_available, "lost wing stays lost")
	mission.restart_scenario(true)
	mission.prepare_sortie()
	mission.set_air_exercise(true)
	mission.launch_sortie()
	clock.advance(5)
	for tick in range(300):
		clock.advance(1)
		if mission.air_report().engaged: break
	check(mission.encounter.stock == {"fuel":2, "bomb":1, "repair":1}, "new mission stock")
	check(mission.order_cover(), "cover")
	clock.advance(30)
	check(mission.air_report().wing_damaged and not mission.air_report().covering, "wing takes damage")
	mission.encounter.wing_position = world.ship_position_km
	world.set_ship_command(0, 10)
	clock.advance(1)
	check(mission.air_report().wing_state == "hold", "damaged wing cannot land at ten knots")
	world.set_ship_command(0, 0)
	clock.advance(1)
	check(mission.air_report().wing_state == "landed", "stopped recovery")
	mission.encounter.launch(world.ship_position_km)
	check(not mission.encounter.wing_available and mission.encounter.wing_damaged, "damaged wing grounded")
	mission.restart_scenario()
	check(mission.air_report().is_empty() and mission.sorties_launched == 0, "restart clears formation")
	for reason in failures: printerr("FAIL: " + reason)
	if failures.is_empty(): print("M3 sortie smoke passed")
	quit(0 if failures.is_empty() else 1)
