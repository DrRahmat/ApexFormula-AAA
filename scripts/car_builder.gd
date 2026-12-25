extends RefCounted

const GameData = preload("res://scripts/game_data.gd")
const CarPaintShader = preload("res://shaders/car_paint.gdshader")

# Builds a sculpted 2026-spec F1 car (forward direction = -Z in Godot 3D convention!)
static func create_car(livery_idx: int, compound: int, is_ghost: bool) -> Dictionary:
	var liveries: Array = GameData.get_liveries()
	var liv: Dictionary = liveries[clampi(livery_idx, 0, liveries.size() - 1)]

	var root := Node3D.new()
	root.name = "GhostCar" if is_ghost else ("FormulaCar_" + String(liv["code"]))

	# Materials
	var paint_mat: Material
	var accent_mat := StandardMaterial3D.new()
	var carbon_mat := StandardMaterial3D.new()
	var tyre_mat := StandardMaterial3D.new()
	var ring_mat := StandardMaterial3D.new()
	var alloy_mat := StandardMaterial3D.new()
	var visor_mat := StandardMaterial3D.new()
	var disc_mat := StandardMaterial3D.new()
	var rain_mat := StandardMaterial3D.new()
	var exh_mat := StandardMaterial3D.new()

	if is_ghost:
		var g := StandardMaterial3D.new()
		g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		g.albedo_color = Color(0.35, 0.85, 1.0, 0.30)
		paint_mat = g
		accent_mat = g
		carbon_mat = g
		tyre_mat = g
		ring_mat = g
		alloy_mat = g
		visor_mat = g
	else:
		var sm := ShaderMaterial.new()
		sm.shader = CarPaintShader
		sm.set_shader_parameter("primary_color", liv["pri"])
		sm.set_shader_parameter("secondary_color", liv["sec"])
		sm.set_shader_parameter("accent_color", liv["acc"])
		sm.set_shader_parameter("metallic_val", float(liv["met"]))
		sm.set_shader_parameter("roughness_val", float(liv["rough"]))
		paint_mat = sm

		accent_mat.albedo_color = liv["acc"]
		accent_mat.metallic = 0.45
		accent_mat.roughness = 0.14
		accent_mat.clearcoat_enabled = true

		carbon_mat.albedo_color = Color(0.09, 0.095, 0.115)
		carbon_mat.metallic = 0.25
		carbon_mat.roughness = 0.34

		tyre_mat.albedo_color = Color(0.08, 0.085, 0.095)
		tyre_mat.roughness = 0.78

		ring_mat.albedo_color = GameData.tyre_color(compound)
		ring_mat.emission_enabled = true
		ring_mat.emission = GameData.tyre_color(compound) * 0.25

		alloy_mat.albedo_color = Color(0.74, 0.77, 0.82)
		alloy_mat.metallic = 0.88
		alloy_mat.roughness = 0.18

		visor_mat.albedo_color = Color(0.05, 0.07, 0.12)
		visor_mat.metallic = 0.92
		visor_mat.roughness = 0.05

	disc_mat.albedo_color = Color(0.18, 0.19, 0.22)
	disc_mat.emission_enabled = true
	disc_mat.emission = Color(0, 0, 0)

	rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_mat.albedo_color = Color(0.25, 0.04, 0.04)

	exh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	exh_mat.albedo_color = Color(0.14, 0.14, 0.16)

	# Visual model sub-root rotated 180 deg around Y so local +Z in car coords maps to Godot -Z forward!
	var body := Node3D.new()
	body.name = "Body"
	body.rotation.y = PI
	root.add_child(body)

	# 1. Lofted Monocoque Chassis & Nose Cone
	var chassis_mesh: ArrayMesh = _build_loft([
		Vector4(-2.12, 0.36, 0.14, 0.14),
		Vector4(-1.72, 0.44, 0.28, 0.24),
		Vector4(-1.05, 0.52, 0.38, 0.32),
		Vector4(-0.25, 0.55, 0.42, 0.34),
		Vector4( 0.45, 0.48, 0.36, 0.24),
		Vector4( 1.15, 0.40, 0.24, 0.16),
		Vector4( 1.85, 0.30, 0.14, 0.10),
		Vector4( 2.48, 0.21, 0.07, 0.05)
	], 14)
	_add_mesh(body, chassis_mesh, paint_mat, Vector3.ZERO)

	# 2. Lofted Sidepods
	var pod_mesh: ArrayMesh = _build_loft([
		Vector4(-1.42, -0.05, 0.08, 0.09),
		Vector4(-0.82,  0.00, 0.22, 0.19),
		Vector4(-0.10,  0.04, 0.32, 0.24),
		Vector4( 0.48,  0.05, 0.30, 0.22),
		Vector4( 0.80,  0.02, 0.22, 0.16)
	], 12)
	_add_mesh(body, pod_mesh, paint_mat, Vector3(-0.62, 0.38, -0.18))
	_add_mesh(body, pod_mesh, paint_mat, Vector3( 0.62, 0.38, -0.18))
	_add_box(body, Vector3(0.40, 0.24, 0.08), carbon_mat, Vector3(-0.62, 0.42, 0.62))
	_add_box(body, Vector3(0.40, 0.24, 0.08), carbon_mat, Vector3( 0.62, 0.42, 0.62))

	# 3. Venturi Floor, Floor Edges, Diffuser, Shark-Fin & T-Cam
	_add_box(body, Vector3(1.86, 0.07, 3.65), carbon_mat, Vector3(0.0, 0.14, -0.18))
	_add_box(body, Vector3(0.06, 0.11, 3.10), accent_mat, Vector3(-0.92, 0.18, -0.15))
	_add_box(body, Vector3(0.06, 0.11, 3.10), accent_mat, Vector3( 0.92, 0.18, -0.15))
	_add_box(body, Vector3(1.18, 0.22, 0.55), carbon_mat, Vector3(0.0, 0.20, -2.05), Vector3(-16, 0, 0))
	_add_box(body, Vector3(0.06, 0.50, 1.48), paint_mat, Vector3(0.0, 0.86, -0.95))
	_add_box(body, Vector3(0.32, 0.28, 0.45), carbon_mat, Vector3(0.0, 0.94, -0.15))
	_add_box(body, Vector3(0.42, 0.06, 0.14), accent_mat, Vector3(0.0, 1.13, -0.12))

	# 4. Multi-element Front Wing
	var fw_group := Node3D.new()
	fw_group.position = Vector3(0.0, 0.18, 2.38)
	body.add_child(fw_group)
	_add_box(fw_group, Vector3(1.94, 0.055, 0.44), paint_mat, Vector3.ZERO, Vector3(4, 0, 0))
	_add_box(fw_group, Vector3(1.82, 0.045, 0.26), accent_mat, Vector3(0, 0.06, -0.14), Vector3(14, 0, 0))
	_add_box(fw_group, Vector3(1.66, 0.040, 0.20), carbon_mat, Vector3(0, 0.11, -0.24), Vector3(22, 0, 0))
	_add_box(fw_group, Vector3(0.05, 0.34, 0.54), paint_mat, Vector3(-0.98, 0.14, -0.04), Vector3(0, 0, -8))
	_add_box(fw_group, Vector3(0.05, 0.34, 0.54), paint_mat, Vector3( 0.98, 0.14, -0.04), Vector3(0, 0,  8))

	# 5. Rear Wing + Animated DRS Flap + FIA Rain Light + Exhaust
	var rw_group := Node3D.new()
	rw_group.position = Vector3(0.0, 0.88, -2.02)
	body.add_child(rw_group)
	_add_box(rw_group, Vector3(0.08, 0.58, 0.34), carbon_mat, Vector3(0, -0.28, 0.08))
	_add_box(rw_group, Vector3(1.24, 0.06, 0.36), paint_mat, Vector3(0, -0.05, 0), Vector3(8, 0, 0))
	_add_box(rw_group, Vector3(0.05, 0.52, 0.58), paint_mat, Vector3(-0.63, 0.06, -0.02))
	_add_box(rw_group, Vector3(0.05, 0.52, 0.58), paint_mat, Vector3( 0.63, 0.06, -0.02))

	var drs_pivot := Node3D.new()
	drs_pivot.position = Vector3(0.0, 0.14, -0.14)
	rw_group.add_child(drs_pivot)
	_add_box(drs_pivot, Vector3(1.20, 0.045, 0.24), accent_mat, Vector3(0, 0.03, 0.10), Vector3(26, 0, 0))

	_add_box(body, Vector3(0.11, 0.19, 0.06), rain_mat, Vector3(0.0, 0.30, -2.32))
	_add_cyl(body, 0.075, 0.32, exh_mat, Vector3(0.0, 0.44, -2.24), Vector3(90, 0, 0))

	# 6. Cockpit, Halo, Driver Helmet & Animated Steering Wheel
	_add_box(body, Vector3(0.56, 0.22, 0.92), carbon_mat, Vector3(0.0, 0.54, 0.12))
	_add_box(body, Vector3(0.06, 0.36, 0.07), carbon_mat, Vector3(0.0, 0.78, 0.64), Vector3(-38, 0, 0))
	_add_box(body, Vector3(0.065, 0.065, 0.86), carbon_mat, Vector3(-0.27, 0.86, 0.22), Vector3(8, -14, 0))
	_add_box(body, Vector3(0.065, 0.065, 0.86), carbon_mat, Vector3( 0.27, 0.86, 0.22), Vector3(8,  14, 0))

	var helm_mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.17
	sph.height = 0.34
	helm_mi.mesh = sph
	helm_mi.material_override = accent_mat
	helm_mi.position = Vector3(0.0, 0.78, 0.02)
	body.add_child(helm_mi)
	_add_box(helm_mi, Vector3(0.24, 0.10, 0.14), visor_mat, Vector3(0.0, 0.02, 0.12))

	var steer_pivot := Node3D.new()
	steer_pivot.position = Vector3(0.0, 0.64, 0.54)
	body.add_child(steer_pivot)
	_add_box(steer_pivot, Vector3(0.28, 0.16, 0.04), carbon_mat, Vector3.ZERO)

	# 7. Four Wheels with Compound Rings + Glowing Carbon Brake Discs
	var wheel_spins: Array = []
	var front_steers: Array = []
	var w_positions: Array = [
		Vector3(-0.92, 0.35,  1.56),
		Vector3( 0.92, 0.35,  1.56),
		Vector3(-0.94, 0.37, -1.48),
		Vector3( 0.94, 0.37, -1.48)
	]

	for i in range(4):
		var is_front: bool = i < 2
		var side: float = -1.0 if (i % 2 == 0) else 1.0
		var rad: float = 0.345 if is_front else 0.365
		var wid: float = 0.36 if is_front else 0.44

		_add_box(body, Vector3(0.70, 0.045, 0.08), carbon_mat, Vector3(side * 0.56, 0.36, w_positions[i].z), Vector3(0, 0, side * -4.0))

		var pivot := Node3D.new()
		pivot.position = w_positions[i]
		body.add_child(pivot)
		if is_front:
			front_steers.append(pivot)

		# Glowing brake disc
		_add_cyl(pivot, rad * 0.58, 0.06, disc_mat, Vector3(-side * wid * 0.30, 0, 0), Vector3(0, 0, 90))

		var spin := Node3D.new()
		pivot.add_child(spin)
		wheel_spins.append(spin)

		_add_cyl(spin, rad, wid, tyre_mat, Vector3.ZERO, Vector3(0, 0, 90))
		# Pirelli compound ring torus/cylinder cap
		_add_cyl(spin, rad * 0.80, wid + 0.015, ring_mat, Vector3.ZERO, Vector3(0, 0, 90))
		_add_cyl(spin, rad * 0.64, wid + 0.025, tyre_mat, Vector3.ZERO, Vector3(0, 0, 90))
		_add_cyl(spin, rad * 0.52, wid + 0.032, alloy_mat, Vector3.ZERO, Vector3(0, 0, 90))

	return {
		"root": root,
		"wheel_spins": wheel_spins,
		"front_steers": front_steers,
		"drs_pivot": drs_pivot,
		"steer_wheel": steer_pivot,
		"fw_group": fw_group,
		"paint_mat": paint_mat,
		"disc_mat": disc_mat,
		"rain_mat": rain_mat,
		"exh_mat": exh_mat,
		"spin_angle": 0.0,
		"drs_val": 0.0,
		"brake_heat": 0.0
	}

