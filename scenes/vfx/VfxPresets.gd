extends RefCounted
## VFX 预设编排库：元素反应爆发、敌人死亡、玩家冲刺残影、破盾与断线特效。

const VfxDecalNode := preload("res://scenes/vfx/VfxDecalNode.gd")
const VfxShardNode := preload("res://scenes/vfx/VfxShardNode.gd")


static func spawn_reaction_burst(vfx: Node, world: Node2D, world_pos: Vector2, reaction_id: String, color: Color, _target: Node = null) -> void:
	match reaction_id:
		"overload", "pylon_pyro_normal", "pylon_pyro_ult", "nuclear_overload", "vaporize_overload":
			var is_ult := (reaction_id == "pylon_pyro_ult" or reaction_id == "nuclear_overload")
			var is_vap_over := (reaction_id == "vaporize_overload")
			var fill_col := Color(1.0, 0.56, 0.24, 0.94) if is_vap_over else Color(1.0, 0.44, 0.16, 0.94)
			var core_col := Color(1.0, 0.88, 0.36, 0.98)
			var star_pts := 10 if is_ult else (9 if is_vap_over else 8)
			var end_r := 68.0 if is_ult else (52.0 if is_vap_over else 46.0)
			var dur := 0.38 if is_ult else 0.30

			var burst: Node2D = vfx._acquire_burst_ring(world)
			if burst != null:
				burst.call("setup_star_burst", world_pos, 14.0, end_r, fill_col, core_col, star_pts, dur, 8)

			var smoke_col := Color(0.95, 0.40, 0.20, 0.78) if not is_vap_over else Color(0.96, 0.74, 0.56, 0.78)
			vfx.spawn_burst_ring(world_pos, 12.0, end_r * 1.15, smoke_col, dur + 0.04, 1.0, 7, false)

			var spark_count := 6 if is_ult else 4
			for i in range(spark_count):
				var ang := (TAU / float(spark_count)) * float(i) + randf_range(-0.3, 0.3)
				var col_s := Color(1.0, 0.76, 0.28, 0.96) if (i % 2 == 0) else Color(1.0, 0.42, 0.18, 0.95)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 8.0,
					Vector2.from_angle(ang) * randf_range(135.0, 230.0 if is_ult else 195.0),
					randf_range(4.2, 6.2),
					col_s,
					randf_range(0.24, 0.34),
					VfxShardNode.Shape.SPARK,
					6.2,
					0.0,
					8
				)

			if is_ult:
				vfx.spawn_scorch_decal(world_pos, 48.0, Color(0.10, 0.08, 0.10, 0.72), 4.0)

		"superconduct", "freeze", "shatter", "permafrost_shatter", "pylon_cryo_normal", "pylon_cryo_ult":
			var is_ult_ice := (reaction_id == "pylon_cryo_ult" or reaction_id == "permafrost_shatter")
			var is_superconduct := (reaction_id == "superconduct")
			var is_cryo_pylon_normal := (reaction_id == "pylon_cryo_normal")
			var ice_col := Color(0.70, 0.86, 1.0, 0.95) if is_superconduct else Color(0.56, 0.90, 1.0, 0.95)
			var end_r_ice := 46.0
			if reaction_id == "pylon_cryo_ult":
				end_r_ice = 112.0
			elif is_cryo_pylon_normal:
				end_r_ice = 92.0
			elif is_superconduct:
				end_r_ice = 84.0
			elif is_ult_ice:
				end_r_ice = 64.0
			var dur_ice := 0.36 if (is_ult_ice or is_superconduct or is_cryo_pylon_normal) else 0.30

			var hex_ring: Node2D = vfx._acquire_burst_ring(world)
			if hex_ring != null:
				hex_ring.call("setup_ice_hex", world_pos, 14.0, end_r_ice, ice_col, dur_ice, 8)

			if is_superconduct:
				# 与 125px 超导寒雾破甲范围对齐的外圈霜电波 + 1 道短促霜紫电弧
				vfx.spawn_burst_ring(world_pos, 22.0, 122.0, Color(0.72, 0.78, 1.0, 0.72), 0.34, 1.0, 7, false)
				var sc_ang := randf_range(0.0, TAU)
				var sc_dir := Vector2.from_angle(sc_ang)
				vfx.spawn_fractal_arc(world_pos - sc_dir * 24.0, world_pos + sc_dir * 34.0, Color(0.76, 0.66, 1.0, 0.94), 0.16, 1.9, 8.5, 8)
			elif is_cryo_pylon_normal:
				vfx.spawn_burst_ring(world_pos, 24.0, 155.0, Color(0.58, 0.88, 1.0, 0.66), 0.36, 1.0, 7, false)
			elif reaction_id == "pylon_cryo_ult":
				vfx.spawn_burst_ring(world_pos, 30.0, 212.0, Color(0.50, 0.92, 1.0, 0.76), 0.42, 1.0, 7, false)

			var spd_mult := 1.28 if (reaction_id == "shatter" or reaction_id == "permafrost_shatter" or is_ult_ice) else 1.0
			for i in range(6):
				var ang := (TAU / 6.0) * float(i) + randf_range(-0.22, 0.22)
				var c_col := ice_col if (i % 2 == 0) else Color(0.88, 0.96, 1.0, 0.96)
				if is_superconduct and i % 3 == 0:
					c_col = Color(0.74, 0.64, 1.0, 0.94)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 8.0,
					Vector2.from_angle(ang) * randf_range(120.0, 190.0) * spd_mult,
					randf_range(4.5, 6.8),
					c_col,
					randf_range(0.28, 0.40),
					VfxShardNode.Shape.CRYSTAL,
					5.5,
					randf_range(-9.0, 9.0),
					8
				)

		"electro_charged":
			var arc_count := randi_range(2, 3)
			var ec_col := Color(0.74, 0.52, 1.0, 0.96)
			for i in range(arc_count):
				var a0 := randf_range(0.0, TAU)
				var a1 := a0 + randf_range(PI * 0.45, PI * 1.25)
				var p0 := world_pos + Vector2.from_angle(a0) * randf_range(10.0, 22.0)
				var p1 := world_pos + Vector2.from_angle(a1) * randf_range(18.0, 36.0)
				vfx.spawn_fractal_arc(p0, p1, ec_col, 0.16, 2.0, 9.0, 8)

		"vaporize", "pylon_hydro_normal", "pylon_hydro_ult":
			var is_hydro_ult := (reaction_id == "pylon_hydro_ult")
			var prim_v := Color(1.0, 0.62, 0.32, 0.90) if reaction_id == "vaporize" else Color(0.42, 0.82, 1.0, 0.92)
			var sec_v := Color(0.45, 0.82, 1.0, 0.90) if reaction_id == "vaporize" else Color(0.84, 0.96, 1.0, 0.92)
			var end_r_v := 54.0 if is_hydro_ult else 40.0
			var dur_v := 0.40 if is_hydro_ult else 0.34

			var vap_ring: Node2D = vfx._acquire_burst_ring(world)
			if vap_ring != null:
				vap_ring.call("setup_vapor_rings", world_pos, 10.0, end_r_v, prim_v, sec_v, dur_v, 8)

			if is_hydro_ult:
				for i in range(2):
					var ang := randf_range(0.0, TAU)
					vfx.spawn_shard(
						world_pos,
						Vector2.from_angle(ang) * randf_range(110.0, 165.0),
						4.8,
						Color(0.75, 0.92, 1.0, 0.95),
						0.26,
						VfxShardNode.Shape.SPARK,
						6.0,
						0.0,
						8
					)

		"melt", "thermal_melt_burst":
			var is_melt_burst := (reaction_id == "thermal_melt_burst")
			var end_r_m := 74.0 if is_melt_burst else 46.0
			var dur_m := 0.36 if is_melt_burst else 0.28

			var melt_ring: Node2D = vfx._acquire_burst_ring(world)
			if melt_ring != null:
				melt_ring.call("setup_melt_slash", world_pos, 14.0, end_r_m, Color(1.0, 0.38, 0.22, 0.96), Color(1.0, 0.88, 0.42, 0.98), dur_m, 8)

			var melt_sparks := 4 if is_melt_burst else 2
			for i in range(melt_sparks):
				var ang := (TAU / float(melt_sparks)) * float(i) + randf_range(-0.25, 0.25)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 10.0,
					Vector2.from_angle(ang) * randf_range(140.0, 220.0),
					randf_range(4.4, 6.2),
					Color(1.0, 0.82, 0.34, 0.96),
					0.30,
					VfxShardNode.Shape.SPARK,
					5.8,
					0.0,
					8
				)

		"swirl", "pylon_anemo_normal", "pylon_anemo_ult":
			var is_anemo_ult := (reaction_id == "pylon_anemo_ult")
			var swirl_col := color if color.a > 0.05 else Color(0.42, 0.94, 0.78, 0.95)
			swirl_col.a = clampf(maxf(swirl_col.a, 0.90), 0.0, 1.0)
			var end_r_s := 66.0 if is_anemo_ult else 46.0
			var dur_s := 0.38 if is_anemo_ult else 0.32

			var swirl_ring: Node2D = vfx._acquire_burst_ring(world)
			if swirl_ring != null:
				swirl_ring.call("setup_swirl_blades", world_pos, 14.0, end_r_s, swirl_col, dur_s, 8)

			for i in range(3):
				var ang := (TAU / 3.0) * float(i) + randf_range(-0.3, 0.3)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 12.0,
					Vector2.from_angle(ang + 0.55) * randf_range(115.0, 175.0),
					randf_range(3.8, 5.2),
					swirl_col,
					0.30,
					VfxShardNode.Shape.DUST,
					5.5,
					randf_range(-8.0, 8.0),
					8
				)

		"aggravate":
			var agg_col := Color(0.45, 0.96, 0.56, 0.96)
			var vein_ring: Node2D = vfx._acquire_burst_ring(world)
			if vein_ring != null:
				vein_ring.call("setup_leaf_vein", world_pos, 40.0, agg_col, 0.28, 8)

			var a_dir := Vector2.from_angle(randf_range(0.0, TAU))
			vfx.spawn_fractal_arc(world_pos - a_dir * 16.0, world_pos + a_dir * 22.0, Color(0.62, 1.0, 0.64, 0.94), 0.14, 1.8, 8.0, 8)

		"burning":
			var flame_count := 3
			for i in range(flame_count):
				var off_x := (float(i) - 1.0) * 9.0 + randf_range(-3.0, 3.0)
				var up_vel := Vector2(randf_range(-24.0, 24.0), -randf_range(58.0, 96.0))
				var f_col := Color(1.0, 0.46, 0.16, 0.95) if (i % 2 == 0) else Color(1.0, 0.68, 0.22, 0.95)
				vfx.spawn_shard(
					world_pos + Vector2(off_x, randf_range(-4.0, 6.0)),
					up_vel,
					randf_range(4.2, 6.0),
					f_col,
					randf_range(0.28, 0.38),
					VfxShardNode.Shape.FLAME,
					3.8,
					0.0,
					8
				)

		"bloom", "hyperbloom", "pylon_dendro_normal", "pylon_dendro_ult", "rime_spore_array":
			var is_dendro_ult := (reaction_id == "pylon_dendro_ult")
			var is_hyper := (reaction_id == "hyperbloom")
			var is_rime := (reaction_id == "rime_spore_array")

			var prim_b := Color(0.42, 0.92, 0.48, 0.95)
			var sec_b := Color(0.76, 0.98, 0.52, 0.95)
			if is_hyper:
				prim_b = color if color.a > 0.05 else Color(0.38, 0.95, 0.56, 0.96)
				prim_b.a = clampf(maxf(prim_b.a, 0.92), 0.0, 1.0)
				sec_b = Color(0.76, 0.52, 1.0, 0.95)
			elif is_rime:
				prim_b = Color(0.54, 0.90, 1.0, 0.95)
				sec_b = Color(0.56, 0.96, 0.52, 0.95)

			var end_r_b := 58.0 if is_dendro_ult else 42.0
			var dur_b := 0.36 if is_dendro_ult else 0.32
			var bloom_ring: Node2D = vfx._acquire_burst_ring(world)
			if bloom_ring != null:
				bloom_ring.call("setup_bloom_petals", world_pos, 10.0, end_r_b, prim_b, sec_b, dur_b, 8)

			for i in range(4):
				var ang := (TAU / 4.0) * float(i) + randf_range(-0.32, 0.32)
				var sp_col := prim_b if (i % 2 == 0) else sec_b
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 6.0,
					Vector2.from_angle(ang) * randf_range(85.0, 145.0),
					randf_range(3.6, 5.2),
					sp_col,
					randf_range(0.28, 0.38),
					VfxShardNode.Shape.DUST,
					5.5,
					randf_range(-6.0, 6.0),
					8
				)

			if is_hyper:
				for i in range(2):
					var ang := randf_range(0.0, TAU)
					vfx.spawn_shard(
						world_pos,
						Vector2.from_angle(ang) * randf_range(150.0, 215.0),
						4.8,
						Color(0.78, 0.50, 1.0, 0.96),
						0.26,
						VfxShardNode.Shape.SPARK,
						6.5,
						0.0,
						8
					)

		_:
			var fallback_col := color if color.a > 0.05 else Color(0.78, 0.90, 1.0, 0.92)
			vfx.spawn_burst_ring(world_pos, 10.0, 42.0, fallback_col, 0.28, 1.0, 8, false)


