extends RefCounted

const WetAsphaltShader = preload("res://shaders/wet_asphalt.gdshader")

static func build_circuit(circuit: Dictionary, spline: RefCounted, rain: bool) -> Dictionary:
	var root := Node3D.new()
	root.name = "Circuit_" + String(circuit["name"])
	var hw: float = float(spline.half_width)
	var night: bool = bool(circuit["night"])
	var accent: Color = circuit["accent"]
	var theme: String = String(circuit["theme"])

	# 1. WorldEnvironment (ProceduralSky + ACES Filmic + HDR Glow + Atmospheric Fog)
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	var top_c: Color = circuit["sky_top"]
	var hor_c: Color = circuit["sky_hor"]
	var gnd_c: Color = circuit["ground"]
	if rain:
		top_c = top_c.lerp(Color(0.14, 0.17, 0.23), 0.65)
		hor_c = hor_c.lerp(Color(0.32, 0.37, 0.44), 0.65)

	sky_mat.sky_top_color = top_c
	sky_mat.sky_horizon_color = hor_c
	sky_mat.ground_horizon_color = hor_c * 0.75
	sky_mat.ground_bottom_color = gnd_c * 0.45
	sky_mat.sun_angle_max = 28.0
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08 if night else 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.85 if night else 0.48
	env.glow_bloom = 0.12
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = hor_c
	env.fog_density = 0.0022 if rain else (0.0014 if night else 0.00085)
	env.fog_sky_affect = 0.28
	world_env.environment = env
	root.add_child(world_env)

	# 2. Main Sun / Moon DirectionalLight3D
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-float(circuit["sun_elev"]), float(circuit["sun_azim"]), 0.0)
	sun.light_color = circuit["sun_col"]
	sun.light_energy = float(circuit["sun_energy"]) * (0.65 if rain else 1.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 135.0
	root.add_child(sun)

	# 3. Ground / Water Plane
	var gnd_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2400.0, 2400.0)
	gnd_mi.mesh = pm
	gnd_mi.position = Vector3(160.0, -0.45, 90.0)
	var gnd_mat := StandardMaterial3D.new()
	gnd_mat.albedo_color = gnd_c
	gnd_mat.roughness = 0.14 if theme == "harbour" else 0.88
	gnd_mat.metallic = 0.25 if theme == "harbour" else 0.02
	gnd_mi.material_override = gnd_mat
	root.add_child(gnd_mi)

	# 4. Wet/Dry Asphalt Road Ribbon + Kerbs + Runoff + Embankments + Barriers
	var road_mat := ShaderMaterial.new()
	road_mat.shader = WetAsphaltShader
	road_mat.set_shader_parameter("road_tint", Color(0.17, 0.18, 0.21) if night else Color(0.22, 0.23, 0.25))
	road_mat.set_shader_parameter("wetness", 0.92 if rain else 0.0)
	road_mat.set_shader_parameter("rain_amount", 1.0 if rain else 0.0)
	road_mat.set_shader_parameter("track_length", float(spline.total_length))
	_create_ribbon(root, spline, -hw, hw, 0.02, 3.0, road_mat)

	var runoff_mat := StandardMaterial3D.new()
	runoff_mat.albedo_color = Color(0.14, 0.16, 0.22) if night else Color(0.46, 0.44, 0.40)
	runoff_mat.roughness = 0.90
	_create_ribbon(root, spline, -(hw + 4.2), -(hw + 1.05), -0.02, 4.5, runoff_mat)
	_create_ribbon(root, spline,  (hw + 1.05),  (hw + 4.2), -0.02, 4.5, runoff_mat)

	var kerb_mat := StandardMaterial3D.new()
	kerb_mat.vertex_color_use_as_albedo = true
	kerb_mat.roughness = 0.55
	_create_kerb_ribbon(root, spline, -(hw + 1.15), -(hw - 0.15), 0.055)
	_create_kerb_ribbon(root, spline,  (hw - 0.15),  (hw + 1.15), 0.055)

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.14, 0.17, 0.24) if night else Color(0.86, 0.88, 0.92)
	wall_mat.roughness = 0.48
	_create_wall(root, spline, -(hw + 4.35), 1.35, 0.0, wall_mat, false)
	_create_wall(root, spline,  (hw + 4.35), 1.35, 0.0, wall_mat, true)

	var accent_rail := StandardMaterial3D.new()
	accent_rail.albedo_color = accent
	accent_rail.emission_enabled = true
	accent_rail.emission = accent * (2.2 if night else 0.7)
	_create_wall(root, spline, -(hw + 4.25), 0.18, 1.25, accent_rail, false)
	_create_wall(root, spline,  (hw + 4.25), 0.18, 1.25, accent_rail, true)

	# 5. Start/Finish Line, Grid Boxes, Pit Lane & FIA 5-Light Start Gantry
	var white_mat := StandardMaterial3D.new()
	white_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white_mat.albedo_color = Color(0.95, 0.96, 0.98)
	_place_flat_box(root, spline, 0.0, 0.0, hw * 1.92, 2.4, 0.045, white_mat)
	for i in range(12):
		var gs: float = -8.0 - float(i) * 6.8
		var glat: float = -2.8 if (i % 2 == 0) else 2.8
		_place_flat_box(root, spline, gs, glat, 2.6, 0.28, 0.044, white_mat)

	# Pit garages & green pit entry chevrons
	var pit_mat := StandardMaterial3D.new()
	pit_mat.albedo_color = Color(0.14, 0.16, 0.20)
	var pit_green := StandardMaterial3D.new()
	pit_green.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pit_green.albedo_color = Color(0.20, 0.95, 0.48)
	for b in range(-2, 3):
		var ps: float = float(b) * 14.0
		_place_oriented_box(root, spline, ps, hw + 8.6, 2.6, Vector3(6.5, 5.2, 12.2), pit_mat)
	for c_idx in range(7):
		_place_flat_box(root, spline, -70.0 + float(c_idx) * 9.0, hw - 1.3, 0.55, 3.5, 0.046, pit_green)

	var gantry_pods: Array = _build_gantry(root, spline, hw, accent)

	# 6. DRS Activation Arches, Floodlights & Grandstands / Landmarks
	var drs_zones: Array = circuit["drs"]
	var drs_mat := StandardMaterial3D.new()
	drs_mat.albedo_color = Color(0.22, 0.98, 0.42)
	drs_mat.emission_enabled = true
	drs_mat.emission = Color(0.22, 0.98, 0.42) * 2.0
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.16, 0.18, 0.22)
	steel_mat.metallic = 0.7

	for z in drs_zones:
		var zv: Vector2 = z
		var ds: float = zv.x * float(spline.total_length)
		var span: float = (hw + 4.2) * 2.0
		_place_oriented_box(root, spline, ds, -span * 0.5, 3.6, Vector3(0.55, 7.2, 0.55), steel_mat)
		_place_oriented_box(root, spline, ds,  span * 0.5, 3.6, Vector3(0.55, 7.2, 0.55), steel_mat)
		_place_oriented_box(root, spline, ds, 0.0, 7.0, Vector3(span, 0.55, 0.65), drs_mat)
		_place_flat_box(root, spline, ds, 0.0, hw * 1.9, 0.6, 0.045, drs_mat)

	_build_scenery(root, circuit, spline, hw, steel_mat)

	return {
		"root": root,
		"road_mat": road_mat,
		"gantry_pods": gantry_pods,
		"world_env": world_env
	}

