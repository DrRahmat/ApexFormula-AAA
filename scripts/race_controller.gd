extends Node3D

const GameData = preload("res://scripts/game_data.gd")
const TrackSplineScript = preload("res://scripts/track_spline.gd")
const CarBuilder = preload("res://scripts/car_builder.gd")
const TrackBuilder = preload("res://scripts/track_builder.gd")
const SaveStoreScript = preload("res://scripts/save_store.gd")
const AudioSynthScript = preload("res://scripts/audio_synth.gd")

var save: RefCounted
var audio: Node
var spline: RefCounted
var circuits: Array = []
var liveries: Array = []

var phase: int = GameData.RacePhase.MENU
var mode: int = GameData.RaceMode.GRAND_PRIX
var circuit_idx: int = 0
var difficulty: int = 1
var rain: bool = false
var cam_mode: int = GameData.CameraView.TCAM
var paused: bool = false
var photo_mode: bool = false
var replay_slowmo: bool = false

var circuit_data: Dictionary = {}
var track_bundle: Dictionary = {}
var cars_root: Node3D
var turntable_node: MeshInstance3D
var main_cam: Camera3D
var spark_fx: CPUParticles3D
var spray_fx: CPUParticles3D
var rain_fx: CPUParticles3D

var racers: Array = []
var player: Dictionary = {}
var ghost_vis: Dictionary = {}
var ghost_record: PackedVector2Array = PackedVector2Array()
var ghost_play: PackedVector2Array = PackedVector2Array()
var ghost_sample_t: float = 0.0

var replay_buf: Array = []
var replay_sample_t: float = 0.0
var replay_play_t: float = 0.0

# Live telemetry
var race_time: float = 0.0
var lap_start_t: float = 0.0
var countdown_t: float = 4.6
var lights_on: int = 0
var last_lights: int = 0
var total_laps: int = 3
var start_position: int = 12
var best_lap_race: float = 0.0
var last_lap_time: float = 0.0
var ghost_delta: float = 0.0
var survival_clock: float = 14.0
var pit_timer: float = 0.0
var can_pit_now: bool = false
var request_pit: bool = false
var in_drs_zone: bool = false
var drafting: bool = false
var draft_strength: float = 0.0
var ers_active: bool = false
var brake_hint: bool = false
var gap_ahead: float = 9.9
var combo: int = 0
var combo_t: float = 0.0
var score: int = 0
var popup_text: String = ""
var popup_t: float = 0.0

# Launch mini-game
var gas_held_prestart: bool = false
var reaction_recorded: bool = false
var launch_bonus_t: float = 0.0
var launch_bog_t: float = 0.0
var last_gear: int = 1

# Results
var result_headline: String = ""
var result_detail: String = ""
var coins_earned: int = 0
var xp_earned: int = 0
var leveled_up: bool = false
var unlock_feed: Array = []

# Touch & Showroom state
var touch_steer: float = 0.0
var touch_gas: bool = false
var touch_brake: bool = false
var touch_ers: bool = false
var preview_livery: int = 0
var orbit_yaw: float = 28.0
var orbit_pitch: float = 14.0

var cam_pos_smooth: Vector3 = Vector3.ZERO
var cam_look_smooth: Vector3 = Vector3.ZERO
var cam_init: bool = false
var shake_amt: float = 0.0

func _ready() -> void:
	circuits = GameData.get_circuits()
	liveries = GameData.get_liveries()

	save = SaveStoreScript.new()
	save.load_save()
	preview_livery = save.selected_livery

	audio = AudioSynthScript.new()
	add_child(audio)
	audio.set_sound_enabled(save.sound_on)

	main_cam = Camera3D.new()
	main_cam.fov = 62.0
	main_cam.near = 0.15
	main_cam.far = 950.0
	main_cam.current = true
	add_child(main_cam)

	_setup_particles()
	apply_quality(save.quality)
	load_circuit(0, false)
	build_showroom_preview()

	var bonus: int = save.claim_login_bonus()
	if bonus > 0:
		show_popup("DAILY LOGIN BONUS +%d CR!" % bonus, 2.4)

func apply_quality(tier: int) -> void:
	save.quality = tier
	var vp: Viewport = get_viewport()
	match tier:
		GameData.QualityTier.LOW:
			vp.scaling_3d_scale = 0.72
			vp.msaa_3d = Viewport.MSAA_DISABLED
			Engine.max_fps = 30
		GameData.QualityTier.MEDIUM:
			vp.scaling_3d_scale = 0.86
			vp.msaa_3d = Viewport.MSAA_2X
			Engine.max_fps = 60
		GameData.QualityTier.HIGH:
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_4X
			Engine.max_fps = 60
		_:
			vp.scaling_3d_scale = 1.05
			vp.msaa_3d = Viewport.MSAA_4X
			Engine.max_fps = 90

func load_circuit(idx: int, is_rain: bool) -> void:
	circuit_idx = clampi(idx, 0, circuits.size() - 1)
	rain = is_rain
	circuit_data = circuits[circuit_idx]
	spline = TrackSplineScript.new()
	spline.setup(circuit_data, 28)

	if track_bundle.has("root") and is_instance_valid(track_bundle["root"]):
		(track_bundle["root"] as Node).queue_free()

	track_bundle = TrackBuilder.build_circuit(circuit_data, spline, rain)
	add_child(track_bundle["root"])
	rain_fx.emitting = rain

func set_preview(c_idx: int, is_rain: bool, liv_idx: int) -> void:
	preview_livery = clampi(liv_idx, 0, liveries.size() - 1)
	if c_idx != circuit_idx or is_rain != rain:
		load_circuit(c_idx, is_rain)
	if phase == GameData.RacePhase.MENU:
		build_showroom_preview()

func _clear_cars() -> void:
	if is_instance_valid(cars_root):
		cars_root.queue_free()
	cars_root = Node3D.new()
	cars_root.name = "CarsRoot"
	add_child(cars_root)
	racers.clear()
	player = {}
	ghost_vis = {}

