extends Control

var spline: RefCounted
var racers: Array = []
var min_x: float = 0.0
var max_x: float = 1.0
var min_z: float = 0.0
var max_z: float = 1.0

func set_track(sp: RefCounted) -> void:
	spline = sp
	if spline == null:
		return
	min_x = 1e9; max_x = -1e9; min_z = 1e9; max_z = -1e9
	var pts: PackedVector3Array = spline.points
	for p in pts:
		min_x = minf(min_x, p.x); max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z); max_z = maxf(max_z, p.z)
	var pad: float = 24.0
	min_x -= pad; max_x += pad; min_z -= pad; max_z += pad
	queue_redraw()

func update_racers(list: Array) -> void:
	racers = list
	queue_redraw()

func _world_to_local(p: Vector3) -> Vector2:
	var span: float = maxf(1.0, maxf(max_x - min_x, max_z - min_z))
	var ox: float = (span - (max_x - min_x)) * 0.5
	var oz: float = (span - (max_z - min_z)) * 0.5
	var ux: float = clampf((p.x - min_x + ox) / span, 0.0, 1.0)
	var uz: float = clampf((p.z - min_z + oz) / span, 0.0, 1.0)
	return Vector2(ux * size.x, uz * size.y)

func _draw() -> void:
	if spline == null or spline.points.size() < 4:
		return
	var pts: PackedVector3Array = spline.points
	var poly := PackedVector2Array()
	var step: int = maxi(1, pts.size() / 90)
	for i in range(0, pts.size(), step):
		poly.append(_world_to_local(pts[i]))
	poly.append(poly[0])
	draw_polyline(poly, Color(0.82, 0.88, 0.96, 0.85), 3.5, true)

	for r in racers:
		var rd: Dictionary = r
		if bool(rd["elim"]) or not is_instance_valid(rd["node"]):
			continue
		var wp: Vector3 = (rd["node"] as Node3D).global_position
		var mp: Vector2 = _world_to_local(wp)
		if bool(rd["is_player"]):
			draw_circle(mp, 7.5, Color(0.62, 0.94, 0.08, 0.35))
			draw_circle(mp, 4.8, Color(0.62, 0.94, 0.08))
		else:
			draw_circle(mp, 3.2, Color(0.95, 0.96, 1.0, 0.9))