static func update_car_visual(vis: Dictionary, speed_ms: float, steer: float, braking: bool,
		drs_open: bool, ers_on: bool, rain: bool, damage: float, dt: float) -> void:
	var spin_ang: float = fmod(float(vis["spin_angle"]) + (speed_ms / 0.35) * dt, TAU)
	vis["spin_angle"] = spin_ang
	var spins: Array = vis["wheel_spins"]
	for s in spins:
		(s as Node3D).rotation.x = spin_ang

	var steer_rad: float = deg_to_rad(clampf(steer, -1.0, 1.0) * 25.0)
	var f_steers: Array = vis["front_steers"]
	for fs in f_steers:
		(fs as Node3D).rotation.y = -steer_rad

	var sw: Node3D = vis["steer_wheel"]
	sw.rotation = Vector3(deg_to_rad(18.0), 0.0, steer_rad * 2.1)

	var drs_v: float = move_toward(float(vis["drs_val"]), 1.0 if drs_open else 0.0, dt * 8.0)
	vis["drs_val"] = drs_v
	(vis["drs_pivot"] as Node3D).rotation.x = deg_to_rad(-drs_v * 30.0)

	var target_heat: float = 1.0 if (braking and speed_ms > 18.0) else 0.0
	var heat: float = move_toward(float(vis["brake_heat"]), target_heat, dt * (4.5 if target_heat > float(vis["brake_heat"]) else 1.4))
	vis["brake_heat"] = heat
	var dm: StandardMaterial3D = vis["disc_mat"]
	dm.emission = Color(1.0, 0.28, 0.04) * (heat * 3.2)

	var rm: StandardMaterial3D = vis["rain_mat"]
	var blink: bool = braking or (rain and sin(Time.get_ticks_msec() * 0.022) > 0.0)
	rm.albedo_color = Color(3.4, 0.12, 0.10) if blink else Color(0.22, 0.04, 0.04)

	var em: StandardMaterial3D = vis["exh_mat"]
	em.albedo_color = Color(0.35, 2.2, 3.6) if ers_on else Color(0.16, 0.16, 0.18)

	(vis["fw_group"] as Node3D).rotation.z = deg_to_rad((damage - 0.25) * 9.0 if damage > 0.25 else 0.0)
	var pm: Material = vis["paint_mat"]
	if pm is ShaderMaterial:
		(pm as ShaderMaterial).set_shader_parameter("damage_val", damage)
		(pm as ShaderMaterial).set_shader_parameter("wetness_val", 0.88 if rain else 0.0)