static func set_gantry_lights(pods: Array, state: int) -> void:
	# state: 0 = all off, 1..5 = red pods lit, -1 = GREEN GO!
	for i in range(pods.size()):
		var m: StandardMaterial3D = pods[i]
		if state < 0:
			m.albedo_color = Color(0.2, 1.0, 0.4)
			m.emission = Color(0.2, 1.0, 0.4) * 3.2
		elif i < state:
			m.albedo_color = Color(1.0, 0.12, 0.10)
			m.emission = Color(1.0, 0.12, 0.10) * 3.4
		else:
			m.albedo_color = Color(0.08, 0.08, 0.10)
			m.emission = Color(0, 0, 0)

static func _build_gantry(root: Node3D, spline: RefCounted, hw: float, accent: Color) -> Array:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.14, 0.16, 0.20)
	steel.metallic = 0.72
	var span: float = (hw + 4.4) * 2.0
	_place_oriented_box(root, spline, 1.5, -span * 0.5, 4.4, Vector3(1.1, 8.8, 1.2), steel)
	_place_oriented_box(root, spline, 1.5,  span * 0.5, 4.4, Vector3(1.1, 8.8, 1.2), steel)
	_place_oriented_box(root, spline, 1.5, 0.0, 8.2, Vector3(span + 1.2, 1.7, 1.4), steel)

	var banner := StandardMaterial3D.new()
	banner.albedo_color = accent
	banner.emission_enabled = true
	banner.emission = accent * 1.4
	_place_oriented_box(root, spline, 1.1, 0.0, 8.8, Vector3(span - 2.0, 0.35, 0.2), banner)

	var pods: Array = []
	for i in range(5):
		var lat: float = float(i - 2) * 1.45
		_place_oriented_box(root, spline, 1.1, lat, 6.75, Vector3(0.85, 1.15, 0.55), steel)
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color(0.08, 0.08, 0.10)
		pm.emission_enabled = true
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.28
		sm.height = 0.56
		bulb.mesh = sm
		bulb.material_override = pm
		bulb.position = spline.pos_at(0.75, lat, 6.65)
		root.add_child(bulb)
		pods.append(pm)
	return pods