func build_showroom_preview() -> void:
	_clear_cars()
	if not is_instance_valid(turntable_node):
		turntable_node = MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 3.6
		cyl.bottom_radius = 3.8
		cyl.height = 0.14
		cyl.radial_segments = 36
		turntable_node.mesh = cyl
		var tm := StandardMaterial3D.new()
		tm.albedo_color = Color(0.12, 0.14, 0.18)
		tm.metallic = 0.72
		tm.roughness = 0.12
		turntable_node.material_override = tm
		add_child(turntable_node)

	var st_pos: Vector3 = spline.pos_at(6.0, 0.0, 0.06)
	var fwd: Vector3 = spline.forward_at(6.0)
	var up: Vector3 = spline.up_at(6.0)
	var right: Vector3 = spline.right_at(6.0)
	var xform := Transform3D(Basis(right, up, -fwd), st_pos)

	turntable_node.visible = true
	turntable_node.global_transform = xform

	var vis: Dictionary = CarBuilder.create_car(preview_livery, save.selected_compound, false)
	var car_node: Node3D = vis["root"]
	cars_root.add_child(car_node)
	car_node.global_transform = Transform3D(xform.basis, st_pos + Vector3(0, 0.08, 0))

	player = {
		"name": "YOU", "code": liveries[preview_livery]["code"], "vis": vis, "node": car_node,
		"is_player": true, "s": 6.0, "lat": 0.0, "lat_vel": 0.0, "speed": 0.0, "lap": 1, "pos": 1,
		"compound": save.selected_compound, "tyre": 1.0, "damage": 0.0, "ers": 1.0,
		"drs": false, "elim": false, "fin": false, "fin_t": 0.0, "steer_vis": 0.0, "braking": false,
		"slip": 0.0, "kerb": false, "contact_cd": 0.0, "miss_cd": 0.0, "yaw": 0.0, "roll": 0.0, "pitch": 0.0
	}
	racers.append(player)
	cam_init = false

func start_race(m: int, c_idx: int, diff: int, is_rain: bool, comp: int) -> void:
	paused = false
	photo_mode = false
	replay_slowmo = false
	Engine.time_scale = 1.0
	mode = m
	difficulty = diff

	if mode == GameData.RaceMode.DAILY:
		var drng := RandomNumberGenerator.new()
		drng.seed = save.today_key()
		c_idx = drng.randi_range(0, circuits.size() - 1)
		is_rain = drng.randf() < 0.35
		difficulty = 1

	if c_idx != circuit_idx or is_rain != rain:
		load_circuit(c_idx, is_rain)

	if is_instance_valid(turntable_node):
		turntable_node.visible = false

	_clear_cars()
	save.selected_compound = comp
	if save.is_livery_unlocked(preview_livery):
		save.selected_livery = preview_livery
	save.save_now()

	match mode:
		GameData.RaceMode.GRAND_PRIX: total_laps = 3
		GameData.RaceMode.SURVIVAL: total_laps = 5
		GameData.RaceMode.TIME_TRIAL: total_laps = 3
		_: total_laps = 2

	var grid_count: int = 1 if mode == GameData.RaceMode.TIME_TRIAL else 12
	start_position = grid_count
	var base_skill: float = [0.85, 0.94, 1.01, 1.08][clampi(difficulty, 0, 3)]

	for i in range(grid_count):
		var is_p: bool = (i == grid_count - 1)
		var l_idx: int = save.selected_livery if is_p else (i % liveries.size())
		if not is_p and l_idx == save.selected_livery:
			l_idx = (l_idx + 1) % liveries.size()
		var c_use: int = comp if is_p else (GameData.TyreCompound.WET if rain else (i % 3))

		var vis: Dictionary = CarBuilder.create_car(l_idx, c_use, false)
		var node: Node3D = vis["root"]
		cars_root.add_child(node)

		var gs: float = -8.0 - float(i) * 6.8
		var glat: float = -2.8 if (i % 2 == 0) else 2.8
		var drv: Dictionary = GameData.RIVAL_DRIVERS[i % GameData.RIVAL_DRIVERS.size()]
		var r: Dictionary = {
			"name": "YOU" if is_p else String(drv["name"]),
			"code": String(liveries[l_idx]["code"]) if is_p else String(drv["code"]),
			"livery": l_idx, "vis": vis, "node": node, "is_player": is_p,
			"s": gs, "lat": glat, "lat_vel": 0.0, "speed": 0.0, "lap": 1, "pos": i + 1,
			"skill": base_skill + (float(grid_count - 1 - i) / float(maxi(1, grid_count))) * 0.08 + randf_range(-0.02, 0.02),
			"compound": c_use, "tyre": 1.0, "damage": 0.0, "ers": 1.0,
			"drs": false, "elim": false, "fin": false, "fin_t": 0.0,
			"steer_vis": 0.0, "braking": false, "slip": 0.0, "kerb": false,
			"contact_cd": 0.0, "miss_cd": 0.0, "yaw": 0.0, "roll": 0.0, "pitch": 0.0
		}
		_place_racer_immediate(r)
		racers.append(r)
		if is_p:
			player = r

	ghost_record.clear()
	ghost_play = save.load_ghost(circuit_idx) if mode == GameData.RaceMode.TIME_TRIAL else PackedVector2Array()
	if ghost_play.size() > 5:
		ghost_vis = CarBuilder.create_car(save.selected_livery, GameData.TyreCompound.SOFT, true)
		cars_root.add_child(ghost_vis["root"])

	race_time = 0.0
	lap_start_t = 0.0
	best_lap_race = 0.0
	last_lap_time = 0.0
	ghost_delta = 0.0
	survival_clock = 14.0
	pit_timer = 0.0
	can_pit_now = false
	request_pit = false
	combo = 0
	combo_t = 0.0
	score = 0
	countdown_t = 4.6
	lights_on = 0
	last_lights = 0
	last_gear = 1
	gas_held_prestart = false
	reaction_recorded = false
	launch_bonus_t = 0.0
	launch_bog_t = 0.0
	replay_buf.clear()
	unlock_feed.clear()
	TrackBuilder.set_gantry_lights(track_bundle["gantry_pods"], 0)
	phase = GameData.RacePhase.COUNTDOWN
	cam_init = false
	show_popup("%s  •  LIGHTS READY" % String(circuit_data["name"]).to_upper(), 1.8)

