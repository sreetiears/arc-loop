extends RefCounted
## 地下城房间几何构建器：无尽模式房间配置、围墙与石柱碰撞体、刷怪点选址与 2.5D 石墙石柱绘制。


static func build_endless_room_config(room_idx: int) -> RoomConfig:
	var cfg := RoomConfig.new()
	var endless_depth := maxi(1, room_idx - 5)
	cfg.room_index = room_idx
	cfg.room_name = "Room %d · 无尽深渊" % room_idx
	cfg.subtitle = "第 %d 层无尽回环 · 敌群强化 +%d%%" % [endless_depth, endless_depth * 18]
	cfg.tutorial_hint = "无尽模式 第 %d 层 | 击败全敌开启强化传送门继续突破" % endless_depth
	cfg.show_floor_guide = false
	cfg.arena_half_size = Vector2(760.0, 430.0)
	cfg.wild_pylon_count = 4
	var elems: Array[int] = [2, 3, 4, 5]
	if endless_depth % 2 == 0:
		elems = [6, 2, 3, 4]
	cfg.wild_pylon_elements = elems
	var obs_list: Array[Dictionary] = [
		{"pos": Vector2(-280.0, -135.0), "size": Vector2(84.0, 64.0)},
		{"pos": Vector2(280.0, -135.0), "size": Vector2(84.0, 64.0)},
		{"pos": Vector2(-280.0, 135.0), "size": Vector2(84.0, 64.0)},
		{"pos": Vector2(280.0, 135.0), "size": Vector2(84.0, 64.0)},
	]
	cfg.obstacles = obs_list

	var is_endless_boss := (room_idx % 5 == 0)
	cfg.is_boss_room = is_endless_boss
	if is_endless_boss:
		var boss_waves: Array[Dictionary] = [{
			"delay": 0.0,
			"spawns": [
				{"enemy_id": "boss_resonant_core", "count": 1},
				{"enemy_id": "swarmer", "count": 3 + mini(4, endless_depth)},
			]
		}]
		cfg.waves = boss_waves
	else:
		var swarmer_n := 5 + mini(8, endless_depth * 2)
		var charger_n := 2 + mini(4, endless_depth)
		var cutter_n := 1 + mini(4, int(endless_depth / 2) + 1)
		var tank_n := 1 + mini(3, int(endless_depth / 2))
		var mob_waves: Array[Dictionary] = [
			{
				"delay": 0.0,
				"spawns": [
					{"enemy_id": "swarmer", "count": swarmer_n},
					{"enemy_id": "charger", "count": charger_n},
				]
			},
			{
				"delay": 4.0,
				"spawns": [
					{"enemy_id": "cutter", "count": cutter_n},
					{"enemy_id": "tank", "count": tank_n},
					{"enemy_id": "swarmer", "count": 4},
				]
			},
		]
		cfg.waves = mob_waves
	return cfg


static func build_walls_and_obstacles(
	obstacles_layer: Node2D,
	arena_half_size: Vector2,
	room_config: RoomConfig,
	out_obstacle_rects: Array[Rect2]
) -> void:
	out_obstacle_rects.clear()
	for child in obstacles_layer.get_children():
		child.queue_free()

	# 1. 房间四周边界 StaticBody2D (collision_layer = 1)
	var walls := StaticBody2D.new()
	walls.name = "ArenaWalls"
	walls.collision_layer = 1
	walls.collision_mask = 0
	obstacles_layer.add_child(walls)

	var thickness := 44.0
	var hw := arena_half_size.x
	var hh := arena_half_size.y
	var segments := [
		[Vector2(0.0, -hh - thickness * 0.5), Vector2(hw * 2.0 + thickness * 2.0, thickness)],
		[Vector2(0.0, hh + thickness * 0.5), Vector2(hw * 2.0 + thickness * 2.0, thickness)],
		[Vector2(-hw - thickness * 0.5, 0.0), Vector2(thickness, hh * 2.0)],
		[Vector2(hw + thickness * 0.5, 0.0), Vector2(thickness, hh * 2.0)],
	]
	for seg in segments:
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = seg[1]
		col.shape = shape
		col.position = seg[0]
		walls.add_child(col)

	# 2. 对称几何障碍柱体 (collision_layer = 1)
	if room_config == null:
		return
	for i in range(room_config.obstacles.size()):
		var obs: Dictionary = room_config.obstacles[i]
		var pos := obs.get("pos", Vector2.ZERO) as Vector2
		var obs_size := obs.get("size", Vector2(72.0, 72.0)) as Vector2

		var pillar := StaticBody2D.new()
		pillar.name = "ObstaclePillar_%d" % i
		pillar.collision_layer = 1
		pillar.collision_mask = 0
		pillar.position = pos
		obstacles_layer.add_child(pillar)

		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = obs_size
		col.shape = shape
		pillar.add_child(col)

		out_obstacle_rects.append(Rect2(pos - obs_size * 0.5, obs_size))


