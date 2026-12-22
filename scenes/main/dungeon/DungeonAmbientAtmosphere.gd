extends RefCounted
## 地下城氛围层管理：内墙火把光池、火把壁架与固定容量飘浮石尘池。

const AMBIENT_DUST_COUNT: int = 18

static var _torch_glow_tex: ImageTexture = null


static func _get_torch_glow_texture() -> ImageTexture:
	if _torch_glow_tex == null:
		var sz := 96
		var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		var half := float(sz - 1) * 0.5
		for y in range(sz):
			var dy := (float(y) - half) / half
			for x in range(sz):
				var dx := (float(x) - half) / half
				var r := sqrt(dx * dx + dy * dy)
				if r >= 1.0:
					img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.0))
				else:
					var falloff := pow(1.0 - r, 2.35)
					img.set_pixel(x, y, Color(1.0, 1.0, 1.0, falloff))
		_torch_glow_tex = ImageTexture.create_from_image(img)
	return _torch_glow_tex


class TorchGlowLayer extends Node2D:
	var room: Node2D = null
	var glow_tex: ImageTexture = null

	func _draw() -> void:
		if room == null or not is_instance_valid(room):
			return
		var anchors: Array = room.get("_torch_anchors")
		var t: float = float(room.get("_ambient_time"))
		var tex: ImageTexture = glow_tex
		for anchor in anchors:
			if not (anchor is Dictionary):
				continue
			var pos: Vector2 = anchor.get("pos", Vector2.ZERO)
			var inward: Vector2 = anchor.get("inward", Vector2.DOWN)
			var phase: float = float(anchor.get("phase", 0.0))
			var flicker: float = 0.90 + 0.10 * (0.5 + 0.5 * sin(t * 7.2 + phase) * cos(t * 4.3 + phase * 1.7))
			var glow_center: Vector2 = pos + inward * 26.0
			if tex != null:
				var outer_r: float = 112.0 * (0.96 + 0.04 * flicker)
				var outer_rect := Rect2(glow_center - Vector2(outer_r, outer_r), Vector2(outer_r * 2.0, outer_r * 2.0))
				draw_texture_rect(tex, outer_rect, false, Color(0.95, 0.48, 0.16, 0.17 * flicker))
				var inner_r: float = 52.0 * (0.94 + 0.06 * flicker)
				var inner_rect := Rect2(glow_center - Vector2(inner_r, inner_r), Vector2(inner_r * 2.0, inner_r * 2.0))
				draw_texture_rect(tex, inner_rect, false, Color(1.0, 0.74, 0.30, 0.18 * flicker))
			else:
				draw_circle(glow_center, 78.0 * (0.96 + 0.04 * flicker), Color(0.96, 0.50, 0.16, minf(0.14, 0.065 * flicker)))


class AmbientDustLayer extends Node2D:
	var room: Node2D = null

	func _draw() -> void:
		if room == null or not is_instance_valid(room):
			return
		var dust: Array = room.get("_ambient_dust")
		var t: float = float(room.get("_ambient_time"))
		for mote in dust:
			if not (mote is Dictionary):
				continue
			var pos: Vector2 = mote.get("pos", Vector2.ZERO)
			var sz: float = float(mote.get("size", 2.4))
			var ph: float = float(mote.get("phase", 0.0))
			var base_a: float = float(mote.get("alpha", 0.16))
			var a: float = clampf(base_a * (0.88 + 0.12 * sin(t * 1.6 + ph)), 0.12, 0.22)
			draw_circle(pos, sz + 0.9, Color(0.07, 0.06, 0.09, a * 0.65))
			draw_circle(pos, sz, Color(0.76, 0.72, 0.66, a))