func back_to_menu() -> void:
	paused = false
	photo_mode = false
	replay_slowmo = false
	Engine.time_scale = 1.0
	phase = GameData.RacePhase.MENU
	if track_bundle.has("gantry_pods"):
		TrackBuilder.set_gantry_lights(track_bundle["gantry_pods"], 0)
	build_showroom_preview()

func set_paused(p: bool) -> void:
	if phase != GameData.RacePhase.RACING and phase != GameData.RacePhase.COUNTDOWN and phase != GameData.RacePhase.PIT_STOP:
		return
	paused = p
	Engine.time_scale = 0.0 if p else 1.0

func cycle_camera() -> void:
	cam_mode = (cam_mode + 1) % 4
	cam_init = false
	var names: Array = ["T-CAM", "CHASE", "COCKPIT", "HELI TV"]
	show_popup("CAM: %s" % names[cam_mode], 1.1)
	audio.play_click()

func start_replay() -> void:
	if replay_buf.size() < 15:
		show_popup("REPLAY NOT READY YET", 1.2)
		return
	phase = GameData.RacePhase.REPLAY
	replay_play_t = float(replay_buf[0]["t"])
	replay_slowmo = false
	cam_init = false

func show_popup(msg: String, dur: float = 1.6) -> void:
	popup_text = msg
	popup_t = dur

func get_speed_kmh() -> float:
	return float(player.get("speed", 0.0)) * 3.6

func get_gear() -> int:
	var kmh: float = get_speed_kmh()
	if kmh < 78.0: return 1
	if kmh < 122.0: return 2
	if kmh < 164.0: return 3
	if kmh < 204.0: return 4
	if kmh < 242.0: return 5
	if kmh < 278.0: return 6
	if kmh < 312.0: return 7
	return 8

func get_rpm01() -> float:
	var g: int = get_gear()
	var mins: Array = [0.0, 0.0, 72.0, 115.0, 155.0, 194.0, 232.0, 268.0, 302.0]
	var maxs: Array = [80.0, 82.0, 126.0, 168.0, 208.0, 246.0, 282.0, 316.0, 372.0]
	return clampf(inverse_lerp(mins[g], maxs[g], get_speed_kmh()), 0.0, 1.0)

func _physics_process(dt: float) -> void:
	if paused or photo_mode:
		return
	if phase == GameData.RacePhase.RACING or phase == GameData.RacePhase.PIT_STOP:
		_step_simulation(dt)

func _process(dt: float) -> void:
	if photo_mode:
		orbit_yaw += dt * 22.0
		_update_orbit_cam(6.4)
		return
	if paused:
		return

	if popup_t > 0.0:
		popup_t = maxf(0.0, popup_t - dt)
	if combo_t > 0.0:
		combo_t -= dt
		if combo_t <= 0.0:
			combo = 0

	match phase:
		GameData.RacePhase.MENU:
			orbit_yaw += dt * 14.0
			if player.has("vis"):
				CarBuilder.update_car_visual(player["vis"], 4.0, sin(Time.get_ticks_msec() * 0.001) * 0.25,
					false, sin(Time.get_ticks_msec() * 0.0014) > 0.35, false, rain, 0.0, dt)
			_update_orbit_cam(6.1)
			audio.update_telemetry(0.12, 0.0, 0.0, false, false, false, dt)

		GameData.RacePhase.COUNTDOWN:
			_update_countdown(dt)

		GameData.RacePhase.RACING, GameData.RacePhase.PIT_STOP:
			_update_racing_frame(dt)

		GameData.RacePhase.FINISHED:
			_update_finished(dt)

		GameData.RacePhase.REPLAY:
			_update_replay(dt)

	if rain:
		rain_fx.global_position = main_cam.global_position + (-main_cam.global_transform.basis.z) * 12.0 + Vector3(0, 10, 0)

func _update_countdown(dt: float) -> void:
	countdown_t -= dt
	var gas: bool = _read_gas()
	var lit: int = clampi(int(floor((4.6 - countdown_t) / 0.78)), 0, 5) if countdown_t > 0.55 else 5
	if lit > last_lights:
		last_lights = lit
		lights_on = lit
		TrackBuilder.set_gantry_lights(track_bundle["gantry_pods"], lit)
		audio.play_beep(false)
		save.pulse_haptic(22)

	if gas and countdown_t > 0.22 and lit >= 4:
		gas_held_prestart = true

	var idle_rpm: float = lerpf(0.62, 0.92, absf(sin(Time.get_ticks_msec() * 0.005))) if gas else 0.22
	audio.update_telemetry(idle_rpm, 0.0, 0.0, false, false, false, dt)
	_update_race_camera(dt, true)

	if countdown_t <= 0.0:
		lights_on = -1
		TrackBuilder.set_gantry_lights(track_bundle["gantry_pods"], -1)
		audio.play_beep(true)
		save.pulse_haptic(55)
		if gas_held_prestart and not save.auto_accel:
			launch_bog_t = 0.85
			show_popup("JUMP START! WHEELSPIN!", 1.5)
		else:
			show_popup("GO! GO! GO!", 1.0)
		phase = GameData.RacePhase.RACING
		lap_start_t = 0.0

