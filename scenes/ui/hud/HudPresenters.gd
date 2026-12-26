extends RefCounted
## HUD 数据刷新器：词条徽章、Boss 血条与护盾、静音/连杀、技能栏槽位与 F3 调试面板。

const UI := preload("res://scenes/ui/UITheme.gd")

var _cached_am: Node = null

var _last_boss_bar_max: float = -1.0
var _last_boss_bar_val: float = -1.0
var _last_boss_lag_val: float = -1.0
var _last_boss_label_elem: int = -999
var _last_boss_hp_int: int = -1
var _last_boss_max_hp_int: int = -1

var _last_rope_inited: bool = false
var _last_rope_overheat: bool = false
var _last_rope_cd: float = -1.0
var _last_rope_nodes: int = -1
var _last_rope_hold: int = -1
var _last_rope_mode: int = -1
var _last_rope_tenth: int = -1
var _last_rope_status: String = ""
var _last_rope_corner: String = ""

var _last_dash_ratio: float = -1.0

var _last_q_inited: bool = false
var _last_q_on_cd: bool = false
var _last_q_cd: float = -1.0
var _last_q_active: int = -1
var _last_q_max: int = -1
var _last_q_elem: int = -999
var _last_q_tenth: int = -1
var _last_q_status: String = ""

var _last_e_inited: bool = false
var _last_e_on_cd: bool = false
var _last_e_cd: float = -1.0
var _last_e_charges: int = -1
var _last_e_max_charges: int = -1
var _last_e_aiming: bool = false
var _last_e_tenth: int = -1
var _last_e_status: String = ""

var _last_gem_elem: int = -999


func refresh_upgrade_badges(hud: CanvasLayer) -> void:
	var upgrade_row: HFlowContainer = hud._upgrade_row
	if upgrade_row == null:
		return
	for child in upgrade_row.get_children():
		child.queue_free()

	var seen: Dictionary = {}
	for upg in GameManager.acquired_upgrade_list:
		if upg == null or seen.has(upg.id):
			continue
		seen[upg.id] = true
		var stacks := GameManager.get_upgrade_stacks(upg.id)
		upgrade_row.add_child(UI.make_upgrade_chip(upg, stacks, false))


func refresh_boss_bar(hud: CanvasLayer) -> void:
	var boss_hp_bar: ProgressBar = hud._boss_hp_bar
	var boss_hp_lag_bar: ProgressBar = hud._boss_hp_lag_bar
	var boss_frame: Panel = hud._boss_frame
	var boss_shield_label: Label = hud._boss_shield_label
	var boss_max_hp := float(hud._boss_max_hp)
	var boss_current_hp := float(hud._boss_current_hp)
	var boss_lag_hp := float(hud._boss_hp_lag_value)
	var boss_shield_elem := int(hud._boss_shield_elem)

	if boss_hp_lag_bar != null:
		if not is_equal_approx(_last_boss_bar_max, boss_max_hp):
			boss_hp_lag_bar.max_value = boss_max_hp
		var lag_clamped := clampf(boss_lag_hp, 0.0, boss_max_hp)
		if not is_equal_approx(_last_boss_lag_val, lag_clamped):
			_last_boss_lag_val = lag_clamped
			boss_hp_lag_bar.value = lag_clamped

	if boss_hp_bar != null:
		if not is_equal_approx(_last_boss_bar_max, boss_max_hp):
			_last_boss_bar_max = boss_max_hp
			boss_hp_bar.max_value = boss_max_hp
		var boss_clamped := clampf(boss_current_hp, 0.0, boss_max_hp)
		if not is_equal_approx(_last_boss_bar_val, boss_clamped):
			_last_boss_bar_val = boss_clamped
			boss_hp_bar.value = boss_clamped

	if boss_shield_elem != int(hud._boss_fill_elem):
		hud._boss_fill_elem = boss_shield_elem
		if boss_shield_elem != ElementalComponent.Element.NONE:
			var elem_col := ElementalComponent.get_element_color(boss_shield_elem)
			if boss_hp_bar != null:
				boss_hp_bar.add_theme_stylebox_override(
					"fill",
					UI.bar_fill_style(elem_col.lerp(Color(0.5, 0.5, 0.5), 0.25))
				)
			if boss_frame != null:
				var frame_sb := UI.bar_frame_style(UI.HP_BACK)
				frame_sb.border_color = elem_col.darkened(0.2)
				boss_frame.add_theme_stylebox_override("panel", frame_sb)
		else:
			if boss_hp_bar != null:
				boss_hp_bar.add_theme_stylebox_override("fill", UI.bar_fill_style(UI.BOSS_HP))
			if boss_frame != null:
				boss_frame.add_theme_stylebox_override("panel", UI.bar_frame_style(UI.HP_BACK))

	if boss_shield_label != null:
		var elem_changed := boss_shield_elem != _last_boss_label_elem
		if boss_shield_elem != ElementalComponent.Element.NONE:
			if elem_changed:
				_last_boss_label_elem = boss_shield_elem
				var elem_name := ElementalComponent.get_element_name(boss_shield_elem)
				boss_shield_label.text = "%s盾 · 减伤65%% · 元素反应或 PERFECT 落雷破盾" % elem_name
				boss_shield_label.add_theme_font_size_override("font_size", 12)
				boss_shield_label.add_theme_color_override("font_color", ElementalComponent.get_element_color(boss_shield_elem))
		else:
			var cur_hp_int := maxi(0, int(round(boss_current_hp)))
			var max_hp_int := int(round(boss_max_hp))
			if elem_changed or cur_hp_int != _last_boss_hp_int or max_hp_int != _last_boss_max_hp_int:
				_last_boss_hp_int = cur_hp_int
				_last_boss_max_hp_int = max_hp_int
				boss_shield_label.text = "%d / %d" % [cur_hp_int, max_hp_int]
			if elem_changed:
				_last_boss_label_elem = boss_shield_elem
				boss_shield_label.add_theme_font_size_override("font_size", 11)
				boss_shield_label.add_theme_color_override("font_color", UI.TEXT_DIM)