class TorchDecorLayer extends Node2D:
	var room: Node2D = null

	func _draw() -> void:
		if room == null or not is_instance_valid(room):
			return
		var anchors: Array = room.get("_torch_anchors")
		var t: float = float(room.get("_ambient_time"))
		var iron_fill := Color(0.24, 0.22, 0.27, 1.0)
		var iron_rim := Color(0.36, 0.33, 0.40, 1.0)
		var ink := Color(0.07, 0.06, 0.09, 1.0)

		for anchor in anchors:
			if not (anchor is Dictionary):
				continue
			var pos: Vector2 = anchor.get("pos", Vector2.ZERO)
			var inward: Vector2 = anchor.get("inward", Vector2.DOWN)
			var phase: float = float(anchor.get("phase", 0.0))
			var tangent := Vector2(-inward.y, inward.x)

			# 铁质火把壁架（深墨描边 + 哑光铁色填充 + 火把托碗）
			var base_a := pos - tangent * 7.0 - inward * 2.0
			var base_b := pos + tangent * 7.0 - inward * 2.0
			var tip := pos + inward * 10.0
			draw_line(base_a, base_b, ink, 5.5)
			draw_line(base_a, base_b, iron_fill, 3.0)
			draw_line(pos, tip, ink, 5.0)
			draw_line(pos, tip, iron_fill, 2.8)
			draw_circle(tip, 5.2, ink)
			draw_circle(tip, 3.6, iron_rim)

			# 摇曳的暖橙/暖黄火焰多边形
			var flicker := sin(t * 9.5 + phase) * 1.8 + cos(t * 5.1 + phase * 0.7) * 0.8
			var sway := cos(t * 6.8 + phase * 1.4) * 1.5
			var flame_base := tip + Vector2(0.0, -2.0)
			var outer_h := 12.5 + flicker
			var outer_poly := PackedVector2Array([
				flame_base + Vector2(-4.4, 1.0),
				flame_base + Vector2(-3.2 + sway * 0.4, -outer_h * 0.52),
				flame_base + Vector2(sway, -outer_h),
				flame_base + Vector2(3.2 + sway * 0.4, -outer_h * 0.52),
				flame_base + Vector2(4.4, 1.0),
			])
			var ink_poly := PackedVector2Array([
				flame_base + Vector2(-5.8, 2.2),
				flame_base + Vector2(-4.6 + sway * 0.4, -outer_h * 0.52),
				flame_base + Vector2(sway, -outer_h - 1.8),
				flame_base + Vector2(4.6 + sway * 0.4, -outer_h * 0.52),
				flame_base + Vector2(5.8, 2.2),
			])
			var inner_h := 7.2 + flicker * 0.65
			var inner_poly := PackedVector2Array([
				flame_base + Vector2(-2.2, 0.4),
				flame_base + Vector2(-1.6 + sway * 0.5, -inner_h * 0.5),
				flame_base + Vector2(sway * 0.75, -inner_h),
				flame_base + Vector2(1.6 + sway * 0.5, -inner_h * 0.5),
				flame_base + Vector2(2.2, 0.4),
			])
			draw_colored_polygon(ink_poly, ink)
			draw_colored_polygon(outer_poly, Color(0.95, 0.52, 0.16, 0.94))
			draw_colored_polygon(inner_poly, Color(1.0, 0.86, 0.42, 0.96))

			# 2 粒轻柔上浮余烬微光（纯周期三角函数，零动态内存分配）
			for sp_i in range(2):
				var sp_t := fmod(t * (0.68 + float(sp_i) * 0.24) + phase * 0.37 + float(sp_i) * 0.5, 1.0)
				var sp_alpha := sin(sp_t * PI) * 0.72
				if sp_alpha > 0.05:
					var sp_pos := flame_base + Vector2(sin(sp_t * 5.2 + phase + float(sp_i) * 2.1) * 4.5, -10.0 - sp_t * 22.0)
					draw_circle(sp_pos, 1.4 * (1.0 - sp_t * 0.4), Color(1.0, 0.80, 0.34, sp_alpha))