static func _build_scenery(root: Node3D, circuit: Dictionary, spline: RefCounted, hw: float, steel_mat: StandardMaterial3D) -> void:
	var night: bool = bool(circuit["night"])
	var theme: String = String(circuit["theme"])
	var accent: Color = circuit["accent"]
	var total_len: float = float(spline.total_length)

	# Spectator grandstands
	var stand_mat := StandardMaterial3D.new()
	stand_mat.albedo_color = Color(0.78, 0.22, 0.24)
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.90, 0.92, 0.96)
	var stand_s: Array = [-18.0, 58.0, 118.0, total_len * 0.35, total_len * 0.68]
	for idx in range(stand_s.size()):
		var side: float = -(hw + 14.0) if idx < 3 else (hw + 15.0)
		_place_oriented_box(root, spline, stand_s[idx], side, 3.2, Vector3(7.5, 6.4, 34.0), stand_mat)
		_place_oriented_box(root, spline, stand_s[idx], side, 7.6, Vector3(9.5, 0.45, 36.0), roof_mat)

	# Floodlight towers along circuit
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color.WHITE
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(0.9, 0.95, 1.0) * (3.0 if night else 0.8)
	var s_cur: float = 40.0
	var p_idx: int = 0
	while s_cur < total_len - 25.0:
		var side: float = -(hw + 7.0) if (p_idx % 2 == 0) else (hw + 7.0)
		_place_oriented_box(root, spline, s_cur, side, 7.5, Vector3(0.45, 15.0, 0.45), steel_mat)
		_place_oriented_box(root, spline, s_cur, side + (-1.3 if side > 0.0 else 1.3), 14.8, Vector3(2.6, 0.8, 1.4), lamp_mat)
		s_cur += 62.0
		p_idx += 1

	# Landmarks (Towers / Mountains / Trees)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(circuit["name"]))

	var bldg_mat := StandardMaterial3D.new()
	bldg_mat.albedo_color = Color(0.14, 0.18, 0.28) if night else Color(0.55, 0.65, 0.78)
	if night:
		bldg_mat.emission_enabled = true
		bldg_mat.emission = Color(0.18, 0.28, 0.48)

	var neon_mat := StandardMaterial3D.new()
	neon_mat.albedo_color = accent
	neon_mat.emission_enabled = true
	neon_mat.emission = accent * 2.4

	var foliage_mat := StandardMaterial3D.new()
	foliage_mat.albedo_color = Color(0.98, 0.62, 0.76) if theme == "sakura" else (Color(0.28, 0.48, 0.22) if theme == "desert" else Color(0.14, 0.36, 0.16))
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.32, 0.22, 0.15)
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.80, 0.56, 0.36) if theme == "desert" else Color(0.56, 0.62, 0.68)

	for k in range(48):
		var s: float = (float(k) / 48.0) * total_len
		var dir: float = 1.0 if (k % 2 == 0) else -1.0
		var dist: float = hw + 26.0 + rng.randf() * 44.0
		var pos: Vector3 = spline.pos_at(s, dir * dist, 0.0)
		if _too_close_to_track(spline, pos, hw + 15.0):
			continue

		if theme == "night" or theme == "harbour":
			var w: float = 11.0 + rng.randf() * 14.0
			var h: float = 18.0 + rng.randf() * (54.0 if night else 26.0)
			var d: float = 11.0 + rng.randf() * 14.0
			var box := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(w, h, d)
			box.mesh = bm
			box.material_override = bldg_mat
			box.position = Vector3(pos.x, h * 0.5 - 1.0, pos.z)
			root.add_child(box)
			if night:
				var crown := MeshInstance3D.new()
				var cm := BoxMesh.new()
				cm.size = Vector3(w + 0.5, 0.7, d + 0.5)
				crown.mesh = cm
				crown.material_override = neon_mat
				crown.position = Vector3(pos.x, h - 0.5, pos.z)
				root.add_child(crown)
		elif theme == "desert" or theme == "alpine":
			var r: float = 16.0 + rng.randf() * 26.0
			var h: float = 16.0 + rng.randf() * (48.0 if theme == "alpine" else 22.0)
			var mi := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = r * (0.15 if theme == "alpine" else 0.65)
			cyl.bottom_radius = r
			cyl.height = h
			mi.mesh = cyl
			mi.material_override = rock_mat
			mi.position = Vector3(pos.x, h * 0.45 - 2.0, pos.z)
			root.add_child(mi)
		else:
			var sc: float = 0.9 + rng.randf() * 0.8
			var tr := MeshInstance3D.new()
			var tc := CylinderMesh.new()
			tc.top_radius = 0.35 * sc
			tc.bottom_radius = 0.45 * sc
			tc.height = 4.6 * sc
			tr.mesh = tc
			tr.material_override = trunk_mat
			tr.position = Vector3(pos.x, pos.y + 1.8 * sc, pos.z)
			root.add_child(tr)

			var cr := MeshInstance3D.new()
			var cs := SphereMesh.new()
			cs.radius = 2.6 * sc
			cs.height = 4.4 * sc
			cr.mesh = cs
			cr.material_override = foliage_mat
			cr.position = Vector3(pos.x, pos.y + 5.2 * sc, pos.z)
			root.add_child(cr)