static func spawn_enemy_death(vfx: Node, world: Node2D, world_pos: Vector2, body_color: Color, hit_radius: float, is_boss: bool = false) -> void:
	var eff_r := clampf(hit_radius, 10.0, 80.0)

	# 1. 地面暗斑贴花（z = -8, 3.5s 平滑淡出）
	var decal: Node2D = vfx._acquire_decal(world)
	if decal != null:
		var stain_r := clampf(eff_r * (1.55 if is_boss else 1.25), 16.0, 72.0)
		decal.call("setup", VfxDecalNode.Kind.DEATH_STAIN, world_pos, stain_r, Color(0.08, 0.07, 0.10, 0.60), 3.5, -8)

	# 2. 扩散烟环（z = 7）
	var smoke_col := Color(
		lerpf(body_color.r, 0.88, 0.36),
		lerpf(body_color.g, 0.85, 0.36),
		lerpf(body_color.b, 0.90, 0.36),
		0.82
	)
	var ring: Node2D = vfx._acquire_burst_ring(world)
	if ring != null:
		ring.call(
			"setup_ring",
			world_pos,
			eff_r * 0.55,
			eff_r * (2.45 if is_boss else 1.95),
			smoke_col,
			0.34 if is_boss else 0.26,
			1.0,
			7,
			is_boss
		)

	# 3. 5~8 块带深墨描边的多边形碎片（带速度阻尼与旋转, z = 7）
	var shard_count := 8 if is_boss else randi_range(5, 8)
	var base_angle := randf_range(0.0, TAU)
	var shard_fill := Color(body_color.r, body_color.g, body_color.b, 0.96)
	for i in range(shard_count):
		var shard: Node2D = vfx._acquire_shard(world)
		if shard == null:
			continue
		var ang := base_angle + (TAU / float(shard_count)) * float(i) + randf_range(-0.28, 0.28)
		var spd := randf_range(135.0, 245.0) * (1.28 if is_boss else 1.0)
		var sz := clampf(eff_r * randf_range(0.24, 0.40), 4.0, 14.0)
		shard.call(
			"setup",
			VfxShardNode.Shape.POLYGON_SHARD,
			world_pos + Vector2.from_angle(ang) * (eff_r * 0.25),
			Vector2.from_angle(ang) * spd,
			sz,
			shard_fill,
			randf_range(0.30, 0.46),
			5.8,
			randf_range(-10.5, 10.5),
			7
		)


