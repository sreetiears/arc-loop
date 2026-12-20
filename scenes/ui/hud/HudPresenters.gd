extends RefCounted
## HUD 数据刷新器：词条徽章、Boss 血条与护盾、静音/连杀、技能栏槽位与 F3 调试面板。

const UI := preload("res://scenes/ui/UITheme.gd")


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
	var boss_frame: Panel = hud._boss_frame
	var boss_shield_label: Label = hud._boss_shield_label
	var boss_max_hp := float(hud._boss_max_hp)
	var boss_current_hp := float(hud._boss_current_hp)
	var boss_shield_elem := int(hud._boss_shield_elem)

	if boss_hp_bar != null:
		boss_hp_bar.max_value = boss_max_hp
		boss_hp_bar.value = clampf(boss_current_hp, 0.0, boss_max_hp)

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
		if boss_shield_elem != ElementalComponent.Element.NONE:
			var elem_name := ElementalComponent.get_element_name(boss_shield_elem)
			boss_shield_label.text = "%s盾 · 减伤65%% · 元素反应或 PERFECT 落雷破盾" % elem_name
			boss_shield_label.add_theme_font_size_override("font_size", 12)
			boss_shield_label.add_theme_color_override("font_color", ElementalComponent.get_element_color(boss_shield_elem))
		else:
			boss_shield_label.text = "%d / %d" % [maxi(0, int(round(boss_current_hp))), int(round(boss_max_hp))]
			boss_shield_label.add_theme_font_size_override("font_size", 11)
			boss_shield_label.add_theme_color_override("font_color", UI.TEXT_DIM)


func refresh_audio_and_streak(hud: CanvasLayer) -> void:
	var am: Node = hud.call("_get_audio_manager")
	if am != null and am.has_method("is_muted"):
		hud._is_audio_muted = bool(am.call("is_muted"))

	var audio_status_label: Label = hud._audio_status_label
	var muted_int := 1 if bool(hud._is_audio_muted) else 0
	if audio_status_label != null and muted_int != int(hud._last_audio_muted):
		hud._last_audio_muted = muted_int
		if bool(hud._is_audio_muted):
			audio_status_label.text = "[M] 静音"
			audio_status_label.add_theme_color_override("font_color", UI.DANGER.darkened(0.15))
		else:
			audio_status_label.text = "[M] 音效: 开"
			audio_status_label.add_theme_color_override("font_color", UI.TEXT_FAINT)

	var streak := 0
	if am != null and am.has_method("get_kill_streak"):
		streak = int(am.call("get_kill_streak"))
	var kill_streak_label: Label = hud._kill_streak_label
	if kill_streak_label != null:
		kill_streak_label.visible = streak >= 2
		if streak >= 2:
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
		var hold_mode := bool(hud._hold_mode)
		var overheat := rope_overheat_timer > 0.01
		var rope_cd := (rope_overheat_timer / maxf(0.01, rope_overheat_max)) if overheat else 0.0
		var rope_status := ("%.1f" % rope_overheat_timer) if overheat else ""
		var rope_corner := ("%d" % node_count) if node_count > 0 else ("常驻" if not hold_mode else "")
		var rope_mode := 2 if overheat else (1 if node_count > 0 else 0)
		hud._slot_rope.call("set_state", rope_cd, rope_status, rope_corner, 0, 0, rope_mode, ElementalComponent.get_element_color(ElementalComponent.Element.ELECTRO))

	if hud._slot_dash != null:
		hud._slot_dash.call("set_state", dash_ratio, "", "", 0, 0, 0, UI.TEXT)

	var elem_col := ElementalComponent.get_element_color(active_elem)
	if hud._slot_pylon != null:
		var pylon_cd := (q_cd / q_max_cd) if q_cd > 0.01 else 0.0
		var pylon_status := ("%.1f" % q_cd) if q_cd > 0.01 else ""
		hud._slot_pylon.call("set_state", pylon_cd, pylon_status, "", q_active, q_max, 0, elem_col)

	if hud._slot_wind != null:
		var wind_cd := (e_cd / e_max_cd) if (e_charges <= 0 and e_cd > 0.01) else 0.0
		var wind_status := ("%.1f" % e_cd) if (e_charges <= 0 and e_cd > 0.01) else ""
		var wind_pips_filled := e_charges if e_max_charges > 1 else 0
		var wind_pips_total := e_max_charges if e_max_charges > 1 else 0
		var wind_mode := 1 if e_aiming else 0
		hud._slot_wind.call("set_state", wind_cd, wind_status, "", wind_pips_filled, wind_pips_total, wind_mode, ElementalComponent.get_element_color(ElementalComponent.Element.ANEMO))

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

	debug_label.text = (
		"【F3 调试与性能面板】 FPS: %d | 节点: %d/%d | God[F2]: %s\n" % [Engine.get_frames_per_second(), int(hud._node_count), int(hud._max_nodes), god_str]
		+ "转向角: %.1f° | 最小缺口: %s | 圆度 Q: %.3f\n" % [float(hud._turning_deg), gap_str, float(hud._last_circularity)]
		+ "最近闭环: %s\n" % str(hud._last_loop_summary)
		+ "通道: %d | 反应: %d (%s) | 月雷: %d\n" % [bridge_count, int(hud._reaction_count), str(hud._last_reaction_name), int(hud._lunar_count)]
		+ "ObjectPool -> %s\n" % pool_summary
		+ "VFX池 -> %s" % vfx_summary
	)