static func push_out_of_obstacles(
	pos: Vector2,
	padding: float,
	arena_half_size: Vector2,
	obstacle_rects: Array[Rect2]
) -> Vector2:
	var result := pos
	for rect in obstacle_rects:
		var padded := rect.grow(padding)
		if padded.has_point(result):
			var sign_x := 1.0 if result.x >= padded.get_center().x else -1.0
			result.x = padded.get_center().x + sign_x * (padded.size.x * 0.5 + 24.0)
	result.x = clampf(result.x, -arena_half_size.x + 110.0, arena_half_size.x - 110.0)
	result.y = clampf(result.y, -arena_half_size.y + 110.0, arena_half_size.y - 110.0)
	return result


static func pick_enemy_spawn_pos(
	enemy_id: String,
	idx: int,
	total: int,
	player_pos: Vector2,
	arena_half_size: Vector2,
	obstacle_rects: Array[Rect2]
) -> Vector2:
	if enemy_id == "boss_resonant_core":
		return Vector2(0.0, -105.0)

	var min_x := -arena_half_size.x + 70.0
	var max_x := arena_half_size.x - 70.0
	var min_y := -arena_half_size.y + 70.0
	var max_y := arena_half_size.y - 70.0

	for attempt in range(40):
		var angle := (TAU / float(maxi(1, total))) * float(idx) + randf_range(-0.35, 0.35) + float(attempt) * 0.25
		var dist := randf_range(240.0, 480.0)
		var candidate := Vector2(cos(angle) * dist, sin(angle) * dist * 0.65 - 40.0)
		candidate.x = clampf(candidate.x, min_x, max_x)
		candidate.y = clampf(candidate.y, min_y, max_y)

		if candidate.distance_to(player_pos) < 210.0:
			continue
		var hits_obs := false
		for rect in obstacle_rects:
			if rect.grow(34.0).has_point(candidate):
				hits_obs = true
				break
		if not hits_obs:
			return candidate

	return Vector2(clampf((float(idx) - float(total) * 0.5) * 90.0, min_x, max_x), -220.0)