static func spawn_player_dash(vfx: Node, world: Node2D, world_pos: Vector2, dir: Vector2) -> void:
	var dash_dir := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var offsets := [0.0, 26.0, 52.0, 78.0]
	for i in range(offsets.size()):
		var ghost: Node2D = vfx._acquire_dash_ghost(world)
		if ghost != null:
			var g_pos := world_pos + dash_dir * float(offsets[i])
			var g_dur := 0.18 + float(i) * 0.013
			var g_alpha := 0.72 - float(i) * 0.10
			ghost.call("setup", g_pos, dash_dir, g_dur, g_alpha)

	# 脚底微尘与电火花（z = 8）
	for i in range(3):
		var dust: Node2D = vfx._acquire_shard(world)
		if dust != null:
			var spread := (-dash_dir).rotated(randf_range(-0.65, 0.65))
			dust.call(
				"setup",
				VfxShardNode.Shape.DUST,
				world_pos + Vector2(0.0, 9.0) + Vector2(randf_range(-6.0, 6.0), randf_range(-3.0, 3.0)),
				spread * randf_range(45.0, 95.0),
				randf_range(3.5, 5.5),
				Color(0.60, 0.58, 0.62, 0.84),
				randf_range(0.24, 0.34),
				6.5,
				randf_range(-5.0, 5.0),
				8
			)

	for i in range(3):
		var spark: Node2D = vfx._acquire_shard(world)
		if spark != null:
			var spread := (-dash_dir).rotated(randf_range(-0.85, 0.85))
			var s_col := Color(0.76, 0.44, 1.0, 0.96) if (i % 2 == 0) else Color(1.0, 0.94, 0.68, 0.96)
			spark.call(
				"setup",
				VfxShardNode.Shape.SPARK,
				world_pos + dash_dir * randf_range(0.0, 36.0),
				spread * randf_range(95.0, 175.0),
				randf_range(3.5, 5.2),
				s_col,
				randf_range(0.18, 0.26),
				7.0,
				0.0,
				8
			)


