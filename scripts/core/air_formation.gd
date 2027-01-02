extends "res://scripts/core/air_encounter.gd"

# Combined exercise. Positions are in chart km and timers in simulation seconds.
const WING_SPEED := 0.115
const SERVICE := 20.0
const WING_ENDURANCE := 1800.0
const FUEL_RESERVE := 120.0
const TERMINAL := ["landed", "airport", "lost"]
const STATES := {"follow":"伴飞", "scout":"前出侦察", "cover":"拦截中", "return":"返舰",
	"hold":"待降", "divert":"改降", "landed":"已回收", "airport":"已改降", "lost":"失事"}

const JOB_NAMES := {"fuel":"加油", "bomb":"挂弹", "repair":"抢修"}
const JOB_SECONDS := {"fuel":30, "bomb":20, "repair":60}
var stock := {"fuel":2, "bomb":1, "repair":1}
var deck_job := ""

var wing_fuel := WING_ENDURANCE
var wing_damaged := false
const FIX_LIFETIME := 90.0
var fix_until := 0.0
var suppression_until := 0.0
var strikes := 0
var strike_damage := 0.0
var reports := 0
var reserve_called := false
var wing_position := Vector2.ZERO
var wing_state := "follow"
# Absolute formation time also runs through landing and deck work.
const REGROUP := 120.0
const DIVERTED := 480.0
var ready_at := {"E1":0.0, "E2":0.0}
var waves := 0
var fighters: Array[Dictionary] = []
var deck_busy_until := 0.0
var leader_first := false
var fix_ready := false
var notices: Array[String] = []
var decoy_id := ""

func launch(origin: Vector2) -> void:
	if wing_state == "landed" and not wing_damaged and wing_fuel > FUEL_RESERVE:
		wing_state = "follow"
		wing_available = true
		reserve_called = false
	if wing_available: wing_position = origin
	scout_alerted = false
	transmitted = false
	fix_until = 0.0

func wing_return(reason: String) -> void:
	decoy_id = ""
	dispatch("return")
	notices.append(reason)

func relaunch_reason() -> String:
	if wing_state == "divert": return "等待 W2 改降机场"
	if wing_state not in TERMINAL: return "等待 W2 回收，母舰请减速至 %d kn" % (5 if wing_damaged else 12)
	if not deck_job.is_empty(): return "%s中 · 剩余 %d 秒" % [JOB_NAMES[deck_job], ceili(deck_busy_until - elapsed)]
	if deck_wait() > 0.001: return "甲板作业剩余 %d 秒" % ceili(deck_wait())
	if DECK_CYCLE - fposmod(elapsed, DECK_CYCLE) <= 5: return "整备前不足 5 秒，请等下一窗口"
	return ""

func dispatch(role: String) -> void:
	wing_available = false
	wing_state = role
	covering = role == "cover"
	if covering: decoy_id = fighters[0].id

func deck_wait() -> float:
	var first_free := maxf(elapsed, deck_busy_until)
	return first_free - elapsed + maxf(0, DECK_CLOSED - fposmod(first_free, DECK_CYCLE))

func deck_reason(speed: float) -> String:
	if deck_busy_until > elapsed:
		return "僚机占用甲板，%.0f 秒后可回收" % ceilf(deck_wait())
	return super.deck_reason(speed)

func finish(site: String) -> void:
	if site == "ship": deck_busy_until = elapsed + SERVICE
	leader_first = false
	wing_available = false
	covering = false
	_release_patrol()
	if wing_state not in TERMINAL and wing_state != "divert": wing_state = "return"

func update_wing(step: float, plane: Vector2, heading: float, target: Vector2, alive: bool,
		carrier: Vector2, afloat: bool, airport: Vector2, carrier_speed: float = 0.0) -> void:
	if wing_state in TERMINAL: return
	wing_fuel = maxf(0, wing_fuel - step)
	if wing_fuel <= 0:
		dispatch("lost")
		leader_first = false
		notices.append("W2 燃油耗尽，僚机失事")
		return
	var speed := WING_SPEED * (0.7 if wing_damaged else 1.0)
	var landing_limit := 5.0 if wing_damaged else 12.0
	var return_cost := wing_position.distance_to(carrier) / speed
	if afloat and wing_state != "divert" and wing_fuel <= return_cost + FUEL_RESERVE and not reserve_called:
		reserve_called = true
		leader_first = false
		wing_return("W2 进入返航油量，终止任务并优先返舰")
	if afloat and wing_state != "divert" and reserve_called and carrier_speed > landing_limit:
		var airport_cost := wing_position.distance_to(airport) / speed
		if airport_cost + 30 < wing_fuel:
			dispatch("divert")
			notices.append("母舰过快，低油量僚机改降机场")
	if not afloat and wing_state != "divert":
		leader_first = false
		dispatch("divert")
		notices.append("母舰失联，僚机改降机场")
	var destination := carrier
	match wing_state:
		"follow":
			destination = plane + Vector2(-1.8, 1.4).rotated(deg_to_rad(heading))
		"scout":
			if not alive or transmitted:
				wing_state = "return"
				notices.append("侦察任务结束，僚机返舰")
			else: destination = target
		"cover":
			for fighter in fighters:
				if fighter.id == decoy_id: destination = fighter.position
		"divert": destination = airport
	wing_position = wing_position.move_toward(destination, speed * step)
	if wing_state == "scout" and wing_position.distance_to(target) <= 3.0:
		fix_ready = true
		wing_state = "return"
	elif wing_state == "divert" and wing_position.distance_to(airport) <= 0.5:
		wing_state = "airport"
		notices.append("僚机已降落机场")
	elif wing_state in ["return", "hold"] and wing_position.distance_to(carrier) <= 0.5:
		if leader_first or carrier_speed > landing_limit or deck_wait() > 0.001:
			if wing_state != "hold":
				notices.append("僚机待降，母舰须减速至 %.0f kn" % landing_limit if carrier_speed > landing_limit else "僚机等待甲板")
			wing_state = "hold"
		else:
			wing_state = "landed"
			deck_busy_until = elapsed + SERVICE
			notices.append("僚机着舰，甲板占用 20 秒")

