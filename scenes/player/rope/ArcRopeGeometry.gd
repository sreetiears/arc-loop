extends RefCounted
## 雷绳几何与采样计算：折线长度、累计转向角、多边形面积/周长、定距电珠重建与锯齿电弧点生成。


static func compute_polyline_length(pts: Array[Vector2], start_idx: int, end_idx: int) -> float:
	var total := 0.0
	for i in range(start_idx, end_idx):
		total += pts[i].distance_to(pts[i + 1])
	return total


static func compute_turning_angle_deg(pts: Array[Vector2], start_idx: int, end_idx: int) -> float:
	if end_idx - start_idx < 2:
		return 0.0
	var total_rad := 0.0
	for i in range(start_idx, end_idx - 1):
		var v1 := pts[i + 1] - pts[i]
		var v2 := pts[i + 2] - pts[i + 1]
		if v1.length_squared() > 0.001 and v2.length_squared() > 0.001:
			total_rad += v1.angle_to(v2)
	return absf(rad_to_deg(total_rad))


static func calc_polygon_area(poly: PackedVector2Array) -> float:
	var n := poly.size()
	if n < 3:
		return 0.0
	var area := 0.0
	for i in range(n):
		var p1 := poly[i]
		var p2 := poly[(i + 1) % n]
		area += (p1.x * p2.y) - (p2.x * p1.y)
	return absf(area) * 0.5


static func calc_closed_perimeter(poly: PackedVector2Array) -> float:
	var n := poly.size()
	if n < 2:
		return 0.0
	var perim := 0.0
	for i in range(n):
		perim += poly[i].distance_to(poly[(i + 1) % n])
	return perim


static func is_point_in_or_near_polygon(point: Vector2, poly: PackedVector2Array, edge_tolerance: float) -> bool:
	if poly.size() < 3:
		return false
	if Geometry2D.is_point_in_polygon(point, poly):
		return true
	var tol_sq := edge_tolerance * edge_tolerance
	var count := poly.size()
	for i in range(count):
		var a := poly[i]
		var b := poly[(i + 1) % count]
		var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
		if point.distance_squared_to(closest) <= tol_sq:
			return true
	return false


static func rebuild_arc_nodes(
	trail_points: Array[Vector2],
	eff_spacing: float,
	eff_max_nodes: int,
	out_arc_nodes: Array[Vector2]
) -> void:
	out_arc_nodes.clear()
	if trail_points.is_empty():
		return

	out_arc_nodes.append(trail_points[0])
	var accumulated := 0.0
	for i in range(trail_points.size() - 1):
		var a := trail_points[i]
		var b := trail_points[i + 1]
		var seg_len := a.distance_to(b)
		if seg_len <= 0.001:
			continue
		var dir := (b - a) / seg_len
		var offset := 0.0
		while accumulated + (seg_len - offset) >= eff_spacing:
			var step_need := eff_spacing - accumulated
			offset += step_need
			out_arc_nodes.append(a + dir * offset)
			accumulated = 0.0
			if out_arc_nodes.size() >= eff_max_nodes:
				out_arc_nodes.remove_at(0)
		accumulated += (seg_len - offset)


static func build_jittered_zap_points(a: Vector2, b: Vector2, segs: int = 4) -> PackedVector2Array:
	var diff := b - a
	var dist := diff.length()
	if dist < 4.0:
		return PackedVector2Array([a, b])
	var perp := Vector2(-diff.y, diff.x) / dist
	var jitter_scale := clampf(dist * 0.14, 4.0, 11.0)
	var pts := PackedVector2Array()
	pts.append(a)
	for s in range(1, segs):
		var frac := float(s) / float(segs)
		var env := sin(frac * PI)
		var pt := a.lerp(b, frac) + perp * randf_range(-jitter_scale, jitter_scale) * env
		pts.append(pt)
	pts.append(b)
	return pts
