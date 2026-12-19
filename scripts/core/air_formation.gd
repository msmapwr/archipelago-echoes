extends "res://scripts/core/air_encounter.gd"

# Combined exercise. Positions are in chart km and timers in simulation seconds.
const WING_SPEED := 0.115
const SERVICE := 20.0
const STATES := {"follow":"伴飞", "scout":"前出侦察", "cover":"拦截中", "return":"返舰",
	"hold":"待降", "divert":"改降", "landed":"已回收", "airport":"已改降"}

var wing_position := Vector2.ZERO
var wing_state := "follow"
var fighters: Array[Dictionary] = []
var deck_busy_until := 0.0
var leader_first := false
var fix_ready := false
var notices: Array[String] = []
var decoy_id := ""

func launch(origin: Vector2) -> void:
	wing_position = origin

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
	engaged = false
	fighters.clear()
	if wing_state not in ["landed", "airport", "divert"]: wing_state = "return"

func update_wing(step: float, plane: Vector2, heading: float, target: Vector2, alive: bool,
		carrier: Vector2, afloat: bool, airport: Vector2, carrier_speed: float = 0.0) -> void:
	if wing_state in ["landed", "airport"]: return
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
	wing_position = wing_position.move_toward(destination, WING_SPEED * step)
	if wing_state == "scout" and wing_position.distance_to(target) <= 3.0:
		fix_ready = true
		wing_state = "return"
	elif wing_state == "divert" and wing_position.distance_to(airport) <= 0.5:
		wing_state = "airport"
		notices.append("僚机已降落机场")
	elif wing_state in ["return", "hold"] and wing_position.distance_to(carrier) <= 0.5:
		if leader_first or carrier_speed > 12 or deck_wait() > 0.001:
			if wing_state != "hold":
				notices.append("母舰超过 12 kn，僚机待降" if carrier_speed > 12 else "僚机等待甲板")
			wing_state = "hold"
		else:
			wing_state = "landed"
			deck_busy_until = elapsed + SERVICE
			notices.append("僚机着舰，甲板占用 20 秒")

func advance(step: float, plane: Vector2, target: Vector2, alive: bool) -> String:
	if not engaged:
		var message := super.advance(step, plane, target, alive)
		if not engaged: return "进入 9 km 窗口，可派僚机前出或保留掩护" if not message.is_empty() else ""
		fighters = [{"id":"E1", "position":interceptor, "due":elapsed + FIRST_PASS},
			{"id":"E2", "position":plane + Vector2(-5, 3), "due":elapsed + 75.0}]
		return "双机拦截，掩护只能引开一架"
	elapsed += step
	if plane.distance_to(target) >= BREAK_KM:
		fighters.clear()
		engaged = false
		cleared = true
		if covering: dispatch("return")
		return "已脱离双机拦截区"
	var message := ""
	var removed := ""
	for fighter in fighters:
		var offset := Vector2(2, -1) if fighter.id == "E1" else Vector2(-3, 2)
		var aim := plane + offset * clampf((fighter.due - elapsed) / 15.0, 0, 1)
		fighter.position = fighter.position.move_toward(aim, step * 0.24)
		if covering and fighter.id == decoy_id and fighter.position.distance_to(wing_position) <= 0.7:
			removed = fighter.id
			message = "%s 被僚机引开，仍有一架敌机" % fighter.id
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
		return "已解除拦截"
	if fighters.size() > 1 and fighters[0].due > fighters[1].due: fighters.reverse()
	interceptor = fighters[0].position
	countdown = maxf(0, fighters[0].due - elapsed)
	return message

func snapshot() -> Dictionary:
	var result := super.snapshot()
	var tracks: Array[Dictionary] = []
	for fighter in fighters:
		tracks.append({"id":fighter.id, "position":fighter.position, "seconds":maxi(0, ceili(fighter.due - elapsed))})
	result.merge({"tracks":tracks, "wing_position":wing_position, "wing_status":STATES[wing_state],
		"wing_airborne":wing_state not in ["landed", "airport"], "leader_first":leader_first,
		"busy":deck_busy_until > elapsed, "can_prioritize":wing_state in ["return", "hold", "scout", "cover"]})
	return result