func _update_racing_frame(dt: float) -> void:
	race_time += dt

	if not reaction_recorded and race_time < 0.85 and launch_bog_t <= 0.0 and _read_gas():
		reaction_recorded = true
		var ms: float = race_time * 1000.0
		if ms <= 210.0:
			launch_bonus_t = 1.6
			score += 250
			show_popup("PERFECT LAUNCH (%dms)!" % int(ms), 1.4)
		elif ms <= 380.0:
			launch_bonus_t = 0.9
			score += 120
			show_popup("GREAT LAUNCH (%dms)" % int(ms), 1.2)

	for r in racers:
		if bool(r["elim"]) and not bool(r["is_player"]):
			continue
		_place_racer_smooth(r, dt)
		CarBuilder.update_car_visual(r["vis"], float(r["speed"]), float(r["steer_vis"]), bool(r["braking"]),
			bool(r["drs"]), bool(r["is_player"]) and ers_active, rain, float(r["damage"]), dt)

	_update_ghost(dt)

	replay_sample_t += dt
	if replay_sample_t >= 0.05:
		replay_sample_t = 0.0
		replay_buf.append({
			"t": race_time, "s": float(player["s"]), "lat": float(player["lat"]),
			"spd": float(player["speed"]), "st": float(player["steer_vis"]), "drs": bool(player["drs"])
		})
		if replay_buf.size() > 240:
			replay_buf.pop_front()

	var g: int = get_gear()
	if g > last_gear:
		audio.on_upshift()
		save.pulse_haptic(12)
	elif g < last_gear and float(player["speed"]) > 25.0:
		audio.on_downshift()
	last_gear = g

	var spd01: float = clampf(float(player["speed"]) / 98.0, 0.0, 1.0)
	audio.update_telemetry(get_rpm01(), spd01, float(player["slip"]), phase == GameData.RacePhase.RACING, ers_active, bool(player["kerb"]), dt)
	_emit_car_fx()
	_update_race_camera(dt, false)

	if (mode == GameData.RaceMode.SPRINT or mode == GameData.RaceMode.DAILY) and race_time >= 60.0:
		_finish_race("TIME UP!")
	elif mode == GameData.RaceMode.SURVIVAL:
		survival_clock -= dt
		if survival_clock <= 0.0:
			survival_clock = 11.0
			_eliminate_last()

func _step_simulation(dt: float) -> void:
	if launch_bonus_t > 0.0: launch_bonus_t -= dt
	if launch_bog_t > 0.0: launch_bog_t -= dt

	if phase == GameData.RacePhase.PIT_STOP:
		pit_timer -= dt
		player["speed"] = move_toward(float(player["speed"]), 0.0, 38.0 * dt)
		if pit_timer <= 0.0:
			player["tyre"] = 1.0
			player["damage"] = 0.0
			player["ers"] = maxf(float(player["ers"]), 0.55)
			phase = GameData.RacePhase.RACING
			show_popup("BOX COMPLETE! FRESH TYRES & WING REPAIRED", 1.8)
			audio.play_beep(true)
			save.pulse_haptic(40)
	else:
		_step_player(dt)

	for r in racers:
		if not bool(r["is_player"]) and not bool(r["elim"]):
			_step_ai(r, dt)

	_resolve_contacts()
	_update_positions()

func _step_player(dt: float) -> void:
	var steer: float = _read_steer()
	var gas: bool = _read_gas()
	var brake: bool = _read_brake()
	var ers_want: bool = _read_ers()

	player["steer_vis"] = lerpf(float(player["steer_vis"]), steer, 14.0 * dt)
	player["braking"] = brake

	var p_s: float = float(player["s"])
	var p_lat: float = float(player["lat"])
	var p_spd: float = float(player["speed"])
	var s_wrap: float = spline.wrap_dist(p_s)
	var norm_s: float = s_wrap / float(spline.total_length)
	in_drs_zone = _check_drs(norm_s)

	var pit_approach: bool = mode == GameData.RaceMode.GRAND_PRIX and int(player["lap"]) < total_laps \
		and s_wrap > (float(spline.total_length) - 85.0) and (float(player["tyre"]) < 0.72 or float(player["damage"]) > 0.25)
	can_pit_now = pit_approach
	if pit_approach and (request_pit or p_lat > float(spline.half_width) - 2.3):
		request_pit = false
		phase = GameData.RacePhase.PIT_STOP
		pit_timer = 2.2
		player["lat"] = float(spline.half_width) - 1.2
		show_popup("PIT STOP — CHANGING TYRES (2.2s)", 2.2)
		audio.play_click()
		return
	request_pit = false

	# Slipstream tow
	drafting = false
	draft_strength = 0.0
	for other in racers:
		if bool(other["is_player"]) or bool(other["elim"]):
			continue
		var ds: float = float(other["s"]) - p_s
		if ds > 4.5 and ds < 34.0 and absf(float(other["lat"]) - p_lat) < 2.2 and p_spd > 32.0:
			drafting = true
			draft_strength = maxf(draft_strength, 1.0 - (ds - 4.5) / 30.0)

	var drs_on: bool = in_drs_zone and gas and not brake and p_spd > 42.0 \
		and (mode == GameData.RaceMode.TIME_TRIAL or gap_ahead < 1.35 or int(player["pos"]) > 1)
	player["drs"] = drs_on

	ers_active = ers_want and gas and not brake and float(player["ers"]) > 0.04
	if ers_active:
		player["ers"] = maxf(0.0, float(player["ers"]) - 0.26 * dt)
	elif brake and p_spd > 18.0:
		player["ers"] = minf(1.0, float(player["ers"]) + 0.22 * dt)
	else:
		player["ers"] = minf(1.0, float(player["ers"]) + 0.025 * dt)

	var grip: float = GameData.tyre_grip(int(player["compound"]), rain) \
		* lerpf(0.72, 1.0, float(player["tyre"])) \
		* (1.0 - float(player["damage"]) * 0.24) \
		* (0.74 if absf(p_lat) > float(spline.half_width) else 1.0) \
		* (0.88 if rain else 1.0)

	player["kerb"] = absf(p_lat) > (float(spline.half_width) - 0.8) and absf(p_lat) < (float(spline.half_width) + 1.2)

	var ahead_info: Vector2 = spline.min_speed_limit_ahead(p_s, 110.0, grip)
	brake_hint = (p_spd > ahead_info.x + 10.0) and ahead_info.y < 90.0

	var max_spd: float = 93.5 * (1.0 - float(player["damage"]) * 0.10)
	if drs_on: max_spd += 7.2
	if ers_active: max_spd += 6.0
	if drafting: max_spd += draft_strength * 5.2
	if rain: max_spd *= 0.94
	if absf(p_lat) > float(spline.half_width) + 0.8: max_spd *= 0.72

	var accel: float = 0.0
	if gas:
		var thrust: float = lerpf(26.5, 5.2, clampf(p_spd / max_spd, 0.0, 1.0))
		if launch_bonus_t > 0.0: thrust *= 1.32
		if launch_bog_t > 0.0: thrust *= 0.45
		if ers_active: thrust *= 1.35
		if drs_on: thrust *= 1.14
		accel += thrust * clampf(grip, 0.65, 1.15)
	else:
		accel -= (4.5 + p_spd * 0.085)

	if brake:
		accel -= (36.0 + p_spd * 0.28) * clampf(grip, 0.6, 1.15)

	var corner_lim: float = spline.speed_limit_at(p_s, grip)
	var over: float = maxf(0.0, p_spd - corner_lim)
	var slip01: float = clampf((over / 22.0) + absf(steer) * (p_spd / 95.0) * 0.35, 0.0, 1.0)
	player["slip"] = slip01
	if over > 0.0:
		accel -= over * 0.62

	p_spd = clampf(p_spd + accel * dt, 0.0, max_spd + 4.0)
	player["speed"] = p_spd

	var curv: float = spline.signed_curvature_at(p_s)
	var centrif: float = -curv * p_spd * p_spd * (0.28 / maxf(0.65, grip))
	var st_force: float = steer * lerpf(9.5, 22.5, clampf(p_spd / 55.0, 0.0, 1.0)) * grip
	var l_vel: float = lerpf(float(player["lat_vel"]), st_force + centrif, 9.5 * dt)
	p_lat += l_vel * dt

	var wall_lim: float = float(spline.half_width) + 3.2
	if absf(p_lat) > wall_lim:
		var imp: float = absf(l_vel)
		p_lat = signf(p_lat) * wall_lim
		l_vel *= -0.35
		player["speed"] = p_spd * 0.84
		if imp > 4.5 and float(player["contact_cd"]) <= 0.0:
			player["contact_cd"] = 0.7
			player["damage"] = clampf(float(player["damage"]) + clampf(imp * 0.018, 0.05, 0.22), 0.0, 1.0)
			shake_amt = maxf(shake_amt, 0.65)
			audio.play_crash()
			save.pulse_haptic(60)
			show_popup("BARRIER IMPACT! WING DAMAGE", 1.3)

	player["lat"] = p_lat
	player["lat_vel"] = l_vel
	if float(player["contact_cd"]) > 0.0: player["contact_cd"] = float(player["contact_cd"]) - dt
	if float(player["miss_cd"]) > 0.0: player["miss_cd"] = float(player["miss_cd"]) - dt

	var wear: float = (0.0028 + slip01 * 0.0085) * GameData.tyre_wear_rate(int(player["compound"]))
	player["tyre"] = clampf(float(player["tyre"]) - wear * dt, 0.0, 1.0)

	var prev_s: float = p_s
	p_s += float(player["speed"]) * dt
	player["s"] = p_s

	if int(floor(p_s / float(spline.total_length))) > int(floor(prev_s / float(spline.total_length))) and p_s > 20.0:
		_on_player_lap()

	if mode == GameData.RaceMode.TIME_TRIAL:
		ghost_sample_t += dt
		if ghost_sample_t >= 0.1:
			ghost_sample_t = 0.0
			ghost_record.append(Vector2(spline.wrap_dist(p_s), p_lat))

