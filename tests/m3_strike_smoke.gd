extends SceneTree

var mission: Node
var world: Node
var clock: Node
var game: Node
var errors: PackedStringArray = []

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, reason: String) -> void:
	if not ok: errors.append(reason + " / " + mission.last_message)

func launch(identify := false) -> void:
	mission.restart_scenario(true)
	if identify: check(mission.scan() and mission.identify_contact(), "bridge identification")
	check(mission.prepare_sortie() and mission.set_air_exercise(true), "configuration")
	mission.set_sortie_ship_standby(true)
	check(mission.launch_sortie(), "launch")
	clock.advance(5)

func recover() -> bool:
	if not mission.begin_return("ship"): return false
	for tick in range(900):
		clock.advance(1)
		if not game.player_alive: return false
		if mission.navigation_solution().in_window and mission.deck_block_reason().is_empty():
			return mission.land_aircraft("ship")
	return false

func fly(strike: bool) -> bool:
	for tick in range(650):
		clock.advance(1)
		if not game.player_alive: return false
		var distance: float = mission.aircraft_position_km.distance_to(mission.contact_navigation_point())
		if not strike:
			if distance <= 9 and mission.order_wing_recon(): return recover()
			continue
		var air: Dictionary = mission.air_report()
		if air.engaged and air.wing: mission.order_cover()
		if distance <= 3 and not air.transmitted: mission.perform_recon()
		if distance <= 2 and air.transmitted and mission.aircraft_attack():
			check(not mission.air_report().engaged and not mission.aircraft_attack(), "strike breaks pursuit once")
			return recover()
	return false

func log_route(label: String) -> void:
	print("ROUTE ", world.scenario_seed, " ", label, " time=", clock.elapsed_seconds, " A1=", mission.enemy_health, " fuel=", mission.aircraft_fuel_seconds, " reports=", mission.air_report().reports, " waves=", mission.air_report().waves)

func compare_routes() -> void:
	launch()
	check(fly(false) and mission.complete_mission(), "scout only")
	log_route("scout")
	check(mission.enemy_health == 100 and mission.air_report().waves == 0, "low risk")
	launch()
	if not fly(true):
		check(false, "first attack and return")
		return
	log_route("strike")
	check(mission.enemy_health == 40 and mission.air_report().strike.damage_done == 60, "first strike")
	mission.scan()
	check(mission.prepare_sortie(), "second configuration")
	for job in ["bomb", "repair"]:
		clock.advance(mission.encounter.deck_wait() + 0.1)
		check(mission.request_service(job), "service " + job)
		clock.advance(mission.encounter.JOB_SECONDS[job])
	for tick in range(180):
		if mission.relaunch_reason().is_empty(): break
		clock.advance(1)
	check(mission.launch_sortie(), "second launch")
	clock.advance(5)
	check(fly(true), "second attack and return")
	log_route("repeat")
	check(not mission.enemy_alive and mission.air_report().strike.damage_done == 100, "no overkill")
	check(mission.air_report().reports == 2 and mission.complete_mission(), "second settlement")

# Controlled close-range fixture isolates surface fire from route geometry.
func surface_fire(precision: bool) -> void:
	launch(true)
	var ui: Control = load("res://scenes/main/crt_main.tscn").instantiate()
	root.add_child(ui)
	var target: Vector2 = world.ship_position_km.lerp(world.contact_position_km, 0.25)
	world.contact_position_km = target
	mission.aircraft_position_km = target
	clock.advance(1)
	if precision:
		check(mission.perform_recon(), "fresh observation")
	else:
		check(not mission.air_report().strike.precise, "identification alone gives no bonus")
	var window := 120 if precision else 45
	var expected := 40 if precision else 60
	game.set_paused(true)
	check(not mission.aircraft_attack() and mission.aircraft_bombs == 1, "pause preserves bomb")
	game.set_paused(false)
	ui._button("FlightControls/FlightActions/Attack").pressed.emit()
	check(mission.enemy_health == expected and mission.air_report().strike.suppressed == window, "strike effects")
	check("压制舰炮" in ui._archive_history() and "对海命中 1 次" in ui._archive_progress(), "archive")
	check(mission.begin_return("ship"), "return under suppression")
	clock.advance(window - 1)
	check(mission.enemy_tracking_ship and mission.ship_health == 100 and mission.air_report().strike.suppressed == 1, "tracking remains but cannot shoot")
	clock.advance(1)
	check(mission.ship_health == 80 and mission.air_report().strike.suppressed == 0, "fire resumes at deadline")
	ui.free()

func _run() -> void:
	mission = root.get_node("MissionController")
	world = root.get_node("WorldState")
	clock = root.get_node("WorldClock")
	game = root.get_node("GameManager")
	for scenario in [270928, 0, 2147483647]:
		world.scenario_seed = scenario
		compare_routes()
		if not errors.is_empty(): break
	surface_fire(false)
	surface_fire(true)
	launch()
	check(mission.air_report().strike.strikes == 0 and mission.air_report().strike.suppressed == 0, "reset")
	mission.aircraft_position_km = world.contact_position_km + Vector2(2.5, 0)
	check(mission.perform_recon() and not mission.aircraft_attack() and mission.aircraft_bombs == 1, "range gate")
	var group = mission.encounter
	check(group.strike_plan(clock.elapsed_seconds + 89.9).precise and not group.strike_plan(clock.elapsed_seconds + 90).precise, "fix expiry")
	launch()
	mission.aircraft_position_km = world.contact_position_km + Vector2(0, 8)
	mission.encounter.wing_position = world.contact_position_km + Vector2(0, 3)
	check(mission.order_wing_recon(), "wing fix order")
	clock.advance(5)
	check(mission.air_report().strike.fix_seconds == 86, "wing fix uses actual report time")
	for reason in errors: printerr("FAIL: " + reason)
	if errors.is_empty(): print("M3 strike smoke passed")
	quit(0 if errors.is_empty() else 1)
