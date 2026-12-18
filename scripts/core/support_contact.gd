extends RefCounted

const ID := "contact.bravo"
const SPEED_KM_S := 24.0 * 1.852 / 3600.0
const TRANSFER_KM := 1.0
const MAX_AGE := 45.0

var position := Vector2.ZERO
var heading := 0.0
var scans := 0
var observed := Vector2.ZERO
var observed_heading := 0.0
var observed_at := 0.0
var visible := false
var confirmed := false
var supplied := false
var blocked := false

func _init(origin: Vector2, chart: RefCounted) -> void:
	for direction in [Vector2.LEFT, Vector2.DOWN, Vector2.UP, Vector2.RIGHT]:
		position = origin + direction * 4.0
		if chart.can_navigate_segment(origin, position):
			return
	position = origin

func scan(origin: Vector2, chart: RefCounted, radius: float, now: float) -> String:
	var previous := visible
	visible = origin.distance_to(position) <= radius and chart.can_navigate_segment(origin, position)
	if not visible:
		return "失联" if previous else ""
	observed = position
	observed_heading = heading
	observed_at = now
	scans += 1
	return "恢复接触" if not previous and scans > 1 else "发现回波" if scans == 1 else ""

# Only this snapshot crosses into radar and detail views.
func report(now: float) -> Dictionary:
	if scans == 0: return {}
	var age := maxf(0, now - observed_at)
	return {"id": ID, "position": observed, "heading": observed_heading, "age": age,
		"current": visible and age <= MAX_AGE, "category": scans >= 2, "confirmed": confirmed}

func escort(delta: float, carrier: Vector2, chart: RefCounted) -> String:
	if not confirmed: return ""
	var distance := position.distance_to(carrier)
	var destination := position.move_toward(carrier, minf(delta * SPEED_KM_S, maxf(0, distance - 0.65)))
	var stopped: bool = not chart.can_navigate_segment(position, destination)
	if not stopped and destination != position:
		heading = wrapf(rad_to_deg((destination - position).angle()) + 90, 0, 360)
		position = destination
	if stopped == blocked: return ""
	blocked = stopped
	return "航道受阻，等待会合" if blocked else "恢复护航"