func record_fix(at: float) -> void:
	reports += 1
	fix_until = at + FIX_LIFETIME

func strike_plan(now: float) -> Dictionary:
	var precise := now < fix_until
	return {"precise":precise, "fix_seconds":maxi(0, ceili(fix_until - now)),
		"damage":60 if precise else 40, "duration":120 if precise else 45,
		"suppressed":maxi(0, ceili(suppression_until - now)), "strikes":strikes, "damage_done":strike_damage}

func resolve_strike(now: float, damage: float, duration: int) -> void:
	strikes += 1
	strike_damage += damage
	suppression_until = maxf(suppression_until, now + duration)
	_release_patrol()

func _release_patrol() -> void:
	if not engaged: return
	for fighter in fighters:
		ready_at[fighter.id] = elapsed + REGROUP
	fighters.clear()
	engaged = false
	cleared = true
	decoy_id = ""
	if covering: dispatch("return")

func _patrol_wait() -> int:
	return maxi(0, ceili(minf(ready_at.E1, ready_at.E2) - elapsed))

func _approach(plane: Vector2, distance: float) -> String:
	if distance > TRIGGER_KM:
		if wing_available and distance <= 9.0 and not scout_alerted:
			scout_alerted = true
			return "进入 9 km 窗口，可派僚机前出或保留掩护"
		return ""
	# Join only at wave start, never midway through an attack.
	for id: String in ready_at:
		if elapsed < ready_at[id]: continue
		var offset := Vector2(3, -2) if id == "E1" else Vector2(-5, 3)
		var delay := FIRST_PASS if fighters.is_empty() else 75.0
		fighters.append({"id":id, "position":plane + offset, "due":elapsed + delay})
	if fighters.is_empty(): return ""
	waves += 1
	engaged = true
	cleared = false
	interceptor = fighters[0].position
	countdown = FIRST_PASS
	var threat := "双机拦截，掩护只能引开一架" if fighters.size() == 2 else "%s 单机拦截，立即掩护或撤离" % fighters[0].id
	return "第 %d 波 · %s" % [waves, threat]

func advance(step: float, plane: Vector2, target: Vector2, alive: bool) -> String:
	elapsed += step
	var distance := plane.distance_to(target)
	if not engaged:
		return _approach(plane, distance) if alive else ""
	if distance >= BREAK_KM:
		_release_patrol()
		return "已脱离拦截，敌机约 %d 秒后可再次出动" % _patrol_wait() if alive else "已脱离拦截"
	var message := ""
	var removed := ""
	for fighter in fighters:
		var offset := Vector2(2, -1) if fighter.id == "E1" else Vector2(-3, 2)
		var aim := plane + offset * clampf((fighter.due - elapsed) / 15.0, 0, 1)
		fighter.position = fighter.position.move_toward(aim, step * 0.24)
		if covering and fighter.id == decoy_id and fighter.position.distance_to(wing_position) <= 0.7:
			removed = fighter.id
			ready_at[removed] = elapsed + DIVERTED
			wing_damaged = true
			notices.append("W2 掩护受损，航速下降，回收上限 5 kn")
			message = "%s 被引开，W2 受损返舰" % fighter.id
			dispatch("return")
			continue
		if fighter.due <= elapsed and fighter.position.distance_to(plane) <= 0.8:
			if damaged:
				destroyed = true
				return "%s 再次命中，座机失控" % fighter.id
			message = "%s 命中机翼，航速降低" % fighter.id
			damaged = true
			fighter.due = elapsed + REATTACK
	if not removed.is_empty():
		fighters = fighters.filter(func(f: Dictionary) -> bool: return f.id != removed)
		decoy_id = ""
	if fighters.is_empty():
		engaged = false
		cleared = true
		return "%s · 本波已解除" % message
	if fighters.size() > 1 and fighters[0].due > fighters[1].due: fighters.reverse()
	interceptor = fighters[0].position
	countdown = maxf(0, fighters[0].due - elapsed)
	return message

func snapshot() -> Dictionary:
	var result := super.snapshot()
	var tracks: Array[Dictionary] = []
	for fighter in fighters:
		tracks.append({"id":fighter.id, "position":fighter.position, "seconds":maxi(0, ceili(fighter.due - elapsed))})
	result.merge({"waves":waves, "patrol_wait":_patrol_wait(), "tracks":tracks, "wing_position":wing_position, "wing_status":STATES[wing_state],
		"wing_airborne":wing_state not in TERMINAL, "wing_fuel":wing_fuel,
		"wing_damaged":wing_damaged, "reserve":reserve_called, "wing_state":wing_state, "reports":reports,
		"can_recall":wing_state in ["follow", "scout", "cover"], "leader_first":leader_first,
		"busy":deck_busy_until > elapsed, "can_prioritize":not reserve_called and wing_state in ["return", "hold", "scout", "cover"]})
	return result
