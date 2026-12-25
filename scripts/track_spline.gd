extends RefCounted

var half_width: float = 10.0
var total_length: float = 1.0
var points: PackedVector3Array = PackedVector3Array()
var tangents: PackedVector3Array = PackedVector3Array()
var rights: PackedVector3Array = PackedVector3Array()
var ups: PackedVector3Array = PackedVector3Array()
var cum_len: PackedFloat32Array = PackedFloat32Array()
var signed_curv: PackedFloat32Array = PackedFloat32Array()
var racing_lat: PackedFloat32Array = PackedFloat32Array()

func setup(circuit: Dictionary, samples_per_seg: int = 28) -> void:
	half_width = float(circuit["half_width"])
	var cp: PackedVector3Array = circuit["points"]
	var banks: PackedFloat32Array = circuit["banks"]
	var n: int = cp.size()
	var total: int = n * samples_per_seg

	points.resize(total)
	tangents.resize(total)
	rights.resize(total)
	ups.resize(total)
	cum_len.resize(total + 1)
	signed_curv.resize(total)
	racing_lat.resize(total)

	var bank_degs := PackedFloat32Array()
	bank_degs.resize(total)

	for seg in range(n):
		var p0: Vector3 = cp[(seg - 1 + n) % n]
		var p1: Vector3 = cp[seg]
		var p2: Vector3 = cp[(seg + 1) % n]
		var p3: Vector3 = cp[(seg + 2) % n]
		var b1: float = banks[seg] if banks.size() == n else 0.0
		var b2: float = banks[(seg + 1) % n] if banks.size() == n else 0.0

		for j in range(samples_per_seg):
			var t: float = float(j) / float(samples_per_seg)
			var idx: int = seg * samples_per_seg + j
			points[idx] = _catmull_rom(p0, p1, p2, p3, t)
			bank_degs[idx] = lerpf(b1, b2, smoothstep(0.0, 1.0, t))

	cum_len[0] = 0.0
	for i in range(total):
		var prev_i: int = (i - 1 + total) % total
		var next_i: int = (i + 1) % total
		var fwd: Vector3 = (points[next_i] - points[prev_i]).normalized()
		tangents[i] = fwd
		# Right-hand coordinate system: forward.cross(UP) points RIGHT of direction of travel
		var flat_right: Vector3 = fwd.cross(Vector3.UP).normalized()
		var bank_q := Quaternion(fwd, deg_to_rad(bank_degs[i]))
		var r_vec: Vector3 = (bank_q * flat_right).normalized()
		rights[i] = r_vec
		ups[i] = r_vec.cross(fwd).normalized()
		cum_len[i + 1] = cum_len[i] + points[i].distance_to(points[next_i])

	total_length = maxf(1.0, cum_len[total])

	for i in range(total):
		var prev_i: int = (i - 2 + total) % total
		var next_i: int = (i + 2) % total
		var t0 := Vector3(tangents[prev_i].x, 0.0, tangents[prev_i].z).normalized()
		var t1 := Vector3(tangents[next_i].x, 0.0, tangents[next_i].z).normalized()
		var cross_y: float = t0.x * t1.z - t0.z * t1.x
		var d: float = clampf(t0.dot(t1), -1.0, 1.0)
		var ang: float = acos(d) * (-1.0 if cross_y >= 0.0 else 1.0)
		var dist: float = maxf(0.5, points[prev_i].distance_to(points[next_i]))
		signed_curv[i] = ang / dist

	for i in range(total):
		var ch: float = signed_curv[i]
		var ca: float = signed_curv[(i + 6) % total]
		var cb: float = signed_curv[(i - 6 + total) % total]
		var raw: float = clampf((ch * 1.4 - (ca + cb) * 0.35) * 95.0, -0.68, 0.68)
		racing_lat[i] = raw * half_width

func wrap_dist(s: float) -> float:
	var r: float = fmod(s, total_length)
	return r + total_length if r < 0.0 else r

func _index_and_frac(s: float) -> Vector2:
	var d: float = wrap_dist(s)
	var lo: int = 0
	var hi: int = points.size() - 1
	while lo < hi:
		var mid: int = (lo + hi + 1) >> 1
		if cum_len[mid] <= d:
			lo = mid
		else:
			hi = mid - 1
	var seg_len: float = maxf(0.0001, cum_len[lo + 1] - cum_len[lo])
	var f: float = clampf((d - cum_len[lo]) / seg_len, 0.0, 1.0)
	return Vector2(float(lo), f)

func pos_at(s: float, lateral: float = 0.0, y_off: float = 0.0) -> Vector3:
	var inf: Vector2 = _index_and_frac(s)
	var i: int = int(inf.x)
	var f: float = inf.y
	var ni: int = (i + 1) % points.size()
	var p: Vector3 = points[i].lerp(points[ni], f)
	var r: Vector3 = rights[i].lerp(rights[ni], f).normalized()
	var u: Vector3 = ups[i].lerp(ups[ni], f).normalized()
	return p + r * lateral + u * y_off

func forward_at(s: float) -> Vector3:
	var inf: Vector2 = _index_and_frac(s)
	var i: int = int(inf.x)
	return tangents[i].lerp(tangents[(i + 1) % points.size()], inf.y).normalized()

func right_at(s: float) -> Vector3:
	var inf: Vector2 = _index_and_frac(s)
	var i: int = int(inf.x)
	return rights[i].lerp(rights[(i + 1) % points.size()], inf.y).normalized()

func up_at(s: float) -> Vector3:
	var inf: Vector2 = _index_and_frac(s)
	var i: int = int(inf.x)
	return ups[i].lerp(ups[(i + 1) % points.size()], inf.y).normalized()

func signed_curvature_at(s: float) -> float:
	var inf: Vector2 = _index_and_frac(s)
	var i: int = int(inf.x)
	return lerpf(signed_curv[i], signed_curv[(i + 1) % points.size()], inf.y)

func curvature_at(s: float) -> float:
	return absf(signed_curvature_at(s))

func ideal_lateral_at(s: float) -> float:
	var inf: Vector2 = _index_and_frac(s)
	var i: int = int(inf.x)
	return lerpf(racing_lat[i], racing_lat[(i + 1) % points.size()], inf.y)

func speed_limit_at(s: float, grip: float = 1.0) -> float:
	var k: float = curvature_at(s)
	if k < 0.0022:
		return 108.0
	var lat_accel: float = 34.5 * clampf(grip, 0.55, 1.25)
	return clampf(sqrt(lat_accel / maxf(0.0022, k)), 28.0, 108.0)

func min_speed_limit_ahead(s: float, window_m: float, grip: float) -> Vector2:
	var min_v: float = 108.0
	var apex_d: float = window_m
	for step in range(1, 13):
		var d: float = (float(step) / 12.0) * window_m
		var v: float = speed_limit_at(s + d, grip)
		if v < min_v:
			min_v = v
			apex_d = d
	return Vector2(min_v, apex_d)

static func _catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * (
		(2.0 * p1) +
		(-p0 + p2) * t +
		(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
		(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)