func _step_ai(r: Dictionary, dt: float) -> void:
	if float(r["contact_cd"]) > 0.0:
		r["contact_cd"] = float(r["contact_cd"]) - dt
	var skill: float = float(r["skill"])
	var r_s: float = float(r["s"])
	var r_lat: float = float(r["lat"])
	var r_spd: float = float(r["speed"])

	var grip: float = GameData.tyre_grip(int(r["compound"]), rain) * (0.89 if rain else 1.0)
	var lim: float = spline.min_speed_limit_ahead(r_s, 95.0, grip * skill).x
	var ideal_spd: float = minf(92.0 * skill, lim * (0.94 + skill * 0.08))

	if mode != GameData.RaceMode.TIME_TRIAL:
		var gap: float = r_s - float(player["s"])
		if gap > 95.0: ideal_spd *= 0.94
		elif gap < -95.0: ideal_spd *= 1.05

	var norm_s: float = spline.wrap_dist(r_s) / float(spline.total_length)
	var drs_on: bool = _check_drs(norm_s) and r_spd > 52.0
	r["drs"] = drs_on
	if drs_on: ideal_spd += 5.5

	if r_spd < ideal_spd:
		r["speed"] = move_toward(r_spd, ideal_spd, 22.0 * skill * dt)
		r["braking"] = false
	else:
		r["speed"] = move_toward(r_spd, ideal_spd, 34.0 * dt)
		r["braking"] = (r_spd - ideal_spd) > 6.0

	var hw_lim: float = float(spline.half_width) - 1.5
	var want_lat: float = clampf(spline.ideal_lateral_at(r_s) + sin(r_s * 0.008 + float(int(r["livery"])) * 1.7) * 1.4, -hw_lim, hw_lim)

	for other in racers:
		if other == r or bool(other["elim"]):
			continue
		var ds: float = float(other["s"]) - r_s
		if ds > 2.0 and ds < 22.0 and absf(float(other["lat"]) - r_lat) < 2.6:
			var o_lat: float = float(other["lat"])
			want_lat = clampf(o_lat - 3.6 if o_lat > 0.0 else o_lat + 3.6, -hw_lim, hw_lim)
			break

	var lv: float = lerpf(float(r["lat_vel"]), clampf((want_lat - r_lat) * 2.8, -9.0, 9.0), 6.0 * dt)
	r["lat_vel"] = lv
	r["lat"] = r_lat + lv * dt
	r["steer_vis"] = clampf(lv / 10.0, -1.0, 1.0)

	var prev_s: float = r_s
	r_s += float(r["speed"]) * dt
	r["s"] = r_s
	if int(floor(r_s / float(spline.total_length))) > int(floor(prev_s / float(spline.total_length))) and r_s > 20.0:
		r["lap"] = int(r["lap"]) + 1
		if not bool(r["fin"]) and int(r["lap"]) > total_laps and mode == GameData.RaceMode.GRAND_PRIX:
			r["fin"] = true
			r["fin_t"] = race_time