static func spawn_shield_broken(vfx: Node, world: Node2D, world_pos: Vector2, enemy_node: Node, source_tag: String) -> void:
	var radius := 24.0
	if enemy_node != null and is_instance_valid(enemy_node):
		if enemy_node.has_method("get_hit_radius"):
			radius = clampf(float(enemy_node.call("get_hit_radius")), 12.0, 96.0)
		elif "hit_radius" in enemy_node:
			radius = clampf(float(enemy_node.get("hit_radius")), 12.0, 96.0)

	var hex_col := Color(0.62, 0.90, 1.0, 0.95) if source_tag == "boss_elemental_shield" else Color(0.94, 0.76, 0.34, 0.95)
	var ring: Node2D = vfx._acquire_burst_ring(world)
	if ring != null:
		ring.call("setup_shield_hex", world_pos, radius, hex_col, 0.30, 9)

	# 6 块护盾晶格碎片（z = 9）
	for i in range(6):
		var shard: Node2D = vfx._acquire_shard(world)
		if shard == null:
			continue
		var ang := (TAU / 6.0) * float(i) + randf_range(-0.18, 0.18)
		shard.call(
			"setup",
			VfxShardNode.Shape.POLYGON_SHARD,
			world_pos + Vector2.from_angle(ang) * (radius * 0.75),
			Vector2.from_angle(ang) * randf_range(150.0, 230.0),
			clampf(radius * 0.28, 4.5, 11.0),
			hex_col,
			randf_range(0.28, 0.42),
			5.2,
			randf_range(-11.0, 11.0),
			9
		)


static func spawn_rope_cut(vfx: Node, world: Node2D, world_pos: Vector2) -> void:
	var ring: Node2D = vfx._acquire_burst_ring(world)
	if ring != null:
		ring.call("setup_rope_cut", world_pos, 0.28, 9)

	# 红紫短路爆闪火花（z = 9）
	for i in range(6):
		var spark: Node2D = vfx._acquire_shard(world)
		if spark == null:
			continue
		var ang := (TAU / 6.0) * float(i) + randf_range(-0.30, 0.30)
		var col := Color(1.0, 0.34, 0.48, 0.96) if i % 2 == 0 else Color(0.84, 0.38, 0.96, 0.94)
		spark.call(
			"setup",
			VfxShardNode.Shape.SPARK,
			world_pos,
			Vector2.from_angle(ang) * randf_range(130.0, 225.0),
			randf_range(4.2, 6.2),
			col,
			randf_range(0.20, 0.30),
			6.5,
			0.0,
			9
		)