func refresh_audio_and_streak(hud: CanvasLayer) -> void:
	if _cached_am == null or not is_instance_valid(_cached_am) or not _cached_am.is_inside_tree():
		_cached_am = hud.call("_get_audio_manager")
	var am: Node = _cached_am
	if am != null and am.has_method("is_muted"):
		hud._is_audio_muted = bool(am.call("is_muted"))

	var audio_status_label: Label = hud._audio_status_label
	var muted_int := 1 if bool(hud._is_audio_muted) else 0
	if audio_status_label != null and muted_int != int(hud._last_audio_muted):
		hud._last_audio_muted = muted_int
		var mute_k := GameManager.get_action_key_label("mute_audio", true) if GameManager != null else "M"
		if bool(hud._is_audio_muted):
			audio_status_label.text = "[%s] 静音" % mute_k
			audio_status_label.add_theme_color_override("font_color", UI.DANGER)
		else:
			audio_status_label.text = "[%s] 音效: 开" % mute_k
			audio_status_label.add_theme_color_override("font_color", UI.TEXT_DIM)

	var streak := 0
	if am != null and am.has_method("get_kill_streak"):
		streak = int(am.call("get_kill_streak"))
	var kill_streak_label: Label = hud._kill_streak_label
	if kill_streak_label != null:
		var show_streak := streak >= 2
		if kill_streak_label.visible != show_streak:
			kill_streak_label.visible = show_streak
		if show_streak:
			if streak != int(hud._last_streak):
				kill_streak_label.text = "连杀 ×%d" % streak
				if streak > int(hud._last_streak):
					var old_tw := hud._streak_tween as Tween
					if old_tw != null and old_tw.is_valid():
						old_tw.kill()
					kill_streak_label.pivot_offset = kill_streak_label.size * 0.5
					kill_streak_label.scale = Vector2(1.25, 1.25)
					var tw := hud.create_tween()
					tw.tween_property(kill_streak_label, "scale", Vector2.ONE, 0.15).set_ease(Tween.EASE_OUT)
					hud._streak_tween = tw
	hud._last_streak = streak


