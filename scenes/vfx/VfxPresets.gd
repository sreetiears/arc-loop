extends RefCounted
## VFX 预设编排库：全元素反应去重专属复合演出（Shader 能量爆发 + 物理弹跳碎屑 + 6 类元素地表贴花 + 真实链式感电）。

const VfxDecalNode := preload("res://scenes/vfx/VfxDecalNode.gd")
const VfxShardNode := preload("res://scenes/vfx/VfxShardNode.gd")
const VfxShaderBurstNode := preload("res://scenes/vfx/VfxShaderBurstNode.gd")


static func spawn_reaction_burst(vfx: Node, world: Node2D, world_pos: Vector2, reaction_id: String, color: Color, target: Node = null) -> void:
	match reaction_id:
		# ------------------------------------------------------------------
		# 火系：普通超载 vs 火桩普攻 vs 核爆超载 vs 蒸汽过载（彻底拆开层级与构图）
		# ------------------------------------------------------------------
		"overload":
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.FIRE_CLOUD,
				68.0,
				Color(0.96, 0.34, 0.14, 1.0),
				Color(1.0, 0.88, 0.42, 1.0),
				0.28,
				8,
				0.52
			)
			var burst: Node2D = vfx._acquire_burst_ring(world)
			if burst != null:
				burst.call("setup_star_burst", world_pos, 14.0, 52.0, Color(0.96, 0.36, 0.14, 0.72), Color(1.0, 0.88, 0.42, 0.82), 8, 0.24, 8)
			for i in range(4):
				var ang := (TAU / 4.0) * float(i) + randf_range(-0.32, 0.32)
				var is_flame := (i % 2 == 0)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 8.0,
					Vector2.from_angle(ang) * randf_range(155.0, 235.0),
					randf_range(4.6, 6.6),
					Color(1.0, 0.40, 0.14, 0.96) if is_flame else Color(1.0, 0.88, 0.38, 0.98),
					randf_range(0.26, 0.36),
					VfxShardNode.Shape.FLAME if is_flame else VfxShardNode.Shape.SPARK,
					5.5,
					0.0,
					8,
					randf_range(95.0, 155.0) if not is_flame else 0.0
				)
			vfx.spawn_elemental_decal(world_pos, VfxDecalNode.Kind.EMBER_CRATER, 28.0, Color(0.12, 0.08, 0.08, 0.68), 3.6, -7)

		"pylon_pyro_normal":
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.FIRE_CLOUD,
				78.0,
				Color(0.96, 0.34, 0.14, 1.0),
				Color(1.0, 0.88, 0.44, 1.0),
				0.30,
				8,
				0.48
			)
			var p_burst: Node2D = vfx._acquire_burst_ring(world)
			if p_burst != null:
				p_burst.call("setup_star_burst", world_pos, 16.0, 60.0, Color(0.96, 0.38, 0.14, 0.68), Color(1.0, 0.88, 0.42, 0.78), 9, 0.26, 8)
			for i in range(6):
				var ang := (TAU / 6.0) * float(i) + randf_range(-0.28, 0.28)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 10.0,
					Vector2.from_angle(ang) * randf_range(160.0, 250.0),
					randf_range(4.8, 7.0),
					Color(1.0, 0.44, 0.16, 0.96) if (i % 2 == 0) else Color(1.0, 0.90, 0.40, 0.98),
					randf_range(0.28, 0.40),
					VfxShardNode.Shape.SPARK,
					5.2,
					0.0,
					8,
					randf_range(115.0, 175.0)
				)
			vfx.spawn_elemental_decal(world_pos, VfxDecalNode.Kind.EMBER_CRATER, 36.0, Color(0.12, 0.08, 0.08, 0.72), 4.0, -7)

		"pylon_pyro_ult", "nuclear_overload":
			# Tier 3 终极核爆：中空快闪双层火云 + 锐利星芒，冲击力强但不糊屏
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.FIRE_CLOUD,
				210.0,
				Color(0.98, 0.30, 0.12, 1.0),
				Color(1.0, 0.90, 0.46, 1.0),
				0.46,
				8,
				0.62
			)
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.FIRE_CLOUD,
				112.0,
				Color(1.0, 0.68, 0.22, 1.0),
				Color(1.0, 0.96, 0.78, 1.0),
				0.28,
				9,
				0.58
			)
			var ult_flare: Node2D = vfx._acquire_burst_ring(world)
			if ult_flare != null:
				ult_flare.call("setup_impact_flare", world_pos, 128.0, Color(1.0, 0.46, 0.16, 0.82), 0.28, 9)
			vfx.spawn_burst_ring(world_pos, 26.0, 260.0, Color(0.98, 0.42, 0.16, 0.58), 0.38, 0.82, 7, false)
			for i in range(10):
				var ang := (TAU / 10.0) * float(i) + randf_range(-0.22, 0.22)
				var is_puff := (i % 3 == 0)
				var shape_k := VfxShardNode.Shape.PUFF if is_puff else (VfxShardNode.Shape.POLYGON_SHARD if (i % 3 == 1) else VfxShardNode.Shape.SPARK)
				var s_col := Color(0.28, 0.18, 0.16, 0.85) if is_puff else (Color(1.0, 0.38, 0.12, 0.98) if (i % 2 == 0) else Color(1.0, 0.90, 0.42, 0.98))
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 14.0,
					Vector2.from_angle(ang) * randf_range(190.0, 340.0),
					randf_range(6.0, 10.0) if is_puff else randf_range(5.2, 8.2),
					s_col,
					randf_range(0.36, 0.54),
					shape_k,
					4.4,
					randf_range(-10.0, 10.0),
					9,
					randf_range(155.0, 240.0) if not is_puff else 0.0
				)
			vfx.spawn_elemental_decal(world_pos, VfxDecalNode.Kind.EMBER_CRATER, 76.0, Color(0.11, 0.07, 0.07, 0.82), 4.0, -7)

		"vaporize_overload":
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.FIRE_CLOUD,
				82.0,
				Color(0.96, 0.42, 0.16, 1.0),
				Color(1.0, 0.88, 0.48, 1.0),
				0.32,
				8,
				0.50
			)
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.HYDRO_WAVE,
				98.0,
				Color(0.20, 0.56, 0.94, 1.0),
				Color(0.88, 0.94, 0.98, 1.0),
				0.34,
				7,
				0.46
			)
			var vo_plume: Node2D = vfx._acquire_burst_ring(world)
			if vo_plume != null:
				vo_plume.call("setup_steam_plume", world_pos, 52.0, Color(0.96, 0.48, 0.18, 0.68), Color(0.20, 0.56, 0.94, 0.68), 0.34, 8)
			for i in range(5):
				var ang := (TAU / 5.0) * float(i) + randf_range(-0.3, 0.3)
				var is_steam := (i % 2 == 0)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 8.0,
					Vector2.from_angle(ang) * randf_range(120.0, 210.0) + (Vector2(0.0, -55.0) if is_steam else Vector2.ZERO),
					randf_range(6.0, 8.8) if is_steam else randf_range(4.5, 6.2),
					Color(0.94, 0.96, 0.98, 0.88) if is_steam else Color(1.0, 0.72, 0.26, 0.98),
					randf_range(0.30, 0.42),
					VfxShardNode.Shape.PUFF if is_steam else VfxShardNode.Shape.SPARK,
					4.8,
					0.0,
					8
				)

		# ------------------------------------------------------------------
		# 冰系：超导 vs 冻结 vs 碎冰 vs 冰桩普攻 vs 绝对零度（5 种彻底独立造型）
		# ------------------------------------------------------------------
		"superconduct":
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.ELECTRO_PLASMA,
				116.0,
				Color(0.68, 0.36, 0.96, 1.0),
				Color(0.84, 0.95, 1.0, 1.0),
				0.32,
				8,
				0.52
			)
			var sc_hex: Node2D = vfx._acquire_burst_ring(world)
			if sc_hex != null:
				sc_hex.call("setup_ice_hex", world_pos, 18.0, 110.0, Color(0.74, 0.90, 0.98, 0.68), 0.28, 8)
			var base_a := randf_range(0.0, TAU)
			for k in range(3):
				var a := base_a + (TAU / 3.0) * float(k) + randf_range(-0.22, 0.22)
				var d := Vector2.from_angle(a)
				vfx.spawn_fractal_arc(world_pos + d * 12.0, world_pos + d * randf_range(76.0, 118.0), Color(0.74, 0.40, 1.0, 0.96), 0.20, 2.2, 10.5, 8)
			for i in range(5):
				var ang := (TAU / 5.0) * float(i) + randf_range(-0.25, 0.25)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 10.0,
					Vector2.from_angle(ang) * randf_range(135.0, 215.0),
					randf_range(4.4, 6.4),
					Color(0.82, 0.96, 1.0, 0.96) if (i % 2 == 0) else Color(0.74, 0.40, 1.0, 0.96),
					0.32,
					VfxShardNode.Shape.CRYSTAL,
					5.5,
					randf_range(-8.0, 8.0),
					8,
					randf_range(100.0, 155.0)
				)
			vfx.spawn_elemental_decal(world_pos, VfxDecalNode.Kind.FROST_CRACK, 34.0, Color(0.68, 0.90, 1.0, 0.42), 3.8, -7)

		"freeze":
			# 冻结：自下而上瞬间合拢的立体棱角冰棺
			var coffin: Node2D = vfx._acquire_burst_ring(world)
			if coffin != null:
				coffin.call("setup_freeze_coffin", world_pos, 40.0, Color(0.74, 0.94, 1.0, 0.96), 0.38, 8)
			for i in range(4):
				var ang := (TAU / 4.0) * float(i) + randf_range(-0.2, 0.2)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 14.0,
					Vector2(randf_range(-35.0, 35.0), -randf_range(45.0, 85.0)),
					randf_range(4.0, 5.8),
					Color(0.86, 0.98, 1.0, 0.96),
					0.30,
					VfxShardNode.Shape.CRYSTAL,
					4.5,
					randf_range(-7.0, 7.0),
					8
				)
			vfx.spawn_elemental_decal(world_pos, VfxDecalNode.Kind.FROST_CRACK, 26.0, Color(0.74, 0.94, 1.0, 0.40), 3.6, -7)

		"shatter", "permafrost_shatter":
			var is_perma := (reaction_id == "permafrost_shatter")
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.FROST_NOVA,
				96.0 if is_perma else 72.0,
				Color(0.74, 0.92, 0.98, 1.0),
				Color(0.96, 0.99, 1.0, 1.0),
				0.32,
				8,
				0.54
			)
			var crack_ring: Node2D = vfx._acquire_burst_ring(world)
			if crack_ring != null:
				crack_ring.call("setup_shatter_crack", world_pos, 84.0 if is_perma else 64.0, Color(0.78, 0.94, 1.0, 0.76), 0.28, 9)
			var chunk_n := 8 if is_perma else 6
			for i in range(chunk_n):
				var ang := (TAU / float(chunk_n)) * float(i) + randf_range(-0.24, 0.24)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 8.0,
					Vector2.from_angle(ang) * randf_range(165.0, 275.0),
					randf_range(5.6, 8.2),
					Color(0.76, 0.95, 1.0, 0.98) if (i % 2 == 0) else Color(0.95, 0.99, 1.0, 0.98),
					randf_range(0.34, 0.48),
					VfxShardNode.Shape.CRYSTAL,
					4.6,
					randf_range(-12.0, 12.0),
					9,
					randf_range(155.0, 235.0)
				)
			vfx.spawn_elemental_decal(world_pos, VfxDecalNode.Kind.FROST_CRACK, 42.0 if is_perma else 32.0, Color(0.72, 0.92, 1.0, 0.44), 4.0, -7)

		"pylon_cryo_normal":
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.FROST_NOVA,
				116.0,
				Color(0.70, 0.90, 0.98, 1.0),
				Color(0.95, 0.99, 1.0, 1.0),
				0.32,
				8,
				0.46
			)
			var cn_hex: Node2D = vfx._acquire_burst_ring(world)
			if cn_hex != null:
				cn_hex.call("setup_ice_hex", world_pos, 22.0, 126.0, Color(0.74, 0.92, 0.98, 0.62), 0.30, 8)
			for i in range(6):
				var ang := (TAU / 6.0) * float(i) + randf_range(-0.2, 0.2)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 14.0,
					Vector2.from_angle(ang) * randf_range(150.0, 230.0),
					randf_range(5.0, 7.2),
					Color(0.80, 0.96, 1.0, 0.96),
					0.38,
					VfxShardNode.Shape.CRYSTAL,
					4.8,
					randf_range(-10.0, 10.0),
					8,
					randf_range(120.0, 190.0)
				)
			vfx.spawn_elemental_decal(world_pos, VfxDecalNode.Kind.FROST_CRACK, 46.0, Color(0.72, 0.93, 1.0, 0.44), 3.8, -7)

		"pylon_cryo_ult":
			# Tier 3 冰桩终极「绝对零度」：中空霜星波 + 8 根冰锥外环，保持视野通透
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.FROST_NOVA,
				205.0,
				Color(0.70, 0.92, 1.0, 1.0),
				Color(0.96, 0.99, 1.0, 1.0),
				0.46,
				8,
				0.58
			)
			var spikes: Node2D = vfx._acquire_burst_ring(world)
			if spikes != null:
				spikes.call("setup_absolute_zero_spikes", world_pos, 196.0, Color(0.74, 0.93, 1.0, 0.74), 0.44, 8)
			for i in range(10):
				var ang := (TAU / 10.0) * float(i) + randf_range(-0.2, 0.2)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 18.0,
					Vector2.from_angle(ang) * randf_range(185.0, 310.0),
					randf_range(5.8, 8.6),
					Color(0.76, 0.95, 1.0, 0.98) if (i % 2 == 0) else Color(0.98, 1.0, 1.0, 0.98),
					randf_range(0.40, 0.56),
					VfxShardNode.Shape.CRYSTAL,
					4.2,
					randf_range(-12.0, 12.0),
					9,
					randf_range(165.0, 245.0)
				)
			vfx.spawn_elemental_decal(world_pos, VfxDecalNode.Kind.FROST_CRACK, 74.0, Color(0.74, 0.94, 1.0, 0.50), 4.0, -7)

		# ------------------------------------------------------------------
		# 雷系：真实索敌链式跳电感电
		# ------------------------------------------------------------------
		"electro_charged":
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.ELECTRO_PLASMA,
				54.0,
				Color(0.66, 0.34, 0.96, 1.0),
				Color(0.98, 0.92, 0.68, 1.0),
				0.24,
				8,
				0.50
			)
			var ec_col := Color(0.72, 0.36, 1.0, 0.98)
			var chained := 0
			if EnemySpatialGrid != null:
				var ec_buf: Array[Node2D] = EnemySpatialGrid.acquire_query_buffer()
				var cand_n: int = EnemySpatialGrid.query_radius_into(world_pos, 185.0, ec_buf)
				for i in range(cand_n):
					if chained >= 2:
						break
					var cand := ec_buf[i]
					if cand == null or not is_instance_valid(cand) or cand == target:
						continue
					if cand.global_position.distance_squared_to(world_pos) < 400.0:
						continue
					vfx.spawn_fractal_arc(world_pos, cand.global_position, ec_col, 0.20, 2.4, 12.0, 8)
					chained += 1
				EnemySpatialGrid.release_query_buffer(ec_buf)
			var local_arcs := maxi(1, 3 - chained)
			for i in range(local_arcs):
				var a0 := randf_range(0.0, TAU)
				var a1 := a0 + randf_range(PI * 0.45, PI * 1.25)
				var p0 := world_pos + Vector2.from_angle(a0) * randf_range(10.0, 22.0)
				var p1 := world_pos + Vector2.from_angle(a1) * randf_range(22.0, 42.0)
				vfx.spawn_fractal_arc(p0, p1, ec_col, 0.18, 2.2, 10.0, 8)
			for i in range(3):
				var a := randf_range(0.0, TAU)
				vfx.spawn_shard(world_pos, Vector2.from_angle(a) * randf_range(120.0, 195.0), randf_range(3.6, 5.2), Color(1.0, 0.95, 0.68, 0.96), 0.22, VfxShardNode.Shape.SPARK, 6.5, 0.0, 8)

		# ------------------------------------------------------------------
		# 水系：蒸发高压蒸汽云柱 vs 水桩波浪 vs 月感电召唤月阵
		# ------------------------------------------------------------------
		"vaporize":
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.HYDRO_WAVE,
				64.0,
				Color(0.22, 0.58, 0.96, 1.0),
				Color(0.98, 0.76, 0.44, 1.0),
				0.32,
				8,
				0.50
			)
			var plume: Node2D = vfx._acquire_burst_ring(world)
			if plume != null:
				plume.call("setup_steam_plume", world_pos, 48.0, Color(0.96, 0.48, 0.20, 0.68), Color(0.18, 0.54, 0.94, 0.68), 0.34, 8)
			for i in range(4):
				var is_puff := (i < 2)
				vfx.spawn_shard(
					world_pos + Vector2(randf_range(-14.0, 14.0), randf_range(-4.0, 6.0)),
					Vector2(randf_range(-38.0, 38.0), -randf_range(75.0, 130.0)),
					randf_range(6.2, 8.8) if is_puff else randf_range(4.0, 5.6),
					Color(0.96, 0.97, 0.99, 0.88) if is_puff else Color(0.26, 0.68, 1.0, 0.94),
					randf_range(0.32, 0.44),
					VfxShardNode.Shape.PUFF if is_puff else VfxShardNode.Shape.DROPLET,
					3.8,
					0.0,
					8
				)

		"pylon_hydro_normal":
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.HYDRO_WAVE,
				102.0,
				Color(0.14, 0.46, 0.94, 1.0),
				Color(0.76, 0.90, 0.98, 1.0),
				0.32,
				8,
				0.42
			)
			for i in range(6):
				var ang := (TAU / 6.0) * float(i) + randf_range(-0.25, 0.25)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 12.0,
					Vector2.from_angle(ang) * randf_range(135.0, 215.0),
					randf_range(4.8, 6.8),
					Color(0.18, 0.54, 1.0, 0.96) if (i % 2 == 0) else Color(0.84, 0.96, 1.0, 0.96),
					randf_range(0.30, 0.42),
					VfxShardNode.Shape.DROPLET,
					4.8,
					0.0,
					8,
					randf_range(110.0, 165.0)
				)
			vfx.spawn_elemental_decal(world_pos, VfxDecalNode.Kind.WATER_SLICK, 48.0, Color(0.14, 0.44, 0.86, 0.42), 3.8, -7)

		"pylon_hydro_ult":
			# Tier 3 月感电雷暴云降临：克制银月双环，不再叠成亮白团
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.LUNAR_CRESCENT,
				142.0,
				Color(0.56, 0.76, 0.98, 1.0),
				Color(0.92, 0.96, 1.0, 1.0),
				0.42,
				9,
				0.54
			)
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.ELECTRO_PLASMA,
				98.0,
				Color(0.54, 0.40, 0.92, 1.0),
				Color(0.86, 0.94, 1.0, 1.0),
				0.32,
				8,
				0.46
			)
			for i in range(6):
				var ang := (TAU / 6.0) * float(i)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 14.0,
					Vector2.from_angle(ang) * randf_range(145.0, 225.0),
					randf_range(5.4, 7.6),
					Color(0.76, 0.88, 1.0, 0.96) if (i % 2 == 0) else Color(0.96, 0.99, 1.0, 0.98),
					0.40,
					VfxShardNode.Shape.CRESCENT,
					4.5,
					randf_range(-9.0, 9.0),
					9
				)

		# ------------------------------------------------------------------
		# 融化 vs 极温融化震爆（热熔斜斩 + 冰火太极双波）
		# ------------------------------------------------------------------
		"melt":
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.FIRE_CLOUD,
				56.0,
				Color(0.98, 0.30, 0.16, 1.0),
				Color(1.0, 0.90, 0.50, 1.0),
				0.26,
				8,
				0.50
			)
			var melt_ring: Node2D = vfx._acquire_burst_ring(world)
			if melt_ring != null:
				melt_ring.call("setup_melt_slash", world_pos, 16.0, 66.0, Color(0.98, 0.30, 0.16, 0.80), Color(1.0, 0.92, 0.52, 0.88), 0.26, 9)
			for i in range(4):
				var ang := (TAU / 4.0) * float(i) + randf_range(-0.3, 0.3)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 10.0,
					Vector2.from_angle(ang) * randf_range(150.0, 235.0),
					randf_range(4.6, 6.4),
					Color(1.0, 0.84, 0.34, 0.98) if (i % 2 == 0) else Color(1.0, 0.34, 0.16, 0.96),
					0.32,
					VfxShardNode.Shape.DROPLET,
					5.2,
					0.0,
					8,
					randf_range(115.0, 170.0)
				)

		"thermal_melt_burst":
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.FIRE_CLOUD,
				142.0,
				Color(0.98, 0.30, 0.14, 1.0),
				Color(1.0, 0.90, 0.48, 1.0),
				0.40,
				8,
				0.58
			)
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.FROST_NOVA,
				118.0,
				Color(0.72, 0.92, 0.98, 1.0),
				Color(0.96, 0.99, 1.0, 1.0),
				0.36,
				8,
				0.52
			)
			var tm_slash: Node2D = vfx._acquire_burst_ring(world)
			if tm_slash != null:
				tm_slash.call("setup_melt_slash", world_pos, 22.0, 108.0, Color(0.98, 0.34, 0.18, 0.84), Color(1.0, 0.92, 0.52, 0.90), 0.32, 9)
			for i in range(8):
				var ang := (TAU / 8.0) * float(i) + randf_range(-0.2, 0.2)
				var is_ice := (i % 2 == 0)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 12.0,
					Vector2.from_angle(ang) * randf_range(175.0, 290.0),
					randf_range(5.4, 7.6),
					Color(0.78, 0.96, 1.0, 0.98) if is_ice else Color(1.0, 0.56, 0.18, 0.98),
					randf_range(0.34, 0.48),
					VfxShardNode.Shape.CRYSTAL if is_ice else VfxShardNode.Shape.SPARK,
					4.6,
					randf_range(-10.0, 10.0),
					9,
					randf_range(145.0, 220.0)
				)
			vfx.spawn_elemental_decal(world_pos, VfxDecalNode.Kind.EMBER_CRATER, 58.0, Color(0.12, 0.08, 0.10, 0.78), 4.0, -7)

		# ------------------------------------------------------------------
		# 风系：扩散 / 风桩普攻 / 染色风暴
		# ------------------------------------------------------------------
		"swirl", "pylon_anemo_normal", "pylon_anemo_ult":
			var is_anemo_ult := (reaction_id == "pylon_anemo_ult")
			var is_anemo_norm := (reaction_id == "pylon_anemo_normal")
			var swirl_col := color if color.a > 0.05 else Color(0.18, 0.86, 0.70, 1.0)
			swirl_col.a = 1.0
			var core_s := swirl_col.lerp(Color(0.92, 0.98, 0.96, 1.0), 0.55)
			var shader_r := 185.0 if is_anemo_ult else (104.0 if is_anemo_norm else 60.0)
			var dur_s := 0.42 if is_anemo_ult else (0.32 if is_anemo_norm else 0.28)
			var max_a_s := 0.56 if is_anemo_ult else (0.44 if is_anemo_norm else 0.48)
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.SWIRL_VORTEX,
				shader_r,
				swirl_col,
				core_s,
				dur_s,
				8,
				max_a_s
			)
			var swirl_ring: Node2D = vfx._acquire_burst_ring(world)
			if swirl_ring != null:
				swirl_ring.call("setup_swirl_blades", world_pos, 16.0, shader_r * 0.80, Color(swirl_col.r, swirl_col.g, swirl_col.b, 0.68), dur_s, 8)
			var blade_n := 6 if is_anemo_ult else 4
			for i in range(blade_n):
				var ang := (TAU / float(blade_n)) * float(i) + randf_range(-0.25, 0.25)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 14.0,
					Vector2.from_angle(ang + 0.65) * randf_range(135.0, 235.0 if is_anemo_ult else 185.0),
					randf_range(4.8, 7.0),
					swirl_col if (i % 2 == 0) else core_s,
					0.34,
					VfxShardNode.Shape.CRESCENT,
					4.8,
					randf_range(-10.0, 10.0),
					8
				)

		# ------------------------------------------------------------------
		# 草系：原激化/超激化 vs 燃烧 vs 绽放/繁茂 vs 超绽放 vs 霜华孢子
		# ------------------------------------------------------------------
		"aggravate":
			var agg_col := Color(0.30, 0.82, 0.32, 1.0)
			var agg_core := Color(0.86, 0.96, 0.50, 1.0)
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.DENDRO_BLOOM,
				48.0,
				agg_col,
				agg_core,
				0.26,
				8,
				0.44
			)
			var vein_ring: Node2D = vfx._acquire_burst_ring(world)
			if vein_ring != null:
				vein_ring.call("setup_leaf_vein", world_pos, 46.0, Color(agg_col.r, agg_col.g, agg_col.b, 0.78), 0.26, 8)
			var a_dir := Vector2.from_angle(randf_range(0.0, TAU))
			vfx.spawn_fractal_arc(world_pos - a_dir * 22.0, world_pos + a_dir * 28.0, Color(0.76, 1.0, 0.42, 0.98), 0.16, 2.2, 9.5, 8)

		"burning":
			for i in range(4):
				var is_smoke := (i == 3)
				var off_x := (float(i % 3) - 1.0) * 10.0 + randf_range(-3.0, 3.0)
				var up_vel := Vector2(randf_range(-26.0, 26.0), -randf_range(64.0, 112.0))
				var f_col := Color(0.24, 0.18, 0.18, 0.78) if is_smoke else (Color(1.0, 0.34, 0.12, 0.96) if (i % 2 == 0) else Color(1.0, 0.82, 0.28, 0.96))
				vfx.spawn_shard(
					world_pos + Vector2(off_x, randf_range(-4.0, 6.0)),
					up_vel,
					randf_range(5.4, 7.2) if is_smoke else randf_range(4.6, 6.6),
					f_col,
					randf_range(0.30, 0.42),
					VfxShardNode.Shape.PUFF if is_smoke else VfxShardNode.Shape.FLAME,
					3.4,
					0.0,
					8
				)

		"hyperbloom":
			var hb_col := color if color.a > 0.05 else Color(0.28, 0.84, 0.34, 1.0)
			hb_col.a = 1.0
			var hb_vio := Color(0.68, 0.34, 0.96, 1.0)
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.ELECTRO_PLASMA,
				64.0,
				hb_vio,
				hb_col.lerp(Color(0.92, 0.98, 0.62, 1.0), 0.40),
				0.28,
				8,
				0.50
			)
			var hb_lock: Node2D = vfx._acquire_burst_ring(world)
			if hb_lock != null:
				hb_lock.call("setup_hyperbloom_lock", world_pos, 60.0, Color(hb_col.r, hb_col.g, hb_col.b, 0.78), Color(hb_vio.r, hb_vio.g, hb_vio.b, 0.82), 0.28, 9)
			for i in range(5):
				var ang := (TAU / 5.0) * float(i) + randf_range(-0.25, 0.25)
				var is_leaf := (i % 2 == 0)
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 6.0,
					Vector2.from_angle(ang) * randf_range(145.0, 235.0),
					randf_range(4.6, 6.4),
					hb_col if is_leaf else hb_vio,
					0.30,
					VfxShardNode.Shape.LEAF if is_leaf else VfxShardNode.Shape.SPARK,
					5.8,
					randf_range(-9.0, 9.0),
					9
				)

		"bloom", "pylon_dendro_normal", "pylon_dendro_ult", "rime_spore_array":
			# 草系爆发全面克制降温：柔润植物绿 + 纤薄中空花冠环，彻底去除荧光绿刺眼感
			var is_dendro_ult := (reaction_id == "pylon_dendro_ult")
			var is_rime := (reaction_id == "rime_spore_array")
			var prim_b := Color(0.68, 0.90, 0.96, 1.0) if is_rime else Color(0.24, 0.68, 0.30, 1.0)
			var sec_b := Color(0.34, 0.82, 0.38, 1.0) if is_rime else Color(0.68, 0.88, 0.44, 1.0)
			var shader_r_b := 118.0 if is_dendro_ult else (64.0 if reaction_id == "pylon_dendro_normal" else (68.0 if is_rime else 48.0))
			var dur_b := 0.38 if is_dendro_ult else 0.28
			var max_a_b := 0.50 if is_dendro_ult else 0.38
			vfx.spawn_shader_burst(
				world_pos,
				VfxShaderBurstNode.BurstMode.DENDRO_BLOOM,
				shader_r_b,
				prim_b,
				sec_b,
				dur_b,
				8,
				max_a_b
			)
			var bloom_ring: Node2D = vfx._acquire_burst_ring(world)
			if bloom_ring != null:
				bloom_ring.call("setup_bloom_petals", world_pos, 14.0, shader_r_b * 0.72, Color(prim_b.r, prim_b.g, prim_b.b, 0.62), Color(sec_b.r, sec_b.g, sec_b.b, 0.62), dur_b, 8)
			var leaf_n := 5 if is_dendro_ult else 3
			for i in range(leaf_n):
				var ang := (TAU / float(leaf_n)) * float(i) + randf_range(-0.28, 0.28)
				var sp_shape := VfxShardNode.Shape.CRYSTAL if (is_rime and i % 2 == 0) else VfxShardNode.Shape.LEAF
				vfx.spawn_shard(
					world_pos + Vector2.from_angle(ang) * 8.0,
					Vector2.from_angle(ang) * randf_range(95.0, 165.0 if is_dendro_ult else 130.0),
					randf_range(3.8, 5.4),
					Color(prim_b.r, prim_b.g, prim_b.b, 0.82) if (i % 2 == 0) else Color(sec_b.r, sec_b.g, sec_b.b, 0.82),
					randf_range(0.26, 0.36),
					sp_shape,
					5.2,
					randf_range(-7.0, 7.0),
					8,
					randf_range(75.0, 125.0) if is_dendro_ult else 0.0
				)
			if is_dendro_ult or reaction_id == "pylon_dendro_normal":
				vfx.spawn_elemental_decal(world_pos, VfxDecalNode.Kind.MOSS_BLOOM, 48.0 if is_dendro_ult else 28.0, Color(0.22, 0.54, 0.24, 0.34), 3.8, -7)

		_:
			var fallback_col := color if color.a > 0.05 else Color(0.78, 0.90, 1.0, 0.92)
			vfx.spawn_burst_ring(world_pos, 10.0, 46.0, fallback_col, 0.28, 1.0, 8, false)


