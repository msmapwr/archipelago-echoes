extends RefCounted

# The exercise is opt-in. All timers use elapsed airborne simulation seconds.
const FIRST_PASS := 30.0
const REATTACK := 60.0
const TRIGGER_KM := 6.0
const BREAK_KM := 10.0
const DECK_CYCLE := 120.0
const DECK_CLOSED := 30.0

var elapsed := 0.0
var engaged := false
var cleared := false
var damaged := false
var destroyed := false
var wing_available := true
var covering := false
var scout_alerted := false
var transmitted := false
var countdown := FIRST_PASS
var interceptor := Vector2.ZERO

func deck_wait() -> float:
	return maxf(0, DECK_CLOSED - fposmod(elapsed, DECK_CYCLE))

func deck_reason(speed: float) -> String:
	if damaged and speed > 5.0: return "机翼受损，母舰须减速至 5 kn 或改降机场"
	if deck_wait() > 0.001: return "甲板整备中，%.0f 秒后可回收，或改降机场" % ceilf(deck_wait())
	return ""

func advance(step: float, plane: Vector2, target: Vector2, alive: bool) -> String:
	elapsed += step
	if cleared: return ""
	var distance := plane.distance_to(target)
	if not engaged:
		if not alive: return ""
		if distance > TRIGGER_KM:
			if wing_available and distance <= 9.0 and not scout_alerted:
				scout_alerted = true
				return "进入僚机侦察范围，可立即回传或保留掩护"
			return ""
		engaged = true
		interceptor = plane + Vector2(3, -2)
		return "敌机接近，30 秒后攻击。派僚机掩护或脱离 A1"
	if distance >= BREAK_KM:
		engaged = false
		cleared = true
		covering = false
		return "已脱离拦截区"
	countdown -= step
	interceptor = interceptor.move_toward(plane, step * 0.15)
	if countdown > 0.00001: return ""
	if covering:
		engaged = false
		cleared = true
		covering = false
		return "僚机引开敌机，脱离编队返航"
	if damaged:
		destroyed = true
		return "座机遭第二次命中，失去控制"
	damaged = true
	countdown = REATTACK
	interceptor = plane + Vector2(-4, 2)
	return "机翼受损，航速降低。立即请求掩护或撤离"

func snapshot() -> Dictionary:
	return {"engaged":engaged, "seconds":ceili(countdown), "position":interceptor if engaged else Vector2.ZERO,
		"damaged":damaged, "wing":wing_available, "covering":covering, "cleared":cleared,
		"closes":ceili(DECK_CYCLE - fposmod(elapsed, DECK_CYCLE)), "wait":ceili(deck_wait()), "transmitted":transmitted}