func _resolve_contacts() -> void:
	var n: int = racers.size()
	for i in range(n):
		var a: Dictionary = racers[i]
		if bool(a["elim"]): continue
		for j in range(i + 1, n):
			var b: Dictionary = racers[j]
			if bool(b["elim"]): continue
			var ds: float = float(b["s"]) - float(a["s"])
			var dlat: float = float(b["lat"]) - float(a["lat"])

			if (bool(a["is_player"]) or bool(b["is_player"])) and absf(ds) < 6.0 and absf(dlat) >= 2.1 and absf(dlat) < 3.8:
				if float(player["speed"]) > 45.0 and float(player["miss_cd"]) <= 0.0:
					player["miss_cd"] = 1.6
					combo = mini(combo + 1, 20)
					combo_t = 4.5
					var pts: int = 150 * combo
					score += pts
					save.best_combo = maxi(save.best_combo, combo)
					audio.play_whoosh()
					show_popup("NEAR MISS x%d! +%d" % [combo, pts], 1.1)

			if absf(ds) < 4.7 and absf(dlat) < 2.05:
				var psign: float = 1.0 if dlat >= 0.0 else -1.0
				var ov: float = (2.05 - absf(dlat)) * 0.52
				a["lat"] = float(a["lat"]) - psign * ov
				b["lat"] = float(b["lat"]) + psign * ov
				if (bool(a["is_player"]) or bool(b["is_player"])) and float(player["contact_cd"]) <= 0.0:
					player["contact_cd"] = 0.75
					player["speed"] = float(player["speed"]) * 0.90
					player["damage"] = clampf(float(player["damage"]) + 0.09, 0.0, 1.0)
					shake_amt = maxf(shake_amt, 0.55)
					combo = 0
					audio.play_crash()
					save.pulse_haptic(50)
					show_popup("CONTACT! WING DAMAGE", 1.2)

func _update_positions() -> void:
	var sorted: Array = racers.duplicate()
	sorted.sort_custom(func(x, y) -> bool:
		if bool(x["elim"]) != bool(y["elim"]): return not bool(x["elim"])
		if bool(x["fin"]) and bool(y["fin"]): return float(x["fin_t"]) < float(y["fin_t"])
		if bool(x["fin"]) != bool(y["fin"]): return bool(x["fin"])
		return float(x["s"]) > float(y["s"])
	)
	for i in range(sorted.size()):
		sorted[i]["pos"] = i + 1

	var p_pos: int = int(player["pos"])
	if p_pos > 1:
		var ahead: Dictionary = sorted[p_pos - 2]
		gap_ahead = maxf(0.0, float(ahead["s"]) - float(player["s"])) / maxf(20.0, float(player["speed"]))
	else:
		gap_ahead = 9.9

func _on_player_lap() -> void:
	var lt: float = race_time - lap_start_t
	lap_start_t = race_time
	last_lap_time = lt
	player["lap"] = int(player["lap"]) + 1

	if lt > 8.0:
		if best_lap_race <= 0.0 or lt < best_lap_race:
			best_lap_race = lt
		if save.record_best_lap(circuit_idx, lt):
			if mode == GameData.RaceMode.TIME_TRIAL and ghost_record.size() > 10:
				save.save_ghost(circuit_idx, ghost_record)
			show_popup("NEW CIRCUIT RECORD! %s" % GameData.format_time(lt), 2.2)
			audio.play_cheer()
		elif int(player["lap"]) == total_laps:
			show_popup("FINAL LAP — PUSH NOW!", 1.8)
		else:
			show_popup("LAP %d: %s" % [int(player["lap"]) - 1, GameData.format_time(lt)], 1.6)

	if mode == GameData.RaceMode.TIME_TRIAL:
		ghost_record.clear()

	if int(player["lap"]) > total_laps:
		player["fin"] = true
		player["fin_t"] = race_time
		_finish_race("")

func _eliminate_last() -> void:
	var worst: Dictionary = {}
	var worst_p: int = -1
	for r in racers:
		if not bool(r["elim"]) and int(r["pos"]) > worst_p:
			worst_p = int(r["pos"])
			worst = r
	if worst.is_empty(): return
	worst["elim"] = true
	if bool(worst["is_player"]):
		_finish_race("ELIMINATED!")
		return
	(worst["node"] as Node3D).visible = false
	show_popup("%s ELIMINATED!" % String(worst["name"]), 1.5)
	var alive: int = 0
	for r in racers:
		if not bool(r["elim"]): alive += 1
	if alive <= 1:
		_finish_race("LAST RACER STANDING!")

func _finish_race(forced: String) -> void:
	if phase == GameData.RacePhase.FINISHED:
		return
	phase = GameData.RacePhase.FINISHED
	var pos: int = int(player["pos"])
	save.races += 1
	if pos == 1: save.wins += 1
	if pos <= 3: save.podiums += 1
	if mode == GameData.RaceMode.GRAND_PRIX:
		save.champ_pts += GameData.CHAMP_POINTS[clampi(pos - 1, 0, 11)]
	if mode == GameData.RaceMode.DAILY:
		save.mark_daily_done()

	var margin: float = 99.0
	for r in racers:
		if not bool(r["is_player"]) and not bool(r["elim"]):
			var m: float = absf(float(r["s"]) - float(player["s"])) / maxf(30.0, float(player["speed"]))
			margin = minf(margin, m)
	var photo_win: bool = (pos == 1 and margin < 0.35)
	if photo_win: save.photo_finishes += 1

	var base_c: int = 300 if pos == 1 else (200 if pos == 2 else (140 if pos == 3 else maxi(40, 120 - pos * 8)))
	coins_earned = base_c + maxi(0, start_position - pos) * 18 + (50 if rain else 0)
	save.coins += coins_earned
	xp_earned = 110 + (13 - pos) * 22 + (80 if pos == 1 else 0)
	leveled_up = save.add_xp(xp_earned)
	unlock_feed = save.report_missions_and_achievements(start_position, pos, combo, mode, photo_win)

	if forced != "":
		result_headline = forced
	elif photo_win:
		result_headline = "PHOTO FINISH! WIN BY %.3fs" % margin
	elif pos == 1:
		result_headline = "VICTORY! P1 CHAMPION"
	elif pos <= 3:
		result_headline = "PODIUM FINISH! P%d" % pos
	else:
		result_headline = "FINISHED P%d" % pos

	result_detail = "%s  •  Best Lap %s  •  +%d CR  •  +%d XP" % [
		String(circuit_data["name"]), GameData.format_time(best_lap_race), coins_earned, xp_earned]
	if pos <= 3:
		audio.play_cheer()