static func spawn_enemy_death(vfx: Node, world: Node2D, world_pos: Vector2, body_color: Color, hit_radius: float, is_boss: bool = false) -> void:
	var eff_r := clampf(hit_radius, 10.0, 80.0)

	# 1. 地面暗斑贴花（z = -8, 3.5s 平滑淡出）
	var decal: Node2D = vfx._acquire_decal(world)
	if decal != null:
		var stain_r := clampf(eff_r * (1.65 if is_boss else 1.28), 16.0, 76.0)
		decal.call("setup", VfxDecalNode.Kind.DEATH_STAIN, world_pos, stain_r, Color(0.08, 0.07, 0.10, 0.62), 3.5, -8)

	# 2. 扩散烟环 + Boss 专属能量爆破波（z = 7）
	var smoke_col := Color(
		lerpf(body_color.r, 0.90, 0.34),
		lerpf(body_color.g, 0.86, 0.34),
		lerpf(body_color.b, 0.92, 0.34),
		0.86
	)
	var ring: Node2D = vfx._acquire_burst_ring(world)
	if ring != null:
		ring.call(
			"setup_ring",
			world_pos,
			eff_r * 0.50,
			eff_r * (2.65 if is_boss else 2.05),
			smoke_col,
			0.38 if is_boss else 0.28,
			1.0,
			7,
			true if is_boss else false
		)
	if is_boss:
		vfx.spawn_shader_burst(
			world_pos,
			VfxShaderBurstNode.BurstMode.ELECTRO_PLASMA,
			eff_r * 3.2,
			Color(0.84, 0.34, 0.96, 1.0),
			Color(1.0, 0.92, 0.56, 1.0),
			0.55,
			8,
			0.88
		)

	# 3. 5~8 块带伪 3D 抛物线弹跳的深墨描边碎片 + 2 团漫画烟雾泡（z = 7）
	var shard_count := 8 if is_boss else randi_range(5, 7)
	var base_angle := randf_range(0.0, TAU)
	var shard_fill := Color(body_color.r, body_color.g, body_color.b, 0.98)
	for i in range(shard_count):
		var shard: Node2D = vfx._acquire_shard(world)
		if shard == null:
			continue
		var ang := base_angle + (TAU / float(shard_count)) * float(i) + randf_range(-0.28, 0.28)
		var spd := randf_range(140.0, 255.0) * (1.30 if is_boss else 1.0)
		var sz := clampf(eff_r * randf_range(0.25, 0.42), 4.2, 14.5)
		shard.call(
			"setup",
			VfxShardNode.Shape.POLYGON_SHARD,
			world_pos + Vector2.from_angle(ang) * (eff_r * 0.25),
			Vector2.from_angle(ang) * spd,
			sz,
			shard_fill,
			randf_range(0.36, 0.52),
			4.6,
			randf_range(-11.5, 11.5),
			7,
			randf_range(135.0, 225.0) * (1.25 if is_boss else 1.0)
		)

	for p_i in range(2):
		var puff: Node2D = vfx._acquire_shard(world)
		if puff == null:
			continue
		var p_ang := randf_range(0.0, TAU)
		puff.call(
			"setup",
			VfxShardNode.Shape.PUFF,
			world_pos + Vector2.from_angle(p_ang) * (eff_r * 0.35),
			Vector2.from_angle(p_ang) * randf_range(35.0, 75.0) + Vector2(0.0, -24.0),
			clampf(eff_r * 0.38, 5.5, 13.0),
			Color(0.36, 0.32, 0.40, 0.72),
			0.36,
			4.2,
			0.0,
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

	# 脚底微尘泡与电紫白金火花（z = 8）
	for i in range(3):
		var dust: Node2D = vfx._acquire_shard(world)
		if dust != null:
			var spread := (-dash_dir).rotated(randf_range(-0.65, 0.65))
			dust.call(
				"setup",
				VfxShardNode.Shape.PUFF,
				world_pos + Vector2(0.0, 9.0) + Vector2(randf_range(-6.0, 6.0), randf_range(-3.0, 3.0)),
				spread * randf_range(45.0, 95.0),
				randf_range(4.2, 6.2),
				Color(0.56, 0.52, 0.62, 0.78),
				randf_range(0.24, 0.34),
				6.2,
				0.0,
				8
			)

	for i in range(3):
		var spark: Node2D = vfx._acquire_shard(world)
		if spark != null:
			var spread := (-dash_dir).rotated(randf_range(-0.85, 0.85))
			var s_col := Color(0.76, 0.42, 1.0, 0.96) if (i % 2 == 0) else Color(1.0, 0.94, 0.68, 0.98)
			spark.call(
				"setup",
				VfxShardNode.Shape.SPARK,
				world_pos + dash_dir * randf_range(0.0, 36.0),
				spread * randf_range(115.0, 205.0),
				randf_range(3.8, 5.4),
				s_col,
				randf_range(0.18, 0.26),
				6.8,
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

	var hex_col := Color(0.74, 0.94, 1.0, 0.96) if source_tag == "boss_elemental_shield" else Color(1.0, 0.82, 0.34, 0.96)
	vfx.spawn_shader_burst(
		world_pos,
		VfxShaderBurstNode.BurstMode.FROST_NOVA if source_tag == "boss_elemental_shield" else VfxShaderBurstNode.BurstMode.ELECTRO_PLASMA,
		radius * 2.4,
		hex_col,
		Color(1.0, 0.98, 0.90, 1.0),
		0.36,
		9,
		0.84
	)
	var ring: Node2D = vfx._acquire_burst_ring(world)
	if ring != null:
		ring.call("setup_shield_hex", world_pos, radius, hex_col, 0.32, 9)

	# 6 块弹跳护盾晶格碎片（z = 9）
	for i in range(6):
		var shard: Node2D = vfx._acquire_shard(world)
		if shard == null:
			continue
		var ang := (TAU / 6.0) * float(i) + randf_range(-0.18, 0.18)
		shard.call(
			"setup",
			VfxShardNode.Shape.CRYSTAL,
			world_pos + Vector2.from_angle(ang) * (radius * 0.75),
			Vector2.from_angle(ang) * randf_range(165.0, 255.0),
			clampf(radius * 0.30, 4.8, 11.5),
			hex_col,
			randf_range(0.32, 0.46),
			4.6,
			randf_range(-11.5, 11.5),
			9,
			randf_range(140.0, 210.0)
		)


static func spawn_rope_cut(vfx: Node, world: Node2D, world_pos: Vector2) -> void:
	vfx.spawn_shader_burst(
		world_pos,
		VfxShaderBurstNode.BurstMode.ELECTRO_PLASMA,
		62.0,
		Color(1.0, 0.26, 0.44, 1.0),
		Color(1.0, 0.88, 0.72, 1.0),
		0.28,
		9,
		0.84
	)
	var ring: Node2D = vfx._acquire_burst_ring(world)
	if ring != null:
		ring.call("setup_rope_cut", world_pos, 0.28, 9)

	# 红紫短路爆闪火花（z = 9）
	for i in range(6):
		var spark: Node2D = vfx._acquire_shard(world)
		if spark == null:
			continue
		var ang := (TAU / 6.0) * float(i) + randf_range(-0.30, 0.30)
		var col := Color(1.0, 0.30, 0.44, 0.98) if i % 2 == 0 else Color(0.78, 0.36, 1.0, 0.96)
		spark.call(
			"setup",
			VfxShardNode.Shape.SPARK,
			world_pos,
			Vector2.from_angle(ang) * randf_range(145.0, 240.0),
			randf_range(4.4, 6.4),
			col,
			randf_range(0.22, 0.32),
			6.2,
			0.0,
			9
		)