func refresh_skill_bar(hud: CanvasLayer, player: Node) -> void:
	var active_elem := int(hud._loaded_element)
	var q_cd := 0.0
	var q_max_cd := 3.0
	var q_active := 0
	var q_max := 3
	var e_cd := 0.0
	var e_max_cd := 4.0
	var e_aiming := false
	var e_charges := 1
	var e_max_charges := 1
	var dash_ratio := 0.0

	if player != null and is_instance_valid(player):
		var caster := player.get_node_or_null("PylonCaster") as PylonCaster
		if caster != null:
			active_elem = caster.get_current_element()
			q_cd = caster.cooldown_timer
			q_max_cd = maxf(0.01, caster.cast_cooldown)
			q_active = caster.get_active_pylon_count()
			q_max = caster.max_player_pylons
		var wind := player.get_node_or_null("WindSkillSystem") as WindSkillSystem
		if wind != null:
			e_cd = wind.cooldown_timer
			if "cooldown" in wind:
				e_max_cd = maxf(0.01, float(wind.get("cooldown")))
			e_aiming = wind.is_aiming()
			if "charges" in wind:
				e_charges = int(wind.get("charges"))
			else:
				e_charges = 1 if e_cd <= 0.01 else 0
			if "max_charges" in wind:
				e_max_charges = int(wind.get("max_charges"))
		if player.has_method("get_dash_cooldown_ratio"):
			dash_ratio = float(player.call("get_dash_cooldown_ratio"))
		var rope := player.get_node_or_null("ArcRopeSystem")
		if rope != null and "_overheat_timer" in rope:
			hud._rope_overheat_timer = float(rope.get("_overheat_timer"))
			if float(hud._rope_overheat_timer) > float(hud._rope_overheat_max):
				hud._rope_overheat_max = float(hud._rope_overheat_timer)

	if hud._slot_rope != null:
		var rope_overheat_timer := float(hud._rope_overheat_timer)
		var rope_overheat_max := float(hud._rope_overheat_max)
		var node_count := int(hud._node_count)
		var hold_int := 1 if bool(hud._hold_mode) else 0
		var overheat := rope_overheat_timer > 0.01
		var rope_cd := (rope_overheat_timer / maxf(0.01, rope_overheat_max)) if overheat else 0.0
		var rope_mode := 2 if overheat else (1 if node_count > 0 else 0)
		var rope_dirty := (
			not _last_rope_inited
			or overheat != _last_rope_overheat
			or node_count != _last_rope_nodes
			or hold_int != _last_rope_hold
			or rope_mode != _last_rope_mode
			or (overheat and not is_equal_approx(rope_cd, _last_rope_cd))
		)
		if rope_dirty:
			if overheat:
				var r_tenth := int(round(rope_overheat_timer * 10.0))
				if not _last_rope_overheat or r_tenth != _last_rope_tenth:
					_last_rope_tenth = r_tenth
					_last_rope_status = "%.1f" % rope_overheat_timer
			else:
				_last_rope_tenth = -1
				_last_rope_status = ""
			if not _last_rope_inited or node_count != _last_rope_nodes or hold_int != _last_rope_hold:
				_last_rope_corner = ("%d" % node_count) if node_count > 0 else ("常驻" if hold_int == 0 else "")
			_last_rope_inited = true
			_last_rope_overheat = overheat
			_last_rope_cd = rope_cd
			_last_rope_nodes = node_count
			_last_rope_hold = hold_int
			_last_rope_mode = rope_mode
			hud._slot_rope.call("set_state", rope_cd, _last_rope_status, _last_rope_corner, 0, 0, rope_mode, ElementalComponent.get_element_color(ElementalComponent.Element.ELECTRO))

	if hud._slot_dash != null:
		if not is_equal_approx(dash_ratio, _last_dash_ratio):
			_last_dash_ratio = dash_ratio
			hud._slot_dash.call("set_state", dash_ratio, "", "", 0, 0, 0, UI.ARC_CYAN)

	var elem_col := ElementalComponent.get_element_color(active_elem)
	if hud._slot_pylon != null:
		var q_on_cd := q_cd > 0.01
		var pylon_cd := (q_cd / q_max_cd) if q_on_cd else 0.0
		var q_dirty := (
			not _last_q_inited
			or q_on_cd != _last_q_on_cd
			or (q_on_cd and not is_equal_approx(pylon_cd, _last_q_cd))
			or q_active != _last_q_active
			or q_max != _last_q_max
			or active_elem != _last_q_elem
		)
		if q_dirty:
			if q_on_cd:
				var q_tenth := int(round(q_cd * 10.0))
				if not _last_q_on_cd or q_tenth != _last_q_tenth:
					_last_q_tenth = q_tenth
					_last_q_status = "%.1f" % q_cd
			else:
				_last_q_tenth = -1
				_last_q_status = ""
			_last_q_inited = true
			_last_q_on_cd = q_on_cd
			_last_q_cd = pylon_cd
			_last_q_active = q_active
			_last_q_max = q_max
			_last_q_elem = active_elem
			hud._slot_pylon.call("set_state", pylon_cd, _last_q_status, "", q_active, q_max, 0, elem_col)

	if hud._slot_wind != null:
		var e_on_cd := (e_charges <= 0 and e_cd > 0.01)
		var wind_cd := (e_cd / e_max_cd) if e_on_cd else 0.0
		var e_dirty := (
			not _last_e_inited
			or e_on_cd != _last_e_on_cd
			or (e_on_cd and not is_equal_approx(wind_cd, _last_e_cd))
			or e_charges != _last_e_charges
			or e_max_charges != _last_e_max_charges
			or e_aiming != _last_e_aiming
		)
		if e_dirty:
			if e_on_cd:
				var e_tenth := int(round(e_cd * 10.0))
				if not _last_e_on_cd or e_tenth != _last_e_tenth:
					_last_e_tenth = e_tenth
					_last_e_status = "%.1f" % e_cd
			else:
				_last_e_tenth = -1
				_last_e_status = ""
			_last_e_inited = true
			_last_e_on_cd = e_on_cd
			_last_e_cd = wind_cd
			_last_e_charges = e_charges
			_last_e_max_charges = e_max_charges
			_last_e_aiming = e_aiming
			var wind_pips_filled := e_charges if e_max_charges > 1 else 0
			var wind_pips_total := e_max_charges if e_max_charges > 1 else 0
			var wind_mode := 1 if e_aiming else 0
			hud._slot_wind.call("set_state", wind_cd, _last_e_status, "", wind_pips_filled, wind_pips_total, wind_mode, ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO))

	if active_elem != _last_gem_elem:
		_last_gem_elem = active_elem
		for entry in hud._elem_gems:
			var gem: Control = entry["gem"]
			if gem != null:
				gem.call("set_active", int(entry["id"]) == active_elem)

	if hud._elem_name_label != null and active_elem != int(hud._last_elem_shown):
		hud._last_elem_shown = active_elem
		hud._elem_name_label.text = ElementalComponent.get_element_name(active_elem)
		hud._elem_name_label.add_theme_color_override("font_color", elem_col)