static func _too_close_to_track(spline: RefCounted, p: Vector3, clearance: float) -> bool:
	var c_sq: float = clearance * clearance
	var pts: PackedVector3Array = spline.points
	var step: int = maxi(1, pts.size() / 64)
	for i in range(0, pts.size(), step):
		var dx: float = pts[i].x - p.x
		var dz: float = pts[i].z - p.z
		if dx * dx + dz * dz < c_sq:
			return true
	return false

static func _create_ribbon(parent: Node3D, spline: RefCounted, lat_a: float, lat_b: float, y_off: float, step_m: float, mat: Material) -> void:
	var total_len: float = float(spline.total_length)
	var segs: int = maxi(48, int(round(total_len / step_m)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(segs):
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		var s0: float = t0 * total_len
		var s1: float = t1 * total_len

		var a0: Vector3 = spline.pos_at(s0, lat_a, y_off)
		var b0: Vector3 = spline.pos_at(s0, lat_b, y_off)
		var a1: Vector3 = spline.pos_at(s1, lat_a, y_off)
		var b1: Vector3 = spline.pos_at(s1, lat_b, y_off)
		var u0: Vector3 = spline.up_at(s0)
		var u1: Vector3 = spline.up_at(s1)

		# Godot clockwise winding when viewed from +UP
		st.set_normal(u0); st.set_uv(Vector2(0.0, t0)); st.add_vertex(a0)
		st.set_normal(u1); st.set_uv(Vector2(0.0, t1)); st.add_vertex(a1)
		st.set_normal(u0); st.set_uv(Vector2(1.0, t0)); st.add_vertex(b0)

		st.set_normal(u0); st.set_uv(Vector2(1.0, t0)); st.add_vertex(b0)
		st.set_normal(u1); st.set_uv(Vector2(0.0, t1)); st.add_vertex(a1)
		st.set_normal(u1); st.set_uv(Vector2(1.0, t1)); st.add_vertex(b1)

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

static func _create_kerb_ribbon(parent: Node3D, spline: RefCounted, lat_a: float, lat_b: float, y_off: float) -> void:
	var total_len: float = float(spline.total_length)
	var segs: int = maxi(96, int(round(total_len / 2.2)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.52

	for i in range(segs):
		var col: Color = Color(0.88, 0.14, 0.14) if (i % 2 == 0) else Color(0.94, 0.94, 0.96)
		var s0: float = (float(i) / float(segs)) * total_len
		var s1: float = (float(i + 1) / float(segs)) * total_len
		var a0: Vector3 = spline.pos_at(s0, lat_a, y_off)
		var b0: Vector3 = spline.pos_at(s0, lat_b, y_off)
		var a1: Vector3 = spline.pos_at(s1, lat_a, y_off)
		var b1: Vector3 = spline.pos_at(s1, lat_b, y_off)
		var u0: Vector3 = spline.up_at(s0)
		var u1: Vector3 = spline.up_at(s1)

		st.set_color(col); st.set_normal(u0); st.add_vertex(a0)
		st.set_color(col); st.set_normal(u1); st.add_vertex(a1)
		st.set_color(col); st.set_normal(u0); st.add_vertex(b0)

		st.set_color(col); st.set_normal(u0); st.add_vertex(b0)
		st.set_color(col); st.set_normal(u1); st.add_vertex(a1)
		st.set_color(col); st.set_normal(u1); st.add_vertex(b1)

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

static func _create_wall(parent: Node3D, spline: RefCounted, lat: float, height: float, base_y: float, mat: Material, face_inward_left: bool) -> void:
	var total_len: float = float(spline.total_length)
	var segs: int = maxi(48, int(round(total_len / 4.5)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(segs):
		var s0: float = (float(i) / float(segs)) * total_len
		var s1: float = (float(i + 1) / float(segs)) * total_len
		var bot0: Vector3 = spline.pos_at(s0, lat, base_y)
		var top0: Vector3 = spline.pos_at(s0, lat, base_y + height)
		var bot1: Vector3 = spline.pos_at(s1, lat, base_y)
		var top1: Vector3 = spline.pos_at(s1, lat, base_y + height)

		if face_inward_left:
			st.add_vertex(bot0); st.add_vertex(top0); st.add_vertex(bot1)
			st.add_vertex(top0); st.add_vertex(top1); st.add_vertex(bot1)
		else:
			st.add_vertex(bot0); st.add_vertex(bot1); st.add_vertex(top0)
			st.add_vertex(top0); st.add_vertex(bot1); st.add_vertex(top1)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)

static func _place_flat_box(parent: Node3D, spline: RefCounted, s: float, lat: float, w: float, l: float, y_off: float, mat: Material) -> void:
	_place_oriented_box(parent, spline, s, lat, y_off, Vector3(w, 0.03, l), mat)

static func _place_oriented_box(parent: Node3D, spline: RefCounted, s: float, lat: float, y_off: float, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	var pos: Vector3 = spline.pos_at(s, lat, y_off)
	var fwd: Vector3 = spline.forward_at(s)
	var up: Vector3 = spline.up_at(s)
	var right: Vector3 = spline.right_at(s)
	mi.transform = Transform3D(Basis(right, up, -fwd), pos)
	parent.add_child(mi)