static func setup(room: Node2D, arena_half_size: Vector2) -> void:
	room._torch_anchors.clear()
	room._ambient_dust.clear()
	room._ambient_time = 0.0

	if room._torch_glow_layer != null and is_instance_valid(room._torch_glow_layer):
		room._torch_glow_layer.queue_free()
	if room._ambient_dust_layer != null and is_instance_valid(room._ambient_dust_layer):
		room._ambient_dust_layer.queue_free()
	if room._torch_decor_layer != null and is_instance_valid(room._torch_decor_layer):
		room._torch_decor_layer.queue_free()

	var hw := arena_half_size.x
	var hh := arena_half_size.y

	# 6 盏对称左右石墙火把（彻底避开顶部 HUD/Boss血条/双传送门/教学卡片 与 底部技能栏）
	var anchor_defs: Array[Dictionary] = [
		{"pos": Vector2(-hw + 4.0, -hh * 0.62), "inward": Vector2.RIGHT, "phase": 0.4},
		{"pos": Vector2(-hw + 4.0, 0.0), "inward": Vector2.RIGHT, "phase": 1.9},
		{"pos": Vector2(-hw + 4.0, hh * 0.62), "inward": Vector2.RIGHT, "phase": 3.4},
		{"pos": Vector2(hw - 4.0, -hh * 0.62), "inward": Vector2.LEFT, "phase": 4.8},
		{"pos": Vector2(hw - 4.0, 0.0), "inward": Vector2.LEFT, "phase": 6.1},
		{"pos": Vector2(hw - 4.0, hh * 0.62), "inward": Vector2.LEFT, "phase": 7.5},
	]
	for a_def in anchor_defs:
		room._torch_anchors.append(a_def)

	# 固定容量预分配尘埃池（18 粒，无动态节点分配/GC）
	var min_x := -hw + 28.0
	var max_x := hw - 28.0
	var min_y := -hh + 28.0
	var max_y := hh - 28.0
	var cols := 6
	var rows := 3
	for i in range(AMBIENT_DUST_COUNT):
		var col_idx := i % cols
		var row_idx := int(i / cols) % rows
		var fx := (float(col_idx) + 0.5) / float(cols)
		var fy := (float(row_idx) + 0.5) / float(rows)
		var px := lerpf(min_x, max_x, fx) + sin(float(i) * 2.13) * 42.0
		var py := lerpf(min_y, max_y, fy) + cos(float(i) * 1.79) * 34.0
		px = clampf(px, min_x, max_x)
		py = clampf(py, min_y, max_y)
		var vx := sin(float(i) * 1.61 + 0.5) * 9.5
		var vy := -7.5 - fmod(float(i) * 1.9, 6.5)
		var sz := 2.0 + fmod(float(i) * 0.37, 1.5)
		var ph := float(i) * 0.85
		var alpha := 0.12 + fmod(float(i) * 0.023, 0.10)
		room._ambient_dust.append({
			"pos": Vector2(px, py),
			"vel": Vector2(vx, vy),
			"size": sz,
			"phase": ph,
			"alpha": clampf(alpha, 0.12, 0.22),
		})

	room._torch_glow_layer = TorchGlowLayer.new()
	room._torch_glow_layer.name = "TorchGlowLayer"
	room._torch_glow_layer.z_index = -5
	room._torch_glow_layer.room = room
	room._torch_glow_layer.glow_tex = _get_torch_glow_texture()
	room.add_child(room._torch_glow_layer)

	room._ambient_dust_layer = AmbientDustLayer.new()
	room._ambient_dust_layer.name = "AmbientDustLayer"
	room._ambient_dust_layer.z_index = -4
	room._ambient_dust_layer.room = room
	room.add_child(room._ambient_dust_layer)

	room._torch_decor_layer = TorchDecorLayer.new()
	room._torch_decor_layer.name = "TorchDecorLayer"
	room._torch_decor_layer.z_index = 1
	room._torch_decor_layer.room = room
	room.add_child(room._torch_decor_layer)

	room._torch_glow_layer.queue_redraw()
	room._ambient_dust_layer.queue_redraw()
	room._torch_decor_layer.queue_redraw()


static func update(room: Node2D, arena_half_size: Vector2, delta: float) -> void:
	room._ambient_time += delta
	var min_x := -arena_half_size.x + 28.0
	var max_x := arena_half_size.x - 28.0
	var min_y := -arena_half_size.y + 28.0
	var max_y := arena_half_size.y - 28.0

	for mote in room._ambient_dust:
		var pos: Vector2 = mote["pos"]
		var vel: Vector2 = mote["vel"]
		var ph: float = float(mote["phase"])
		pos += vel * delta + Vector2(sin(room._ambient_time * 0.9 + ph) * 6.0, cos(room._ambient_time * 0.7 + ph * 1.3) * 4.0) * delta
		if pos.x < min_x:
			pos.x = max_x
		elif pos.x > max_x:
			pos.x = min_x
		if pos.y < min_y:
			pos.y = max_y
		elif pos.y > max_y:
			pos.y = min_y
		mote["pos"] = pos

	if room._torch_glow_layer != null and is_instance_valid(room._torch_glow_layer):
		room._torch_glow_layer.queue_redraw()
	if room._ambient_dust_layer != null and is_instance_valid(room._ambient_dust_layer):
		room._ambient_dust_layer.queue_redraw()
	if room._torch_decor_layer != null and is_instance_valid(room._torch_decor_layer):
		room._torch_decor_layer.queue_redraw()


static func get_stats(room: Node2D) -> Dictionary:
	return {
		"torch_count": room._torch_anchors.size(),
		"dust_count": room._ambient_dust.size(),
		"torch_glow_z": room._torch_glow_layer.z_index if (room._torch_glow_layer != null and is_instance_valid(room._torch_glow_layer)) else -5,
		"dust_z": room._ambient_dust_layer.z_index if (room._ambient_dust_layer != null and is_instance_valid(room._ambient_dust_layer)) else -4,
		"torch_decor_z": room._torch_decor_layer.z_index if (room._torch_decor_layer != null and is_instance_valid(room._torch_decor_layer)) else 1,
	}