func refresh_debug_panel(hud: CanvasLayer, tree: SceneTree) -> void:
	var debug_label: Label = hud._debug_label
	if debug_label == null:
		return
	var bridge_count := PylonLinkManager.get_active_bridge_count()
	var min_gap := float(hud._min_gap)
	var gap_str := "%.1f px" % min_gap if min_gap >= 0.0 else "--"
	var god_str := "ON" if GameManager.god_mode else "OFF"
	var pool_summary := "未挂载 ObjectPool"
	var scene := tree.current_scene if tree != null else null
	if scene != null:
		var pool := scene.get_node_or_null("ObjectPool") as ObjectPool
		if pool != null:
			var stats := pool.get_stats()
			pool_summary = "Active: %d | Pooled: %d | Hits: %d | Misses: %d" % [
				int(stats.get("total_active", 0)),
				int(stats.get("total_pooled", 0)),
				int(stats.get("hits", 0)),
				int(stats.get("misses", 0)),
			]

	var vfx_summary := "未挂载 VFXManager"
	if tree != null and tree.root != null:
		var vfx_mgr := tree.root.get_node_or_null("VFXManager")
		if vfx_mgr != null and vfx_mgr.has_method("get_debug_stats"):
			var vfx_stats: Dictionary = vfx_mgr.call("get_debug_stats")
			vfx_summary = "FX: %d (峰值 %d) | Decal: %d/24 (峰值 %d) | Shard: %d/96 (峰值 %d) | Ring: %d/18" % [
				int(vfx_stats.get("active_fx", 0)),
				int(vfx_stats.get("peak_fx", 0)),
				int(vfx_stats.get("active_decals", 0)),
				int(vfx_stats.get("peak_decals", 0)),
				int(vfx_stats.get("active_shards", 0)),
				int(vfx_stats.get("peak_shards", 0)),
				int(vfx_stats.get("active_burst_rings", 0)),
			]

	var juice_summary := "未挂载 GameManager"
	if GameManager != null and GameManager.has_method("is_hitstop_active"):
		var hs_str := "T%d" % int(GameManager.call("get_hitstop_tier")) if bool(GameManager.call("is_hitstop_active")) else "OFF"
		var cin_str := str(GameManager.call("get_cinematic_label")) if bool(GameManager.call("is_cinematic_active")) else "OFF"
		if cin_str.is_empty() and bool(GameManager.call("is_cinematic_active")):
			cin_str = "ON"
		var cin_cd := float(GameManager.call("get_cinematic_cooldown"))
		var zoom_mult := 1.0
		if scene != null and scene.has_method("get_camera_director"):
			var dir_obj: Variant = scene.call("get_camera_director")
			if dir_obj != null and dir_obj.has_method("get_effective_zoom_mult"):
				zoom_mult = float(dir_obj.call("get_effective_zoom_mult"))
		juice_summary = "TS: %.2f | 卡肉: %s | 特写: %s (CD %.1fs) | 缩放: %.2fx" % [
			Engine.time_scale,
			hs_str,
			cin_str,
			cin_cd,
			zoom_mult,
		]

	debug_label.text = (
		"【F3 调试与性能面板】 FPS: %d | 节点: %d/%d | God[F2]: %s\n" % [Engine.get_frames_per_second(), int(hud._node_count), int(hud._max_nodes), god_str]
		+ "转向角: %.1f° | 最小缺口: %s | 圆度 Q: %.3f\n" % [float(hud._turning_deg), gap_str, float(hud._last_circularity)]
		+ "最近闭环: %s\n" % str(hud._last_loop_summary)
		+ "通道: %d | 反应: %d (%s) | 月雷: %d\n" % [bridge_count, int(hud._reaction_count), str(hud._last_reaction_name), int(hud._lunar_count)]
		+ "ObjectPool -> %s\n" % pool_summary
		+ "VFX池 -> %s\n" % vfx_summary
		+ "打击感 -> %s" % juice_summary
	)