func _update_finished(dt: float) -> void:
	player["speed"] = move_toward(float(player["speed"]), 18.0, 18.0 * dt)
	player["s"] = float(player["s"]) + float(player["speed"]) * dt
	_place_racer_smooth(player, dt)
	CarBuilder.update_car_visual(player["vis"], float(player["speed"]), 0.0, false, false, false, rain, float(player["damage"]), dt)
	orbit_yaw += dt * 32.0
	_update_orbit_cam(7.2)
	audio.update_telemetry(0.18, 0.1, 0.0, false, false, false, dt)

func _update_replay(dt: float) -> void:
	if replay_buf.size() < 2:
		phase = GameData.RacePhase.FINISHED
		return
	replay_play_t += dt * (0.35 if replay_slowmo else 1.0)
	var end_t: float = float(replay_buf[replay_buf.size() - 1]["t"])
	if replay_play_t >= end_t:
		replay_play_t = float(replay_buf[0]["t"])

	var idx: int = 0
	for i in range(replay_buf.size() - 1):
		if float(replay_buf[i + 1]["t"]) >= replay_play_t:
			idx = i
			break
	var a: Dictionary = replay_buf[idx]
	var b: Dictionary = replay_buf[mini(idx + 1, replay_buf.size() - 1)]
	var f: float = clampf(inverse_lerp(float(a["t"]), float(b["t"]), replay_play_t), 0.0, 1.0)

	player["s"] = lerpf(float(a["s"]), float(b["s"]), f)
	player["lat"] = lerpf(float(a["lat"]), float(b["lat"]), f)
	player["speed"] = lerpf(float(a["spd"]), float(b["spd"]), f)
	_place_racer_smooth(player, dt)
	CarBuilder.update_car_visual(player["vis"], float(player["speed"]), lerpf(float(a["st"]), float(b["st"]), f), false, bool(a["drs"]), false, rain, float(player["damage"]), dt)

	var cpos: Vector3 = (player["node"] as Node3D).global_position
	var fwd: Vector3 = spline.forward_at(float(player["s"]))
	var side: Vector3 = spline.right_at(float(player["s"]))
	main_cam.global_position = main_cam.global_position.lerp(cpos + fwd * 8.5 + side * 4.2 + Vector3(0, 2.2, 0), 6.0 * dt)
	main_cam.look_at(cpos + Vector3(0, 0.65, 0), Vector3.UP)
	main_cam.fov = 48.0

func _update_ghost(dt: float) -> void:
	if ghost_vis.is_empty() or ghost_play.size() < 2:
		return
	var lap_t: float = maxf(0.0, race_time - lap_start_t)
	var idx_f: float = lap_t / 0.1
	var idx: int = clampi(int(floor(idx_f)), 0, ghost_play.size() - 2)
	var f: float = clampf(idx_f - float(idx), 0.0, 1.0)
	var gs: float = lerpf(ghost_play[idx].x, ghost_play[idx + 1].x, f)
	var glat: float = lerpf(ghost_play[idx].y, ghost_play[idx + 1].y, f)

	var gnode: Node3D = ghost_vis["root"]
	var pos: Vector3 = spline.pos_at(gs, glat, 0.04)
	var fwd: Vector3 = spline.forward_at(gs)
	var up: Vector3 = spline.up_at(gs)
	var right: Vector3 = spline.right_at(gs)
	gnode.global_transform = Transform3D(Basis(right, up, -fwd), pos)
	CarBuilder.update_car_visual(ghost_vis, 72.0, 0.0, false, false, false, false, 0.0, dt)

	var ps: float = spline.wrap_dist(float(player["s"]))
	ghost_delta = (gs - ps) / maxf(30.0, float(player["speed"]))

func _update_orbit_cam(dist: float) -> void:
	if not player.has("node") or not is_instance_valid(player["node"]):
		return
	var center: Vector3 = (player["node"] as Node3D).global_position + Vector3(0, 0.58, 0)
	var yaw_r: float = deg_to_rad(orbit_yaw)
	var pitch_r: float = deg_to_rad(orbit_pitch)
	var offset := Vector3(cos(pitch_r) * sin(yaw_r), sin(pitch_r), cos(pitch_r) * cos(yaw_r)) * dist
	main_cam.global_position = center + offset
	main_cam.look_at(center + Vector3(0, 0.05, 0), Vector3.UP)
	main_cam.fov = 46.0

func _update_race_camera(dt: float, is_cd: bool) -> void:
	var cnode: Node3D = player["node"]
	var cpos: Vector3 = cnode.global_position
	var fwd: Vector3 = -cnode.global_transform.basis.z
	var up: Vector3 = cnode.global_transform.basis.y
	var right: Vector3 = cnode.global_transform.basis.x
	var spd01: float = clampf(float(player["speed"]) / 98.0, 0.0, 1.0)
	var st: float = float(player["steer_vis"])

	var want_pos: Vector3
	var want_look: Vector3
	var want_fov: float = 64.0

	if is_cd:
		want_pos = cpos - fwd * 5.8 + up * 2.15 + right * sin(countdown_t * 0.9) * 0.65
		want_look = cpos + fwd * 14.0 + up * 1.1
		want_fov = 58.0
	else:
		match cam_mode:
			GameData.CameraView.TCAM:
				want_pos = cpos - fwd * 0.35 + up * 1.48
				want_look = cpos + fwd * 28.0 + right * (st * 2.2) + up * 0.85
				want_fov = 68.0 + spd01 * 12.0 + (5.0 if ers_active else 0.0)
			GameData.CameraView.COCKPIT:
				want_pos = cpos + fwd * 0.08 + up * 0.92
				want_look = cpos + fwd * 30.0 + right * (st * 2.0) + up * 0.72
				want_fov = 70.0 + spd01 * 10.0
			GameData.CameraView.HELI:
				want_pos = cpos - fwd * 13.5 + up * 9.5 + right * 4.0
				want_look = cpos + fwd * 10.0
				want_fov = 54.0
			_:
				want_pos = cpos - fwd * (5.6 + spd01 * 1.1) + up * (2.05 + spd01 * 0.15) - right * (st * 0.55)
				want_look = cpos + fwd * 16.0 + up * 0.95 + right * (st * 1.8)
				want_fov = 62.0 + spd01 * 14.0 + (6.0 if ers_active else 0.0)

	if not cam_init or cam_mode == GameData.CameraView.TCAM or cam_mode == GameData.CameraView.COCKPIT:
		cam_pos_smooth = want_pos
		cam_look_smooth = want_look
		cam_init = true
	else:
		var k: float = 1.0 - exp(-14.0 * dt)
		cam_pos_smooth = cam_pos_smooth.lerp(want_pos, k)
		cam_look_smooth = cam_look_smooth.lerp(want_look, k)

	shake_amt = move_toward(shake_amt, 0.0, dt * 2.4)
	var vib: float = (0.04 if bool(player["kerb"]) else 0.0) + spd01 * 0.01 + shake_amt * 0.24
	var jit := Vector3(randf_range(-vib, vib), randf_range(-vib, vib), randf_range(-vib, vib))

	main_cam.global_position = cam_pos_smooth + jit
	main_cam.look_at(cam_look_smooth, Vector3.UP.lerp(up, 0.45).normalized())
	main_cam.fov = lerpf(main_cam.fov, want_fov, 7.0 * dt)

