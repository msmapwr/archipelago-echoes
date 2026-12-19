extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var mission: Node = root.get_node("MissionController")
	var clock: Node = root.get_node("WorldClock")
	var world: Node = root.get_node("WorldState")
	var started := Time.get_ticks_msec()
	for seed_value in [0, 270928, 2147483647]:
		for attempt in range(3):
			world.scenario_seed = seed_value
			if not mission.restart_scenario(true) or mission.support.confirmed or mission.repair_teams != 2 or not clock.set_time_scale(50):
				quit(1)
				return
			mission.scan()
			if not mission.identify_contact("contact.bravo"):
				quit(1)
				return
			for tick in range(720):
				clock._physics_process(0.1)
				if tick % 6 == 0: mission.scan()
			if clock.elapsed_seconds != 3600 or not mission.support.position.is_finite() or not world.map.is_water(world.contact_position_km) or not root.get_node("GameManager").ship_afloat:
				printerr("FAIL: endurance seed ", seed_value)
				quit(1)
				return
	print("M2 endurance smoke passed: 9 simulated hours, ms=", Time.get_ticks_msec() - started)
	quit(0)