static func draw_arena(
	canvas: CanvasItem,
	arena_half_size: Vector2,
	obstacle_rects: Array[Rect2],
	show_floor_guide: bool,
	guide_anim_time: float
) -> void:
	var hw := arena_half_size.x
	var hh := arena_half_size.y

	# 1. Room 1 地面动态引导虚线圆环与旋转引导点（粉笔羊皮纸质感）
	if show_floor_guide:
		var guide_r := 145.0
		var segments := 36
		var guide_col := Color(0.82, 0.76, 0.62, 0.30)
		for i in range(segments):
			if i % 2 == 1:
				continue
			var a1 := (TAU / float(segments)) * float(i)
			var a2 := (TAU / float(segments)) * float(i + 1)
			canvas.draw_arc(Vector2.ZERO, guide_r, a1, a2, 4, guide_col, 1.6)

		var pulse_angle := guide_anim_time * 1.85
		var pulse_pos := Vector2(cos(pulse_angle), sin(pulse_angle)) * guide_r
		canvas.draw_circle(pulse_pos, 4.5, Color(0.92, 0.84, 0.64, 0.78))

	# 2. 2.5D 地牢石柱（投影 + 石柱主体 + 顶面斜角 + 顶部高光 + 深墨描边）
	for rect in obstacle_rects:
		var shadow_rect := Rect2(rect.position + Vector2(4.0, 6.0), rect.size)
		canvas.draw_rect(shadow_rect, Color(0.03, 0.02, 0.04, 0.38), true)
		canvas.draw_rect(rect, Color(0.17, 0.15, 0.20, 1.0), true)
		var cap_h := minf(rect.size.y * 0.68, rect.size.y - 6.0)
		if cap_h > 4.0:
			var cap_rect := Rect2(rect.position + Vector2(2.0, 2.0), Vector2(rect.size.x - 4.0, cap_h))
			canvas.draw_rect(cap_rect, Color(0.25, 0.22, 0.29, 1.0), true)
			canvas.draw_line(
				rect.position + Vector2(2.0, 3.0),
				rect.position + Vector2(rect.size.x - 2.0, 3.0),
				Color(0.35, 0.31, 0.39, 1.0),
				2.0
			)
		canvas.draw_rect(rect, Color(0.07, 0.06, 0.09, 1.0), false, 2.2)

	# 3. 2.5D 地牢石墙围栏（内墙地面投影 + 外厚石墙 + 等距砖缝 + 顶墙亮沿）
	canvas.draw_rect(Rect2(Vector2(-hw, -hh), Vector2(hw * 2.0, 12.0)), Color(0.03, 0.02, 0.04, 0.34), true)
	var wall_t := 22.0
	var arena_rect := Rect2(Vector2(-hw, -hh), Vector2(hw * 2.0, hh * 2.0))
	var wall_col := Color(0.19, 0.17, 0.22, 1.0)
	var wall_top_col := Color(0.27, 0.24, 0.31, 1.0)
	var ink_col := Color(0.07, 0.06, 0.09, 1.0)
	var seam_col := Color(0.08, 0.07, 0.10, 0.65)
	# 上/下/左/右石墙块
	canvas.draw_rect(Rect2(Vector2(-hw - wall_t, -hh - wall_t), Vector2(hw * 2.0 + wall_t * 2.0, wall_t)), wall_top_col, true)
	canvas.draw_rect(Rect2(Vector2(-hw - wall_t, hh), Vector2(hw * 2.0 + wall_t * 2.0, wall_t)), wall_col, true)
	canvas.draw_rect(Rect2(Vector2(-hw - wall_t, -hh), Vector2(wall_t, hh * 2.0)), wall_col, true)
	canvas.draw_rect(Rect2(Vector2(hw, -hh), Vector2(wall_t, hh * 2.0)), wall_col, true)
	# 顶部石墙亮石沿线
	canvas.draw_line(Vector2(-hw - wall_t, -hh - wall_t + 1.5), Vector2(hw + wall_t, -hh - wall_t + 1.5), Color(0.35, 0.31, 0.39, 1.0), 2.0)
	# 等距 48px 石砖接缝
	var x_seam := -hw
	while x_seam < hw:
		canvas.draw_line(Vector2(x_seam, -hh - wall_t), Vector2(x_seam, -hh), seam_col, 1.5)
		canvas.draw_line(Vector2(x_seam, hh), Vector2(x_seam, hh + wall_t), seam_col, 1.5)
		x_seam += 48.0
	var y_seam := -hh
	while y_seam < hh:
		canvas.draw_line(Vector2(-hw - wall_t, y_seam), Vector2(-hw, y_seam), seam_col, 1.5)
		canvas.draw_line(Vector2(hw, y_seam), Vector2(hw + wall_t, y_seam), seam_col, 1.5)
		y_seam += 48.0
	canvas.draw_rect(arena_rect, ink_col, false, 3.0)


static func draw_portal_guides(
	canvas: CanvasItem,
	origin: Vector2,
	portal_targets: Array[Dictionary],
	guide_anim_time: float
) -> void:
	for entry in portal_targets:
		var target_pos: Vector2 = entry.get("pos", Vector2.ZERO) as Vector2
		var base_col: Color = entry.get("color", Color(0.35, 0.88, 1.0, 1.0)) as Color
		var pulse_r := 54.0 + sin(guide_anim_time * 3.4) * 4.5
		canvas.draw_arc(target_pos, pulse_r, 0.0, TAU, 32, Color(base_col.r, base_col.g, base_col.b, 0.24), 2.0)

		var delta_vec := target_pos - origin
		var dist := delta_vec.length()
		if dist < 86.0:
			continue
		var dir := delta_vec / dist
		var perp := Vector2(-dir.y, dir.x)
		var start_dist := 44.0
		var end_dist := maxf(start_dist + 24.0, dist - 58.0)
		var span := end_dist - start_dist
		var chevron_count := clampi(int(span / 84.0), 2, 5)
		for i in range(chevron_count):
			var phase := fmod(guide_anim_time * 1.15 + float(i) / float(chevron_count), 1.0)
			var alpha := sin(phase * PI) * 0.72
			if alpha <= 0.03:
				continue
			var pos := origin + dir * (start_dist + phase * span)
			var tip := pos + dir * 9.0
			var wing_l := pos - dir * 5.0 + perp * 11.0
			var wing_r := pos - dir * 5.0 - perp * 11.0
			var col := Color(base_col.r, base_col.g, base_col.b, alpha)
			canvas.draw_polyline(PackedVector2Array([wing_l, tip, wing_r]), col, 2.4, true)