func _place_racer_immediate(r: Dictionary) -> void:
	var s: float = float(r["s"])
	var pos: Vector3 = spline.pos_at(s, float(r["lat"]), 0.02)
	var b := Basis(spline.right_at(s), spline.up_at(s), -spline.forward_at(s))
	(r["node"] as Node3D).global_transform = Transform3D(b, pos)

func _place_racer_smooth(r: Dictionary, dt: float) -> void:
	var s: float = float(r["s"])
	var pos: Vector3 = spline.pos_at(s, float(r["lat"]), 0.02)
	var st: float = float(r["steer_vis"])
	var yaw: float = lerpf(float(r["yaw"]), -st * 7.0, 12.0 * dt)
	var roll: float = lerpf(float(r["roll"]), st * 2.4, 10.0 * dt)
	var pitch: float = lerpf(float(r["pitch"]), -1.5 if bool(r["braking"]) else 0.0, 10.0 * dt)
	r["yaw"] = yaw; r["roll"] = roll; r["pitch"] = pitch

	var base_b := Basis(spline.right_at(s), spline.up_at(s), -spline.forward_at(s)).orthonormalized()
	var dyn_b: Basis = (base_b * Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), deg_to_rad(roll)))).orthonormalized()
	var node: Node3D = r["node"]
	var k: float = 1.0 - exp(-34.0 * dt)
	var q_cur := Quaternion(node.global_transform.basis.orthonormalized())
	var q_dst := Quaternion(dyn_b)
	node.global_transform = Transform3D(Basis(q_cur.slerp(q_dst, k)), node.global_position.lerp(pos, k))

func _emit_car_fx() -> void:
	var cnode: Node3D = player["node"]
	var back_pos: Vector3 = cnode.global_position + cnode.global_transform.basis.z * 2.0 + Vector3(0, 0.18, 0)
	spark_fx.global_position = back_pos
	spark_fx.emitting = float(player["speed"]) > 76.0 or (bool(player["kerb"]) and float(player["speed"]) > 42.0)
	spray_fx.global_position = back_pos + Vector3(0, 0.2, 0)
	spray_fx.emitting = rain and float(player["speed"]) > 22.0

func _check_drs(norm_s: float) -> bool:
	var zones: Array = circuit_data.get("drs", [])
	for z in zones:
		var zv: Vector2 = z
		if norm_s >= zv.x and norm_s <= zv.y:
			return true
	return false

func _read_steer() -> float:
	var s: float = touch_steer
	if save.controls == GameData.ControlScheme.TILT:
		var acc: Vector3 = Input.get_accelerometer()
		if acc.length_squared() > 0.1:
			var tilt: float = clampf(acc.x * 0.24, -1.0, 1.0)
			if absf(tilt) > 0.05:
				s = tilt
	var kb: float = Input.get_axis("ui_left", "ui_right")
	if absf(kb) > 0.05:
		s = kb
	return clampf(s, -1.0, 1.0)

func _read_gas() -> bool:
	if save.auto_accel and not _read_brake():
		return true
	return touch_gas or Input.is_action_pressed("ui_up") or Input.is_key_pressed(KEY_W)

func _read_brake() -> bool:
	return touch_brake or Input.is_action_pressed("ui_down") or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_SPACE)

func _read_ers() -> bool:
	return touch_ers or Input.is_key_pressed(KEY_SHIFT)

func _setup_particles() -> void:
	spark_fx = _make_particles(Color(1.0, 0.72, 0.18), 0.10, 48, Vector3(0, -9.8, 0), 14.0)
	spray_fx = _make_particles(Color(0.78, 0.86, 0.96, 0.42), 0.42, 64, Vector3(0, 1.5, 0), 6.5)

	rain_fx = CPUParticles3D.new()
	rain_fx.amount = 220
	rain_fx.lifetime = 0.65
	rain_fx.emitting = false
	rain_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain_fx.emission_box_extents = Vector3(16.0, 0.5, 16.0)
	rain_fx.direction = Vector3(0, -1, 0)
	rain_fx.spread = 4.0
	rain_fx.initial_velocity_min = 28.0
	rain_fx.initial_velocity_max = 34.0
	var rm := BoxMesh.new()
	rm.size = Vector3(0.03, 0.55, 0.03)
	var rmat := StandardMaterial3D.new()
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.8, 0.9, 1.0, 0.45)
	rm.material = rmat
	rain_fx.mesh = rm
	add_child(rain_fx)

func _make_particles(col: Color, sz: float, amt: int, grav: Vector3, vel: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amt
	p.lifetime = 0.42
	p.emitting = false
	p.gravity = grav
	p.direction = Vector3(0, 0.4, 1)
	p.spread = 28.0
	p.initial_velocity_min = vel * 0.7
	p.initial_velocity_max = vel * 1.2
	var bm := BoxMesh.new()
	bm.size = Vector3(sz, sz, sz)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	bm.material = m
	p.mesh = bm
	add_child(p)
	return p
