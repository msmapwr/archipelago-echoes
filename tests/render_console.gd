extends SceneTree

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	# Process-local display fixtures; never write preferences or tutorial progress.
	var resolution := OS.get_environment("CONSOLE_CAPTURE_RESOLUTION").split("x")
	if resolution.size() == 2:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		root.size = Vector2i(int(resolution[0]), int(resolution[1]))
	RenderingServer.global_shader_parameter_set("crt_effect_strength", 0.25 if OS.get_environment("CONSOLE_CAPTURE_WEAK_CRT") == "1" else 1.0)
	root.get_node("UserSettings").tutorial_completed = false # Capture named preparation pages independently of local profile.
	root.get_node("UserSettings").skip_tutorial_by_default = false # Explicit training fixture.
	var shell: Control = load("res://scenes/main/console_shell.tscn").instantiate()
	root.add_child(shell)
	var capture_mode := OS.get_environment("CONSOLE_CAPTURE_MODE")
	if capture_mode == "startup-error":
		root.get_node("DataManager").errors.append("res://data/ships/escort_carrier.tres: missing resource")
		shell._check_startup()
	if capture_mode in ["preparation", "settings", "generation", "tutorial", "background"]:
		shell.get_node("StartButton").emit_signal("pressed")
		var count := 1 if capture_mode == "settings" else 5 if capture_mode == "generation" else 3 if capture_mode == "tutorial" else 2 if capture_mode == "background" else 4
		for step in range(count):
			if shell.get_node("GameCRTSlot/Preparation").stage == "tutorial":
				shell.get_node("GameCRTSlot/Preparation").tutorial.skip()
			shell.get_node("GameCRTSlot/Preparation").advance()
		if capture_mode == "tutorial":
			var trainer: Control = shell.get_node("GameCRTSlot/Preparation").tutorial
			trainer.perform("scan")
			trainer.perform("select")
		await create_timer(0.7, true).timeout
	elif capture_mode in ["harbor", "harbor-east", "game", "chart-wide", "chart-stale", "chart-silent", "ship-route", "ship-route-arrived", "ship-route-queue", "ship-route-queue-mid", "shoal-warning", "grounding", "wreck", "harbor-impact", "dual", "damage", "archive", "fire-control", "fire-archive", "lead-control", "lead-archive", "projectile", "splash", "splash-archive", "lock-control", "ammo-impact", "groups-control", "groups-archive", "enemy-withdrawal", "library", "guide-return", "sortie", "intercept", "formation", "strike", "relaunch", "dual-old", "flight-nav"]:
		shell.get_node("StartButton").emit_signal("pressed")
		if capture_mode in ["dual", "dual-old", "formation", "strike", "relaunch"]: shell.get_node("GameCRTSlot/Preparation").dual_toggle.button_pressed = true
		for step in range(7):
			if shell.get_node("GameCRTSlot/Preparation").stage == "tutorial":
				shell.get_node("GameCRTSlot/Preparation").tutorial.skip()
			shell.get_node("GameCRTSlot/Preparation").advance()
		var harbor: Control = shell.get_node("GameCRTSlot/Harbor")
		if capture_mode in ["harbor", "harbor-east", "harbor-impact"]:
			harbor.navigation.cast_off()
			harbor.navigation.set_command(0.0, 6.0)
			harbor.advance_navigation(30.0)
			if capture_mode == "harbor-east":
				harbor.navigation.set_command(90.0, 0.0)
			harbor.toggle_pause()
			if capture_mode == "harbor-impact":
				harbor.navigation.set_command(270, 10)
				harbor.advance_navigation(160)
			harbor.set_process(false)
		else:
			harbor.navigation.cast_off()
			harbor.navigation.set_command(0.0, 10.0)
			harbor.advance_navigation(400.0)
		if capture_mode == "dual":
			var bridge: Control = shell.get_node("GameCRTSlot").get_child(0)
			bridge._on_contact_selected("contact.bravo")
			bridge._button("RadarActions/Identify").emit_signal("pressed")
		if capture_mode == "damage":
			var world: Node = root.get_node("WorldState")
			var clock: Node = root.get_node("WorldClock")
			var mission: Node = root.get_node("MissionController")
			world.set_ship_command(42.0, 22.0)
			clock.advance(1000.0)
			world.set_ship_command(42.0, 0.0)
			clock.advance(10.0)
			mission.start_damage_control()
		if capture_mode == "guide-return":
			var mission: Node = root.get_node("MissionController")
			mission.prepare_sortie()
			mission.launch_sortie()
			root.get_node("WorldClock").advance(5)
			mission.begin_return()
			mission.aircraft_fuel_seconds = 110
			shell.get_node("GameCRTSlot").get_child(0)._refresh_ui()
		if capture_mode == "archive":
			shell.get_node("GameCRTSlot").get_child(0).toggle_archive()
		if capture_mode in ["fire-control", "fire-archive", "lead-control", "lead-archive", "projectile", "splash", "splash-archive", "lock-control", "ammo-impact", "groups-control", "groups-archive", "enemy-withdrawal"]:
			var main: Control = shell.get_node("GameCRTSlot").get_child(0)
			var mission: Node = root.get_node("MissionController")
			var world: Node = root.get_node("WorldState")
			world.set_ship_command(42, 22)
			root.get_node("WorldClock").advance(1000)
			world.set_ship_command(42, 0)
			mission.scan()
			mission.identify_contact()
			main._on_contact_selected(mission.CONTACT_ID)
			main.assign_target_button.emit_signal("pressed")
			if capture_mode in ["lead-control", "lead-archive", "projectile", "splash", "splash-archive", "lock-control", "ammo-impact", "groups-control", "groups-archive", "enemy-withdrawal"]:
				root.get_node("WorldClock").advance(30)
				mission.scan()
				mission.set_fire_control_aim_mode("lead")
			if capture_mode == "enemy-withdrawal":
				mission.set_ammunition("ammo.ap")
				for shot in range(2):
					if shot == 1:
						root.get_node("WorldClock").advance(30)
						mission.scan()
					mission.fire_ship_gun()
					root.get_node("WorldClock").advance(mission.projectiles[0].flight_seconds + 0.01)
				root.get_node("WorldClock").advance(12)
				mission.scan()
			if capture_mode == "lock-control":
				mission.set_fire_control_lock(true)
				root.get_node("WorldClock").advance(1)
			if capture_mode == "ammo-impact":
				mission.set_ammunition("ammo.he")
				mission.fire_ship_gun()
				root.get_node("WorldClock").advance(mission.projectiles[0].flight_seconds + 0.01)
			if capture_mode in ["groups-control", "groups-archive"]:
				mission.fire_ship_gun()
				world.set_ship_command(222, 0)
				mission.select_gun_group("aft")
				mission.set_ammunition("ammo.he")
				mission.fire_ship_gun()
				root.get_node("WorldClock").advance(1)
				if capture_mode == "groups-archive":
					main.toggle_archive()
					main.archive.select_tab(3)
			if capture_mode in ["projectile", "splash", "splash-archive"]:
				for step in range(3): mission.adjust_fire_control_correction("long")
				mission.fire_ship_gun()
				root.get_node("WorldClock").advance(mission.projectiles[0].flight_seconds * 0.5 if capture_mode == "projectile" else mission.projectiles[0].flight_seconds + 0.01)
				if capture_mode == "splash-archive":
					main.toggle_archive()
					main.archive.select_tab(3)
					await process_frame
					await process_frame
					main.archive.scroll.scroll_vertical = 100000
			if capture_mode in ["fire-archive", "lead-archive"]:
				main._button("RadarActions/Fire").emit_signal("pressed")
				main.toggle_archive()
				main.archive.select_tab(3)
		if capture_mode == "library":
			shell.get_node("GameCRTSlot").get_child(0).toggle_unit_library()
		if capture_mode == "sortie":
			root.get_node("MissionController").prepare_sortie()
			root.get_node("MissionController").set_sortie_ship_standby(true)
		if capture_mode == "dual-old":
			var mission: Node = root.get_node("MissionController")
			mission.support.position = root.get_node("WorldState").contact_position_km
			mission.scan()
			shell.get_node("GameCRTSlot").get_child(0)._on_contact_selected("contact.bravo")
			mission.support.position = root.get_node("WorldState").map.islands[0].center
			mission.scan()
			mission._start_ship_emergency("fire")
			root.get_node("WorldClock").advance(2)
		if capture_mode == "relaunch":
			var mission: Node = root.get_node("MissionController")
			var clock: Node = root.get_node("WorldClock")
			mission.prepare_sortie()
			mission.set_air_exercise(true)
			mission.set_sortie_ship_standby(true)
			mission.launch_sortie()
			clock.advance(5)
			mission.recall_wing()
			var chart: Node = root.get_node("WorldState")
			mission.aircraft_position_km = chart.contact_position_km
			clock.advance(1)
			mission.begin_return("ship")
			mission.aircraft_position_km = chart.ship_position_km
			clock.advance(54)
			if not mission.land_aircraft("ship") or not mission.prepare_sortie():
				printerr("Failed to prepare next sortie")
				quit(1)
				return
		if capture_mode in ["intercept", "formation", "strike"]:
			var mission: Node = root.get_node("MissionController")
			mission.prepare_sortie()
			mission.set_air_exercise(true)
			mission.set_sortie_ship_standby(true)
			mission.launch_sortie()
			var clock: Node = root.get_node("WorldClock")
			clock.advance(5)
			for step in range(360):
				clock.advance(1)
				if mission.air_report().engaged: break
			if not mission.air_report().engaged:
				printerr("No interceptor")
				quit(1)
				return
			if capture_mode == "strike":
				mission.order_cover()
				for step in range(80):
					clock.advance(1)
					if mission.aircraft_position_km.distance_to(root.get_node("WorldState").contact_position_km) <= 3:
						mission.perform_recon()
						break
				if not mission.air_report().strike.precise:
					printerr("No strike fix")
					quit(1)
					return
		if capture_mode == "flight-nav":
			var mission: Node = root.get_node("MissionController")
			mission.prepare_sortie()
			mission.set_sortie_ship_standby(true)
			mission.launch_sortie()
			root.get_node("WorldClock").advance(5)
			mission.set_aircraft_waypoint(mission.aircraft_position_km + Vector2(8, -8))
			root.get_node("WorldClock").advance(70)
		if capture_mode.begins_with("chart-"):
			var main: Control = shell.get_node("GameCRTSlot").get_child(0)
			var mission: Node = root.get_node("MissionController")
			mission.scan()
			main._on_contact_selected(mission.CONTACT_ID)
			if capture_mode in ["chart-stale", "chart-silent"]: root.get_node("WorldClock").advance(45)
			if capture_mode == "chart-silent": mission.set_radar_emitting(false)
			main._refresh_ui()
			if capture_mode == "chart-wide": main.radar.set_display_range(100)
		if capture_mode in ["ship-route", "ship-route-arrived"]:
			var world: Node = root.get_node("WorldState")
			var main: Control = shell.get_node("GameCRTSlot").get_child(0)
			main.ship_route_button.button_pressed = true
			root.get_node("MissionController").set_ship_waypoint(world.ship_position_km + Vector2(7, 0))
			if capture_mode == "ship-route-arrived": root.get_node("WorldClock").advance(1500)
			main._refresh_ui()
		if capture_mode in ["ship-route-queue", "ship-route-queue-mid"]:
			var world: Node = root.get_node("WorldState")
			var main: Control = shell.get_node("GameCRTSlot").get_child(0)
			var island: Dictionary = world.map.islands[0]
			var margin: float = island.radius_km + 3
			world.ship_position_km = island.center - Vector2(margin, 0)
			world.ship_position_changed.emit(world.ship_position_km)
			main.ship_route_button.button_pressed = true
			root.get_node("MissionController").set_ship_waypoint(island.center + Vector2(-margin, -margin))
			root.get_node("MissionController").set_ship_waypoint(island.center + Vector2(margin, -margin), true)
			root.get_node("MissionController").set_ship_waypoint(island.center + Vector2(margin, 0), true)
			if capture_mode == "ship-route-queue-mid": root.get_node("WorldClock").advance(margin * 1.5 / (world.ship_speed_knots * world.KNOT_TO_KM_PER_SECOND))
			main._refresh_ui()
		if capture_mode in ["shoal-warning", "grounding", "wreck"]:
			var world: Node = root.get_node("WorldState")
			var island: Dictionary = world.map.islands[0]
			world.ship_position_km = island.center - Vector2(island.radius_km + 0.35, 0)
			world.set_ship_command(90, 22 if capture_mode == "wreck" else 8)
			if capture_mode != "shoal-warning": root.get_node("WorldClock").advance(200)
			world.ship_position_changed.emit(world.ship_position_km)
			shell.get_node("GameCRTSlot").get_child(0)._refresh_ui()
		paused = true
	else:
		await create_timer(2.3, true).timeout
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var output := OS.get_environment("CONSOLE_CAPTURE_PATH")
	if output.is_empty():
		printerr("Set CONSOLE_CAPTURE_PATH to an absolute PNG path")
		quit(1)
		return
	var result := root.get_texture().get_image().save_png(output)
	if result != OK:
		printerr("Console capture failed: %d" % result)
		quit(1)
		return
	print("Console capture saved: " + output)
	quit(0)