static func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

static func _add_box(parent: Node3D, size: Vector3, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

static func _add_cyl(parent: Node3D, radius: float, height: float, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 18
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

static func _build_loft(secs: Array, ring_segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: int = secs.size()
	var cols: int = ring_segs + 1
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()

	for r in range(rows):
		var v: float = float(r) / float(rows - 1)
		var s: Vector4 = secs[r]
		for c in range(cols):
			var u: float = float(c) / float(ring_segs)
			var ang: float = u * TAU
			var ca: float = cos(ang)
			var sa: float = sin(ang)
			var sx: float = signf(ca) * pow(absf(ca), 0.72) * s.z
			var sy: float = signf(sa) * pow(absf(sa), 0.48 if sa < 0.0 else 0.78) * s.w
			verts.append(Vector3(sx, s.y + sy, s.x))
			uvs.append(Vector2(u, v))

	for r in range(rows - 1):
		for c in range(ring_segs):
			var a: int = r * cols + c
			var b: int = (r + 1) * cols + c
			var d: int = (r + 1) * cols + (c + 1)
			var e: int = r * cols + (c + 1)
			st.set_uv(uvs[a]); st.add_vertex(verts[a])
			st.set_uv(uvs[e]); st.add_vertex(verts[e])
			st.set_uv(uvs[b]); st.add_vertex(verts[b])
			st.set_uv(uvs[b]); st.add_vertex(verts[b])
			st.set_uv(uvs[e]); st.add_vertex(verts[e])
			st.set_uv(uvs[d]); st.add_vertex(verts[d])

	st.generate_normals()
	return st.commit()
