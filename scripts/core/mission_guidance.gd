extends RefCounted

# Read-only projection of the current prototype. No task rules or resources change here.
static func project(state: Dictionary) -> Dictionary:
	var mode: String = state.get("mode", "bridge")
	var identified: bool = state.get("identified", false)
	var recovered: bool = state.get("recovered", false)
	var observed: bool = state.get("scans", 0) > 0
	var result := {"stage": "search", "title": "搜索接触", "next": "主动扫描海峡，寻找 A1。", "warning": "", "milestones": [observed, identified, state.get("launched", false), recovered, state.get("settled", false)], "can_land": false, "landing_reason": "", "return_seconds": 0.0}
	result.fire_control_hint = ""
	if mode == "bridge" and state.get("fire_control_enabled", false):
		if state.get("fire_control_assigned", false):
			var reason: String = state.get("fire_control_reason", "")
			result.fire_control_hint = "甲板炮已指派 A1；可手动射击或撤销。" if reason.is_empty() else "甲板炮已指派 A1；" + reason + "。可排除阻塞或撤销。"
			if state.get("fire_control_lead", false) and not state.get("fire_control_motion_ready", false):
				result.fire_control_hint = "提前量不足：间隔 1–45 秒复测；或切回最后观测瞄准。"
			if state.get("fire_control_locked", false):
				result.fire_control_hint = "持续照射：8 秒内复测，等待炮塔对准后手动开火；可解除照射。"
			elif str(state.get("fire_control_lock_status", "")).begins_with("失锁"):
				result.fire_control_hint = "照射已中断：扫描后重新锁定；也可按手动射界开火。"
			var impact: Dictionary = state.get("fire_control_impact", {})
			if impact.get("observed", false) and impact.get("result", "") in ["near_miss", "miss"]:
				result.fire_control_hint = "上一发未命中；参考弹着偏差，以 50 米步长校射，复测后再射击。"
			elif impact.get("observed", false) and str(impact.get("armor_outcome", "")).begins_with("未穿透"):
				result.fire_control_hint = "已命中但未穿透：尝试 AP；切换不重置装填，复测后再射击。"
			elif impact.get("observed", false) and impact.get("armor_outcome", "") == "过穿":
				result.fire_control_hint = "薄甲目标发生过穿：尝试 SAP 或 HE，等待装填后再射击。"
			if state.has("fire_control_group"):
				result.fire_control_hint = str(state.fire_control_group) + " / " + result.fire_control_hint
			if "转向" in str(state.get("contact_maneuver", "")) or "远离" in str(state.get("contact_maneuver", "")):
				result.fire_control_hint += " 目标机动：复测更新运动解；追击前留意敌方还击与返航。"
		elif identified and state.get("enemy_alive", true):
			result.fire_control_hint = "交战为可选操作：选择 A1 → 指派目标 → 甲板炮；指派不会自动开火。"
	if mode == "campaign_failed":
		result.stage = "failed"
		result.title = "指挥官失联"
		var causes := {"intercepted": "座机遭敌机连续命中。下次提前撤离或保留僚机掩护。", "fuel_exhausted": "燃油耗尽，飞机失事。", "ship_sunk_with_player_aboard": "母舰沉没，指挥官未能撤离。"}
		result.next = causes.get(state.get("death_reason", ""), "指挥官死亡，本次行动结束。") + " 可重新开始或返回主菜单。"
		if state.get("death_reason") == "ship_sunk_with_player_aboard" and not str(state.get("navigation_loss", "")).is_empty(): result.next = str(state.navigation_loss) + "，指挥官未能撤离。可重新开始或返回主菜单。"
		return result
	if mode == "settlement":
		result.stage = "complete"
		result.title = "行动完成"
		result.next = "接触已确认，指挥官安全回收。查看命令档案复盘，或返回主菜单。"
		return result
	if recovered and mode in ["bridge", "recovered"]:
		if identified:
			result.stage = "report"
			result.title = "提交任务报告"
			result.next = "识别与安全回收均已完成；点击任务结算提交报告。"
		elif mode == "bridge":
			result.stage = "identify"
			result.title = "补齐目标情报"
			result.next = "已安全回舰，但 A1 未确认；开启雷达，完成两次有效扫描后确认接触。"
		else:
			result.stage = "incomplete"
			result.title = "情报尚未完成"
			result.next = "已降落机场，但未确认 A1；当前无法在机场补做侦察。重新开始或返回菜单。"
		if state.get("repeat_available", false):
			result.next += " 可再次出击，余油和损伤保留。"
		return result
	if mode == "configuration":
		result.stage = "configure"
		result.title = "准备出击"
		result.next = "核对燃油并选择母舰保持航行或停车待命，再开始出击；可取消返回舰桥。"
		if recovered:
			result.title = "再次出击"
			result.next = state.get("launch_block", "")
			if result.next.is_empty(): result.next = "甲板就绪。可直接出击或消耗库存整备，离开配置后作业继续。"
	elif mode == "switching":
		result.stage = "transfer"
		result.title = "指挥权移交"
		result.next = "移交还需 %.1f 秒；母舰继续执行最后航行命令。可取消或等待升空。" % state.get("switch_seconds", 0.0)
	elif mode == "cockpit":
		result.stage = "return" if identified else "recon"
		result.title = "情报已确认，准备返航" if identified else "空中确认 A1"
		result.next = "点击返航，导航到母舰或友方机场；目标击沉不是本关结算条件。" if identified else "导航 A1，进入 3 km 内点击空中侦察。当前距离 %.1f km。" % state.get("contact_distance", 0.0)
	elif mode == "returning":
		result.stage = "recover"
		result.title = "返航与回收"
		var ship_distance: float = state.get("ship_distance", INF)
		var field_distance: float = state.get("airfield_distance", INF)
		var airport_selected: bool = state.get("destination", "manual") == "airfield"
		if airport_selected:
			result.can_land = field_distance <= 3.0
			result.landing_reason = "已进入机场 3 km 窗口；点击降落机场。" if result.can_land else "已选择友方机场；继续导航，距机场 %.1f km，回收窗口 3 km。" % field_distance
		elif state.get("ship_afloat", true) and ship_distance <= 2.0:
			result.can_land = state.get("ship_speed", 0.0) <= 12.0
			result.landing_reason = "已进入母舰 2 km 回收窗口；点击降落回舰。" if result.can_land else "母舰航速超过 12 kn；请求母舰停车后降落，或转往友方机场。"
		elif state.get("destination", "manual") != "ship" and field_distance <= 3.0:
			result.can_land = true
			result.landing_reason = "已进入友方机场 3 km 回收窗口；点击降落。"
		else:
			result.landing_reason = "继续导航：母舰 %.1f km / 机场 %.1f km；回收窗口分别为 2 / 3 km。" % [ship_distance, field_distance]
		if not airport_selected and ship_distance <= 2 and state.get("ship_afloat", true) and not str(state.get("deck_block", "")).is_empty():
			result.can_land = false
			result.landing_reason = state.deck_block
		result.next = result.landing_reason
		if not identified:
			result.next += " A1 未确认；可取消返航继续侦察。"
	elif identified:
		result.stage = "sortie"
		result.title = "出击并安全回收"
		result.next = "A1 已确认；本关还需一次出击与安全回收。点击配置出击，回收后提交报告。"
	elif observed:
		result.stage = "identify"
		result.title = "确认目标身份"
		result.next = "已有两次有效观测；点击确认接触，或配置飞机从空中侦察。" if state.get("scans", 0) >= 2 else "已有一次观测；再扫描并确认接触，或配置飞机从空中侦察。"
		if not state.get("contact_visible", false):
			result.next = "当前回波中断；开启雷达并调整航路复测，或出击侦察。未知目标禁止开火。"
	if state.get("airborne", false):
		var use_ship: bool = state.get("destination", "manual") != "airfield" and state.get("ship_afloat", true) and (state.get("destination", "manual") == "ship" or state.get("ship_speed", 0.0) <= 12.0)
		var distance: float = state.get("ship_distance", 0.0) if use_ship else state.get("airfield_distance", 0.0)
		var radius := 2.0 if use_ship else 3.0
		var flight_speed: float = state.get("flight_speed", 0.0) * 1.852 / 3600.0
		result.return_seconds = maxf(0.0, distance - radius) / flight_speed if flight_speed > 0.0 else INF
		var fuel: float = state.get("fuel_seconds", 0.0)
		if fuel < result.return_seconds + 120.0:
			var advice := "立即执行降落。" if result.can_land else "尽快导航%s。" % ("母舰" if use_ship else "友方机场")
			result.warning = "燃油警报：余 %.1f 分，直线回收估算 %.1f 分；%s" % [fuel / 60.0, result.return_seconds / 60.0, advice]
		elif not state.get("ship_afloat", true):
			result.warning = "母舰已沉没；立即导航友方机场并安全降落。"
		elif state.get("destination", "manual") != "airfield" and state.get("ship_speed", 0.0) > 12.0:
			result.warning = "母舰航速超过回收限制；可请求停车或转往机场。"
	elif state.get("ship_health", 100.0) <= 40.0:
		result.warning = "母舰严重受损；低速投入损管或调整航路脱离接触。"
	elif state.get("tracking", false):
		result.warning = "敌方正在追踪母舰；雷达静默不能立即消除已有追踪。"
	if mode == "bridge" and state.get("support_selected", false):
		var report: Dictionary = state.get("support_report", {})
		if not report.get("current", false):
			result.next = "B2 只保留旧观测，开启雷达并复测。"
		elif not report.get("confirmed", false):
			result.next = "复测并确认 B2。任务仍需确认 A1，重叠时再次点击切换。"
		elif not report.get("supplied", false):
			result.next = "B2 正在护航。缺员时减速至 5 kn 以内，距离 1 km 内可补给一次。"
	if state.get("propulsion_damaged", false) and mode == "bridge":
		result.next = "动力受损，限速 10 kn。可选择修复动力或保留损管队。"
	if mode in ["bridge", "configuration", "switching"] and (state.get("ship_fire", false) or state.get("ship_flooding", false)):
		result.warning = "母舰险情：%s%s；减速至 12 kn 以下，选择灭火或堵漏投入损管。" % ["火灾 " if state.get("ship_fire", false) else "", "进水" if state.get("ship_flooding", false) else ""]
	if not str(state.get("navigation_warning", "")).is_empty() and state.get("ship_afloat", true):
		if mode in ["bridge", "configuration", "switching"]:
			result.warning = state.navigation_warning
			if state.get("ship_fire", false): result.warning += " · 起火"
			if state.get("ship_flooding", false): result.warning += " · 进水"
		elif result.warning.is_empty() and state.get("navigation_grounded", false): result.warning = "母舰搁浅并已停车；可在窗口内回收，或改航机场。"
	if mode in ["cockpit", "returning"] and state.get("ship_afloat", true) and result.warning.is_empty():
		if state.get("ship_fire", false) or state.get("ship_flooding", false):
			result.warning = "母舰险情仍在持续，检查回收窗口或改降机场。"
	if mode in ["bridge", "configuration"] and result.warning.is_empty():
		if state.get("ship_route_status", "") == "interrupted": result.warning = "母舰航点中断并停车；检查浅水与岸线，重新下达安全航点。"
		elif state.get("ship_route_active", false): result.next += " 母舰正执行航点（余 %d），终点停车。" % state.get("ship_route_remaining", 1)
		elif state.get("ship_route_status", "") == "arrived": result.next += " 母舰已抵达航点并停车。"
	var air: Dictionary = state.get("air", {})
	if air.has("strike") and state.get("enemy_alive", true):
		if air.strike.suppressed > 0 and mode in ["cockpit", "returning", "bridge", "configuration"]:
			result.next += " A1 舰炮受压制，剩 %d 秒。" % air.strike.suppressed
		elif mode == "cockpit" and identified and state.get("bombs", 0) > 0:
			result.title = "已确认 A1 · 可返航或对海攻击"
			result.next = "可直接返航。2 km 内投弹可压制舰炮并迫使敌机脱离。"
			if not air.transmitted: result.next += " 3 km 内先侦察可增强打击。"
	if mode in ["cockpit", "returning"] and air.get("wing_airborne", false) and result.warning.is_empty():
		if air.get("reserve", false): result.warning = "W2 低油量返航，检查回收条件。"
		elif air.get("wing_damaged", false): result.warning = "W2 受损返舰，母舰须减速至 5 kn。"
	if air.get("waves", 0) > 0 and not air.engaged and state.get("enemy_alive", true) and mode in ["cockpit", "returning"]:
		var estimate := "约 %d 秒后可能再拦截" % air.patrol_wait if air.patrol_wait > 0 else "进入 6 km 可能再遭拦截"
		result.next += " A1 · " + estimate
	if mode in ["cockpit", "returning"] and air.get("engaged", false):
		var advice := "僚机掩护中" if air.covering else "点击僚机掩护" if air.wing else "立即脱离 A1"
		result.warning = "敌机攻击倒计时 %d 秒 · %s" % [air.seconds, advice]
		if air.has("tracks") and not air.tracks.is_empty():
			result.warning = "%s 攻击倒计时 %d 秒 · %s" % [air.tracks[0].id, air.seconds, advice]
			if air.tracks.size() > 1: result.warning += " · %s 余 %d 秒" % [air.tracks[1].id, air.tracks[1].seconds]
		if state.get("fuel_seconds", INF) < 120: result.warning += " · 低油量"
	return result
