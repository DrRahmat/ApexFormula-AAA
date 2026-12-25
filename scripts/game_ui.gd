extends CanvasLayer

const GameData = preload("res://scripts/game_data.gd")
const MinimapWidget = preload("res://scripts/minimap_widget.gd")

const BG_GLASS := Color(0.05, 0.07, 0.11, 0.84)
const BG_LIGHT := Color(0.11, 0.14, 0.22, 0.88)
const NEON_LIME := Color(0.62, 0.94, 0.08)
const RACE_RED := Color(0.94, 0.14, 0.18)
const ERS_CYAN := Color(0.12, 0.86, 1.0)
const GOLD_COL := Color(1.0, 0.80, 0.18)
const MUTED := Color(0.66, 0.74, 0.86)

var game: Node3D
var root_ctrl: Control

# Screens
var menu_panel: Control
var hud_panel: Control
var pause_panel: Control
var results_panel: Control
var photo_panel: Control
var replay_panel: Control

# Menu selections
var sel_mode: int = GameData.RaceMode.GRAND_PRIX
var sel_track: int = 0
var sel_diff: int = 1
var sel_rain: bool = false
var sel_tyre: int = 0
var browse_livery: int = 0

# Menu widgets
var lbl_coins: Label
var lbl_level: Label
var bar_xp: ProgressBar
var lbl_daily_chip: Label
var btn_sfx_top: Button
var btn_gfx_top: Button
var lbl_mode_title: Label
var lbl_mode_desc: Label
var lbl_track_title: Label
var lbl_track_meta: Label
var btn_diff: Button
var btn_weather: Button
var btn_tyre: Button
var lbl_stats: Label
var lbl_liv_title: Label
var sw_pri: ColorRect
var sw_acc: ColorRect
var lbl_liv_meta: Label
var btn_buy_liv: Button
var lbl_missions: Label

# HUD widgets
var lbl_pos: Label
var lbl_lap: Label
var lbl_time: Label
var lbl_delta: Label
var lbl_tower: Label
var gantry_box: Control
var gantry_discs: Array = []
var popup_box: PanelContainer
var lbl_popup: Label
var lbl_combo: Label
var lbl_brake_cue: Label
var btn_cam: Button
var minimap: Control
var last_map_circuit: int = -1

var rpm_leds: Array = []
var lbl_speed: Label
var lbl_gear: Label
var drs_box: PanelContainer
var lbl_drs: Label
var lbl_aero: Label
var bar_ers: ProgressBar
var lbl_ers: Label
var bar_tyre: ProgressBar
var lbl_tyre: Label
var btn_pit: Button

# True Multi-Touch Pedal & Steering Zones
var pad_left: Panel
var pad_right: Panel
var pad_brake: Panel
var pad_gas: Panel
var pad_ers: Panel
var steer_container: Control
var lbl_tilt_hint: Label
var active_touches: Dictionary = {} # finger_idx -> Vector2 global pos
var mouse_down: bool = false
var mouse_pos: Vector2 = Vector2.ZERO

# Pause widgets
var btn_p_ctrl: Button
var btn_p_auto: Button
var btn_p_sfx: Button
var btn_p_hap: Button
var btn_p_gfx: Button

# Results widgets
var lbl_res_head: Label
var lbl_res_det: Label
var lbl_res_stand: Label
var lbl_res_unl: Label
var btn_share: Button

var prev_phase: int = -99

func setup(race_ctrl: Node3D) -> void:
	game = race_ctrl
	browse_livery = int(game.save.selected_livery)
	sel_tyre = int(game.save.selected_compound)

	root_ctrl = Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root_ctrl)

	_build_menu()
	_build_hud()
	_build_pause()
	_build_photo()
	_build_replay()
	_build_results()

	_refresh_menu()
	_sync_panels()

func _input(event: InputEvent) -> void:
	if game == null:
		return
	var in_race: bool = (game.phase == GameData.RacePhase.COUNTDOWN or game.phase == GameData.RacePhase.RACING or game.phase == GameData.RacePhase.PIT_STOP) and not game.paused and not game.photo_mode

	# Showroom & Photo drag-to-orbit
	if (game.phase == GameData.RacePhase.MENU or game.photo_mode) and event is InputEventScreenDrag:
		var dg: InputEventScreenDrag = event
		var vp_w: float = get_viewport().get_visible_rect().size.x
		if game.photo_mode or (dg.position.x > vp_w * 0.33 and dg.position.x < vp_w * 0.67):
			game.orbit_yaw -= dg.relative.x * 0.35

	if not in_race:
		if not active_touches.is_empty() or mouse_down:
			active_touches.clear()
			mouse_down = false
			_evaluate_touch_zones()
		return

	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			active_touches[st.index] = st.position
		else:
			active_touches.erase(st.index)
		_evaluate_touch_zones()
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		active_touches[sd.index] = sd.position
		_evaluate_touch_zones()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			mouse_down = mb.pressed
			mouse_pos = mb.position
			_evaluate_touch_zones()
	elif event is InputEventMouseMotion and mouse_down:
		mouse_pos = (event as InputEventMouseMotion).position
		_evaluate_touch_zones()

func _evaluate_touch_zones() -> void:
	var pts: Array = []
	for k in active_touches.keys():
		pts.append(active_touches[k])
	if mouse_down and active_touches.is_empty():
		pts.append(mouse_pos)

	var h_l: bool = false
	var h_r: bool = false
	var h_gas: bool = false
	var h_brk: bool = false
	var h_ers: bool = false

	var use_btns: bool = int(game.save.controls) == GameData.ControlScheme.BUTTONS
	for p in pts:
		if use_btns and pad_left.get_global_rect().has_point(p): h_l = true
		if use_btns and pad_right.get_global_rect().has_point(p): h_r = true
		if pad_gas.get_global_rect().has_point(p): h_gas = true
		if pad_brake.get_global_rect().has_point(p): h_brk = true
		if pad_ers.get_global_rect().has_point(p): h_ers = true

	game.touch_steer = (-1.0 if h_l else 0.0) + (1.0 if h_r else 0.0)
	game.touch_gas = h_gas
	game.touch_brake = h_brk
	game.touch_ers = h_ers

	pad_left.modulate = Color(1.3, 1.3, 1.3) if h_l else Color.WHITE
	pad_right.modulate = Color(1.3, 1.3, 1.3) if h_r else Color.WHITE
	pad_gas.modulate = Color(1.35, 1.35, 1.35) if h_gas else Color.WHITE
	pad_brake.modulate = Color(1.35, 1.35, 1.35) if h_brk else Color.WHITE
	pad_ers.modulate = Color(1.35, 1.35, 1.35) if h_ers else Color.WHITE

func _process(_dt: float) -> void:
	if game == null:
		return
	if game.phase != prev_phase:
		prev_phase = game.phase
		_sync_panels()
		if game.phase == GameData.RacePhase.MENU:
			_refresh_menu()
		elif game.phase == GameData.RacePhase.FINISHED:
			_refresh_results()

	pause_panel.visible = game.paused
	photo_panel.visible = game.photo_mode
	if game.paused:
		_refresh_pause()

	if game.phase == GameData.RacePhase.COUNTDOWN or game.phase == GameData.RacePhase.RACING or game.phase == GameData.RacePhase.PIT_STOP:
		hud_panel.visible = not game.photo_mode
		_update_hud()

func _sync_panels() -> void:
	menu_panel.visible = (game.phase == GameData.RacePhase.MENU)
	hud_panel.visible = (game.phase == GameData.RacePhase.COUNTDOWN or game.phase == GameData.RacePhase.RACING or game.phase == GameData.RacePhase.PIT_STOP)
	results_panel.visible = (game.phase == GameData.RacePhase.FINISHED)
	replay_panel.visible = (game.phase == GameData.RacePhase.REPLAY)
	pause_panel.visible = game.paused
	photo_panel.visible = game.photo_mode

func _build_menu() -> void:
	menu_panel = _make_area(root_ctrl, 0, 0, 1, 1)

	# Top Broadcast Header
	var top := _make_card(menu_panel, 0.02, 0.02, 0.98, 0.12, BG_GLASS)
	_make_label(top, "APEX FORMULA", 34, Color.WHITE, 0.02, 0.10, 0.24, 0.90, HORIZONTAL_ALIGNMENT_LEFT)
	_make_label(top, "v2.0 AAA", 18, NEON_LIME, 0.22, 0.22, 0.31, 0.78, HORIZONTAL_ALIGNMENT_LEFT)

	lbl_level = _make_label(top, "LEVEL 1", 20, NEON_LIME, 0.32, 0.10, 0.46, 0.55, HORIZONTAL_ALIGNMENT_LEFT)
	bar_xp = _make_bar(top, 0.32, 0.58, 0.46, 0.82, NEON_LIME)

	lbl_daily_chip = _make_label(top, "DAILY READY", 19, GOLD_COL, 0.48, 0.15, 0.69, 0.85, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_coins = _make_label(top, "350 CR", 24, GOLD_COL, 0.70, 0.15, 0.81, 0.85, HORIZONTAL_ALIGNMENT_RIGHT)

	btn_sfx_top = _make_btn(top, "SFX ON", 18, 0.82, 0.16, 0.90, 0.84, BG_LIGHT, Color.WHITE, func() -> void:
		game.save.sound_on = not game.save.sound_on
		game.audio.set_sound_enabled(game.save.sound_on)
		game.save.save_now()
		game.audio.play_click()
		_refresh_menu()
	)
	btn_gfx_top = _make_btn(top, "GFX HIGH", 18, 0.91, 0.16, 0.99, 0.84, BG_LIGHT, ERS_CYAN, func() -> void:
		game.apply_quality((int(game.save.quality) + 1) % 4)
		game.save.save_now()
		game.audio.play_click()
		_refresh_menu()
	)

	# Left Card: Race Setup
	var left := _make_card(menu_panel, 0.02, 0.15, 0.33, 0.95, BG_GLASS)
	_make_label(left, "RACE MODE", 16, MUTED, 0.05, 0.03, 0.95, 0.09, HORIZONTAL_ALIGNMENT_LEFT)
	_make_btn(left, "◀", 22, 0.05, 0.10, 0.18, 0.19, BG_LIGHT, Color.WHITE, func() -> void:
		sel_mode = (sel_mode + 4) % 5; game.audio.play_click(); _refresh_menu()
	)
	lbl_mode_title = _make_label(left, "GRAND PRIX", 23, Color.WHITE, 0.19, 0.10, 0.81, 0.19, HORIZONTAL_ALIGNMENT_CENTER)
	_make_btn(left, "▶", 22, 0.82, 0.10, 0.95, 0.19, BG_LIGHT, Color.WHITE, func() -> void:
		sel_mode = (sel_mode + 1) % 5; game.audio.play_click(); _refresh_menu()
	)
	lbl_mode_desc = _make_label(left, "", 16, MUTED, 0.05, 0.20, 0.95, 0.31, HORIZONTAL_ALIGNMENT_LEFT, true)

	_make_label(left, "CIRCUIT (6 GRAND PRIX)", 16, MUTED, 0.05, 0.33, 0.95, 0.39, HORIZONTAL_ALIGNMENT_LEFT)
	_make_btn(left, "◀", 22, 0.05, 0.40, 0.18, 0.49, BG_LIGHT, Color.WHITE, func() -> void:
		sel_track = (sel_track + game.circuits.size() - 1) % game.circuits.size()
		game.set_preview(sel_track, sel_rain, browse_livery)
		game.audio.play_click(); _refresh_menu()
	)
	lbl_track_title = _make_label(left, "HARBOUR GP", 22, NEON_LIME, 0.19, 0.40, 0.81, 0.49, HORIZONTAL_ALIGNMENT_CENTER)
	_make_btn(left, "▶", 22, 0.82, 0.40, 0.95, 0.49, BG_LIGHT, Color.WHITE, func() -> void:
		sel_track = (sel_track + 1) % game.circuits.size()
		game.set_preview(sel_track, sel_rain, browse_livery)
		game.audio.play_click(); _refresh_menu()
	)
	lbl_track_meta = _make_label(left, "", 16, MUTED, 0.05, 0.50, 0.95, 0.64, HORIZONTAL_ALIGNMENT_LEFT, true)

	btn_diff = _make_btn(left, "AI: PRO", 19, 0.05, 0.66, 0.48, 0.75, BG_LIGHT, Color.WHITE, func() -> void:
		sel_diff = (sel_diff + 1) % 4; game.audio.play_click(); _refresh_menu()
	)
	btn_weather = _make_btn(left, "DRY CLEAR", 19, 0.52, 0.66, 0.95, 0.75, BG_LIGHT, ERS_CYAN, func() -> void:
		sel_rain = not sel_rain
		sel_tyre = GameData.TyreCompound.WET if sel_rain else GameData.TyreCompound.SOFT
		game.set_preview(sel_track, sel_rain, browse_livery)
		game.audio.play_click(); _refresh_menu()
	)
	btn_tyre = _make_btn(left, "TYRE: SOFT", 19, 0.05, 0.78, 0.95, 0.87, BG_LIGHT, Color.WHITE, func() -> void:
		sel_tyre = (sel_tyre + 1) % 4
		game.save.selected_compound = sel_tyre
		game.build_showroom_preview()
		game.audio.play_click(); _refresh_menu()
	)
	lbl_stats = _make_label(left, "", 16, MUTED, 0.05, 0.89, 0.95, 0.97, HORIZONTAL_ALIGNMENT_CENTER)

	# Right Card: 3D Showroom Garage + Missions + RACE NOW
	var right := _make_card(menu_panel, 0.67, 0.15, 0.98, 0.95, BG_GLASS)
	_make_label(right, "TEAM GARAGE (10 LIVERIES)", 16, MUTED, 0.05, 0.03, 0.95, 0.09, HORIZONTAL_ALIGNMENT_LEFT)
	_make_btn(right, "◀", 22, 0.05, 0.10, 0.18, 0.20, BG_LIGHT, Color.WHITE, func() -> void:
		browse_livery = (browse_livery + game.liveries.size() - 1) % game.liveries.size()
		game.set_preview(sel_track, sel_rain, browse_livery)
		game.audio.play_click(); _refresh_menu()
	)
	lbl_liv_title = _make_label(right, "#1 CRIMSON APEX", 21, Color.WHITE, 0.19, 0.10, 0.81, 0.20, HORIZONTAL_ALIGNMENT_CENTER)
	_make_btn(right, "▶", 22, 0.82, 0.10, 0.95, 0.20, BG_LIGHT, Color.WHITE, func() -> void:
		browse_livery = (browse_livery + 1) % game.liveries.size()
		game.set_preview(sel_track, sel_rain, browse_livery)
		game.audio.play_click(); _refresh_menu()
	)

	sw_pri = _make_rect(right, 0.05, 0.22, 0.30, 0.26, RACE_RED)
	sw_acc = _make_rect(right, 0.32, 0.22, 0.48, 0.26, GOLD_COL)
	lbl_liv_meta = _make_label(right, "", 16, MUTED, 0.05, 0.27, 0.95, 0.38, HORIZONTAL_ALIGNMENT_LEFT, true)

	btn_buy_liv = _make_btn(right, "EQUIPPED ✔", 20, 0.05, 0.40, 0.95, 0.50, BG_LIGHT, Color.WHITE, func() -> void:
		if game.save.try_buy_livery(browse_livery):
			game.audio.play_cheer()
			game.show_popup("EQUIPPED %s!" % String(game.liveries[browse_livery]["name"]).to_upper(), 1.5)
		else:
			game.show_popup("NOT ENOUGH CR — RACE & COMPLETE MISSIONS!", 1.5)
		_refresh_menu()
	)

	var miss_card := _make_card(right, 0.05, 0.53, 0.95, 0.78, Color(0.03, 0.05, 0.09, 0.78))
	lbl_missions = _make_label(miss_card, "", 16, Color.WHITE, 0.05, 0.05, 0.95, 0.95, HORIZONTAL_ALIGNMENT_LEFT, true)

	_make_btn(right, "RACE NOW  ▶", 30, 0.05, 0.81, 0.95, 0.96, NEON_LIME, Color(0.04, 0.06, 0.08), func() -> void:
		game.audio.play_click()
		game.start_race(sel_mode, sel_track, sel_diff, sel_rain, sel_tyre)
	)

func _build_hud() -> void:
	hud_panel = _make_area(root_ctrl, 0, 0, 1, 1)

	# Top-Left: Broadcast Timing Tower
	var tower := _make_card(hud_panel, 0.015, 0.025, 0.22, 0.34, BG_GLASS)
	lbl_pos = _make_label(tower, "P12", 42, NEON_LIME, 0.06, 0.02, 0.44, 0.28, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_lap = _make_label(tower, "LAP 1/3", 20, Color.WHITE, 0.44, 0.04, 0.94, 0.18, HORIZONTAL_ALIGNMENT_RIGHT)
	lbl_time = _make_label(tower, "0:00.000", 18, MUTED, 0.44, 0.18, 0.94, 0.31, HORIZONTAL_ALIGNMENT_RIGHT)
	lbl_delta = _make_label(tower, "GAP AHEAD", 17, ERS_CYAN, 0.06, 0.31, 0.94, 0.42, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_tower = _make_label(tower, "", 17, Color.WHITE, 0.06, 0.44, 0.94, 0.96, HORIZONTAL_ALIGNMENT_LEFT, true)

	# Top-Center: 5-Light Start Gantry + Popup Banner + Brake Cue
	gantry_box = _make_card(hud_panel, 0.36, 0.05, 0.64, 0.18, BG_GLASS)
	gantry_discs.clear()
	for i in range(5):
		var x0: float = 0.07 + float(i) * 0.18
		gantry_discs.append(_make_rect(gantry_box, x0, 0.20, x0 + 0.13, 0.80, Color(0.16, 0.16, 0.20)))

	popup_box = _make_card_container(hud_panel, 0.29, 0.04, 0.71, 0.13, BG_LIGHT)
	lbl_popup = _make_label(popup_box, "", 25, NEON_LIME, 0.02, 0.05, 0.98, 0.95, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_combo = _make_label(hud_panel, "", 23, GOLD_COL, 0.32, 0.15, 0.68, 0.22, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_brake_cue = _make_label(hud_panel, "▼   BRAKE   ▼", 32, RACE_RED, 0.35, 0.25, 0.65, 0.34, HORIZONTAL_ALIGNMENT_CENTER)

	# Top-Right: Camera / Photo / Pause + Live Circuit Minimap
	btn_cam = _make_btn(hud_panel, "T-CAM", 18, 0.74, 0.025, 0.82, 0.10, BG_GLASS, Color.WHITE, func() -> void:
		game.cycle_camera()
		var cnames: Array = ["T-CAM", "CHASE", "COCKPIT", "HELI"]
		btn_cam.text = cnames[game.cam_mode]
	)
	_make_btn(hud_panel, "PHOTO", 18, 0.83, 0.025, 0.91, 0.10, BG_GLASS, ERS_CYAN, func() -> void:
		game.photo_mode = not game.photo_mode
	)
	_make_btn(hud_panel, "❚❚", 22, 0.92, 0.025, 0.985, 0.10, BG_GLASS, Color.WHITE, func() -> void:
		game.set_paused(true)
	)

	var map_card := _make_card(hud_panel, 0.84, 0.12, 0.985, 0.38, BG_GLASS)
	minimap = MinimapWidget.new()
	minimap.set_anchors_preset(Control.PRESET_FULL_RECT)
	minimap.offset_left = 10; minimap.offset_top = 10; minimap.offset_right = -10; minimap.offset_bottom = -10
	map_card.add_child(minimap)

	# Bottom-Center: F1 Halo Telemetry Pod
	var tele := _make_card(hud_panel, 0.32, 0.74, 0.68, 0.98, BG_GLASS)
	rpm_leds.clear()
	for i in range(15):
		var lx: float = 0.05 + float(i) * 0.060
		rpm_leds.append(_make_rect(tele, lx, 0.06, lx + 0.048, 0.16, Color(0.16, 0.18, 0.22)))

	var gear_card := _make_card(tele, 0.05, 0.22, 0.24, 0.78, Color(1, 1, 1, 0.07))
	_make_label(gear_card, "GEAR", 13, MUTED, 0, 0.04, 1, 0.30, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_gear = _make_label(gear_card, "1", 44, NEON_LIME, 0, 0.24, 1, 0.96, HORIZONTAL_ALIGNMENT_CENTER)

	lbl_speed = _make_label(tele, "0", 58, Color.WHITE, 0.26, 0.18, 0.65, 0.74, HORIZONTAL_ALIGNMENT_CENTER)
	_make_label(tele, "KM/H", 15, MUTED, 0.26, 0.66, 0.65, 0.82, HORIZONTAL_ALIGNMENT_CENTER)

	drs_box = _make_card_container(tele, 0.67, 0.22, 0.95, 0.52, Color(0.15, 0.18, 0.22))
	lbl_drs = _make_label(drs_box, "DRS —", 19, Color.WHITE, 0, 0, 1, 1, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_aero = _make_label(tele, "AERO 100%", 15, MUTED, 0.67, 0.55, 0.95, 0.78, HORIZONTAL_ALIGNMENT_CENTER)

	bar_ers = _make_bar(tele, 0.05, 0.83, 0.48, 0.95, ERS_CYAN)
	lbl_ers = _make_label(tele, "ERS 100%", 13, Color.WHITE, 0.05, 0.82, 0.48, 0.96, HORIZONTAL_ALIGNMENT_CENTER)

	bar_tyre = _make_bar(tele, 0.52, 0.83, 0.95, 0.95, NEON_LIME)
	lbl_tyre = _make_label(tele, "S 100%", 13, Color.WHITE, 0.52, 0.82, 0.95, 0.96, HORIZONTAL_ALIGNMENT_CENTER)

	btn_pit = _make_btn(hud_panel, "BOX NOW • PIT STOP", 21, 0.39, 0.64, 0.61, 0.72, GOLD_COL, Color.BLACK, func() -> void:
		game.request_pit = true
	)
	btn_pit.visible = false

	# Bottom-Left & Bottom-Right Multi-Touch Controls
	steer_container = _make_area(hud_panel, 0.015, 0.68, 0.30, 0.97)
	pad_left = _make_touch_pad(steer_container, "◀", 44, 0.00, 0.00, 0.47, 1.00, BG_LIGHT, Color.WHITE)
	pad_right = _make_touch_pad(steer_container, "▶", 44, 0.53, 0.00, 1.00, 1.00, BG_LIGHT, Color.WHITE)

	lbl_tilt_hint = _make_label(hud_panel, "TILT STEERING ACTIVE", 18, ERS_CYAN, 0.02, 0.88, 0.28, 0.96, HORIZONTAL_ALIGNMENT_LEFT)

	var pedals := _make_area(hud_panel, 0.70, 0.55, 0.985, 0.97)
	pad_ers = _make_touch_pad(pedals, "ERS BOOST", 22, 0.38, 0.00, 1.00, 0.34, Color(0.08, 0.42, 0.62, 0.90), ERS_CYAN)
	pad_brake = _make_touch_pad(pedals, "BRAKE", 25, 0.00, 0.40, 0.46, 1.00, Color(0.55, 0.10, 0.14, 0.90), Color.WHITE)
	pad_gas = _make_touch_pad(pedals, "GAS", 28, 0.52, 0.38, 1.00, 1.00, Color(0.20, 0.54, 0.10, 0.92), Color.WHITE)

func _build_pause() -> void:
	pause_panel = _make_rect(root_ctrl, 0, 0, 1, 1, Color(0.02, 0.03, 0.06, 0.78))
	var card := _make_card(pause_panel, 0.28, 0.12, 0.72, 0.88, BG_GLASS)
	_make_label(card, "RACE PAUSED", 36, Color.WHITE, 0.08, 0.04, 0.92, 0.16, HORIZONTAL_ALIGNMENT_CENTER)

	btn_p_ctrl = _make_btn(card, "CONTROLS: BUTTONS", 21, 0.08, 0.20, 0.92, 0.31, BG_LIGHT, ERS_CYAN, func() -> void:
		game.save.controls = (int(game.save.controls) + 1) % 2; game.save.save_now(); _refresh_pause()
	)
	btn_p_auto = _make_btn(card, "AUTO-GAS: OFF", 18, 0.08, 0.34, 0.48, 0.44, BG_LIGHT, Color.WHITE, func() -> void:
		game.save.auto_accel = not game.save.auto_accel; game.save.save_now(); _refresh_pause()
	)
	btn_p_sfx = _make_btn(card, "SOUND: ON", 18, 0.52, 0.34, 0.92, 0.44, BG_LIGHT, Color.WHITE, func() -> void:
		game.save.sound_on = not game.save.sound_on; game.audio.set_sound_enabled(game.save.sound_on); game.save.save_now(); _refresh_pause()
	)
	btn_p_hap = _make_btn(card, "HAPTICS: ON", 18, 0.08, 0.47, 0.48, 0.57, BG_LIGHT, Color.WHITE, func() -> void:
		game.save.haptics_on = not game.save.haptics_on; game.save.save_now(); _refresh_pause()
	)
	btn_p_gfx = _make_btn(card, "GFX: HIGH", 18, 0.52, 0.47, 0.92, 0.57, BG_LIGHT, Color.WHITE, func() -> void:
		game.apply_quality((int(game.save.quality) + 1) % 4); game.save.save_now(); _refresh_pause()
	)
	_make_btn(card, "RESUME RACE", 26, 0.08, 0.62, 0.92, 0.75, NEON_LIME, Color.BLACK, func() -> void:
		game.set_paused(false)
	)
	_make_btn(card, "RESTART", 21, 0.08, 0.79, 0.48, 0.92, BG_LIGHT, Color.WHITE, func() -> void:
		game.start_race(game.mode, game.circuit_idx, game.difficulty, game.rain, sel_tyre)
	)
	_make_btn(card, "GARAGE", 21, 0.52, 0.79, 0.92, 0.92, RACE_RED, Color.WHITE, func() -> void:
		game.back_to_menu()
	)

func _build_photo() -> void:
	photo_panel = _make_area(root_ctrl, 0, 0, 1, 1)
	var bar := _make_card(photo_panel, 0.30, 0.85, 0.70, 0.96, BG_GLASS)
	_make_label(bar, "PHOTO ORBIT MODE  •  DRAG TO ROTATE", 19, MUTED, 0.04, 0.1, 0.70, 0.9, HORIZONTAL_ALIGNMENT_LEFT)
	_make_btn(bar, "EXIT", 20, 0.74, 0.15, 0.96, 0.85, RACE_RED, Color.WHITE, func() -> void:
		game.photo_mode = false
	)

func _build_replay() -> void:
	replay_panel = _make_area(root_ctrl, 0, 0, 1, 1)
	var top := _make_card(replay_panel, 0.28, 0.03, 0.72, 0.11, BG_GLASS)
	_make_label(top, "HIGHLIGHT REPLAY  •  APEX TV", 23, GOLD_COL, 0, 0, 1, 1, HORIZONTAL_ALIGNMENT_CENTER)
	var bot := _make_card(replay_panel, 0.32, 0.86, 0.68, 0.96, BG_GLASS)
	_make_btn(bot, "SLOW-MO", 20, 0.05, 0.15, 0.48, 0.85, BG_LIGHT, ERS_CYAN, func() -> void:
		game.replay_slowmo = not game.replay_slowmo
	)
	_make_btn(bot, "GARAGE", 20, 0.52, 0.15, 0.95, 0.85, NEON_LIME, Color.BLACK, func() -> void:
		game.back_to_menu()
	)

func _build_results() -> void:
	results_panel = _make_rect(root_ctrl, 0, 0, 1, 1, Color(0.02, 0.03, 0.07, 0.82))
	var card := _make_card(results_panel, 0.10, 0.07, 0.90, 0.93, BG_GLASS)
	lbl_res_head = _make_label(card, "VICTORY! P1", 44, NEON_LIME, 0.04, 0.04, 0.96, 0.17, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_res_det = _make_label(card, "", 21, Color.WHITE, 0.04, 0.17, 0.96, 0.25, HORIZONTAL_ALIGNMENT_CENTER)

	var lbox := _make_card(card, 0.04, 0.28, 0.56, 0.78, Color(0.03, 0.05, 0.09, 0.85))
	lbl_res_stand = _make_label(lbox, "", 18, Color.WHITE, 0.05, 0.04, 0.95, 0.96, HORIZONTAL_ALIGNMENT_LEFT, true)

	var rbox := _make_card(card, 0.59, 0.28, 0.96, 0.78, Color(0.03, 0.05, 0.09, 0.85))
	lbl_res_unl = _make_label(rbox, "", 18, GOLD_COL, 0.05, 0.04, 0.95, 0.96, HORIZONTAL_ALIGNMENT_LEFT, true)

	_make_btn(card, "RACE AGAIN", 24, 0.04, 0.82, 0.30, 0.95, NEON_LIME, Color.BLACK, func() -> void:
		game.start_race(game.mode, game.circuit_idx, game.difficulty, game.rain, sel_tyre)
	)
	_make_btn(card, "HIGHLIGHT REPLAY", 20, 0.32, 0.82, 0.56, 0.95, BG_LIGHT, ERS_CYAN, func() -> void:
		game.start_replay()
	)
	btn_share = _make_btn(card, "COPY SHARE", 20, 0.58, 0.82, 0.76, 0.95, BG_LIGHT, GOLD_COL, func() -> void:
		var msg: String = "APEX FORMULA: started P%d, finished P%d at %s! Best lap %s #ApexFormula" % [
			game.start_position, int(game.player["pos"]), String(game.circuit_data["name"]), GameData.format_time(game.best_lap_race)]
		DisplayServer.clipboard_set(msg)
		btn_share.text = "COPIED!"
	)
	_make_btn(card, "GARAGE", 21, 0.78, 0.82, 0.96, 0.95, RACE_RED, Color.WHITE, func() -> void:
		game.back_to_menu()
	)

func _refresh_menu() -> void:
	var sv: RefCounted = game.save
	lbl_coins.text = "%d CR" % sv.coins
	lbl_level.text = "LEVEL %d" % sv.get_level()
	bar_xp.value = sv.get_level_progress() * 100.0
	btn_sfx_top.text = "SFX ON" if sv.sound_on else "SFX OFF"
	var qnames: Array = ["LOW 30", "MEDIUM", "HIGH", "ULTRA"]
	btn_gfx_top.text = "GFX %s" % qnames[clampi(sv.quality, 0, 3)]

	var missions: Array = sv.get_daily_missions()
	var done_cnt: int = 0
	var m_txt: String = "DAILY MISSIONS\n"
	for m in missions:
		if bool(m["complete"]): done_cnt += 1
		var mk: String = "✔" if bool(m["complete"]) else "•"
		m_txt += "\n%s %s (%d/%d)  +%d" % [mk, String(m["title"]), int(m["progress"]), int(m["target"]), int(m["reward"])]
	lbl_missions.text = m_txt
	lbl_daily_chip.text = "%s • STREAK %d • %d/3" % [("DAILY DONE" if sv.is_daily_done() else "DAILY READY"), sv.daily_streak, done_cnt]

	lbl_mode_title.text = GameData.MODE_NAMES[sel_mode]
	lbl_mode_desc.text = GameData.MODE_DESCS[sel_mode]

	var c: Dictionary = game.circuits[sel_track]
	lbl_track_title.text = String(c["name"]).to_upper()
	var best: float = sv.get_best_lap(sel_track)
	var bstr: String = ("Best Lap: " + GameData.format_time(best)) if best > 0.0 else "No Circuit Record Yet"
	lbl_track_meta.text = "%s  •  %d DRS Zones\n%s\n%s" % [String(c["loc"]), (c["drs"] as Array).size(), String(c["tagline"]), bstr]

	btn_diff.text = "AI: %s" % GameData.DIFF_NAMES[sel_diff]
	btn_weather.text = "WET RAIN" if sel_rain else "DRY CLEAR"
	btn_tyre.text = "TYRE COMPOUND: %s" % GameData.tyre_name(sel_tyre)
	lbl_stats.text = "Wins %d  •  Podiums %d  •  Champ %d pts" % [sv.wins, sv.podiums, sv.champ_pts]

	var liv: Dictionary = game.liveries[browse_livery]
	lbl_liv_title.text = "#%d  %s" % [int(liv["num"]), String(liv["name"]).to_upper()]
	sw_pri.color = liv["pri"]
	sw_acc.color = liv["acc"]
	var unl: bool = sv.is_livery_unlocked(browse_livery)
	var eq: bool = (sv.selected_livery == browse_livery)
	lbl_liv_meta.text = "Team %s  •  Sponsor: %s\n%s" % [String(liv["code"]), String(liv["sponsor"]), ("Owned in Garage" if unl else String(liv["hint"]))]
	btn_buy_liv.text = "EQUIPPED  ✔" if eq else ("EQUIP LIVERY" if unl else ("BUY  %d CR" % int(liv["cost"])))

func _refresh_pause() -> void:
	var sv: RefCounted = game.save
	btn_p_ctrl.text = "CONTROLS: %s" % ("TILT GYRO" if sv.controls == 1 else "TOUCH BUTTONS")
	btn_p_auto.text = "AUTO-GAS: %s" % ("ON" if sv.auto_accel else "OFF")
	btn_p_sfx.text = "SOUND: %s" % ("ON" if sv.sound_on else "OFF")
	btn_p_hap.text = "HAPTICS: %s" % ("ON" if sv.haptics_on else "OFF")
	var qnames: Array = ["LOW 30", "MEDIUM", "HIGH", "ULTRA"]
	btn_p_gfx.text = "GFX: %s" % qnames[clampi(sv.quality, 0, 3)]

func _refresh_results() -> void:
	lbl_res_head.text = game.result_headline
	lbl_res_det.text = game.result_detail
	btn_share.text = "COPY SHARE"

	var sorted: Array = game.racers.duplicate()
	sorted.sort_custom(func(a, b) -> bool: return int(a["pos"]) < int(b["pos"]))
	var tbl: String = "CLASSIFICATION\n"
	for i in range(mini(12, sorted.size())):
		var r: Dictionary = sorted[i]
		var tag: String = "  ◀ YOU" if bool(r["is_player"]) else (" [OUT]" if bool(r["elim"]) else "")
		tbl += "\nP%02d   %s   %s%s" % [int(r["pos"]), String(r["code"]), String(r["name"]), tag]
	lbl_res_stand.text = tbl

	var unl: String = "REWARDS & PROGRESSION\n\nCoins Earned: +%d CR\nXP Gained: +%d XP" % [game.coins_earned, game.xp_earned]
	if game.leveled_up:
		unl += "\n★ LEVEL UP! NOW LEVEL %d!" % game.save.get_level()
	if not game.unlock_feed.is_empty():
		unl += "\n\nMILESTONES:"
		for item in game.unlock_feed:
			unl += "\n★ " + item
	else:
		unl += "\n\nCareer Wins: %d\nChampionship Points: %d" % [game.save.wins, game.save.champ_pts]
	lbl_res_unl.text = unl

func _update_hud() -> void:
	if game.player.is_empty():
		return
	var p: Dictionary = game.player
	var p_pos: int = int(p["pos"])
	lbl_pos.text = "P%d" % p_pos

	if game.mode == GameData.RaceMode.SPRINT or game.mode == GameData.RaceMode.DAILY:
		lbl_lap.text = "TIME %.1fs" % maxf(0.0, 60.0 - game.race_time)
	elif game.mode == GameData.RaceMode.SURVIVAL:
		lbl_lap.text = "OUT IN %.1fs" % maxf(0.0, game.survival_clock)
	else:
		lbl_lap.text = "LAP %d/%d" % [mini(int(p["lap"]), game.total_laps), game.total_laps]

	lbl_time.text = GameData.format_time(maxf(0.0, game.race_time - game.lap_start_t))

	if game.mode == GameData.RaceMode.TIME_TRIAL and absf(game.ghost_delta) > 0.001:
		var ahead: bool = game.ghost_delta < 0.0
		lbl_delta.modulate = NEON_LIME if ahead else RACE_RED
		lbl_delta.text = "GHOST %s%.2fs" % [("" if ahead else "+"), game.ghost_delta]
	elif p_pos > 1:
		lbl_delta.modulate = ERS_CYAN
		lbl_delta.text = "GAP AHEAD +%.2fs" % game.gap_ahead
	else:
		lbl_delta.modulate = GOLD_COL
		lbl_delta.text = "RACE LEADER"

	var sorted: Array = game.racers.duplicate()
	sorted.sort_custom(func(a, b) -> bool: return int(a["pos"]) < int(b["pos"]))
	var tw: String = ""
	for i in range(mini(5, sorted.size())):
		var r: Dictionary = sorted[i]
		var prefix: String = "▶ " if bool(r["is_player"]) else "  "
		tw += "%sP%02d  %s  %s\n" % [prefix, int(r["pos"]), String(r["code"]), ("YOU" if bool(r["is_player"]) else String(r["name"]))]
	if p_pos > 5:
		tw += "▶ P%02d  %s  YOU" % [p_pos, String(p["code"])]
	lbl_tower.text = tw

	lbl_speed.text = "%d" % int(round(game.get_speed_kmh()))
	lbl_gear.text = "%d" % game.get_gear()
	var rpm: float = game.get_rpm01()
	for i in range(rpm_leds.size()):
		var thr: float = 0.25 + (float(i) / float(rpm_leds.size())) * 0.72
		if rpm < thr:
			rpm_leds[i].color = Color(0.16, 0.18, 0.22)
		elif i < 5:
			rpm_leds[i].color = NEON_LIME
		elif i < 10:
			rpm_leds[i].color = RACE_RED
		else:
			rpm_leds[i].color = Color(0.75, 0.22, 1.0)

	if bool(p["drs"]):
		lbl_drs.text = "DRS OPEN"
		lbl_drs.modulate = NEON_LIME
	elif game.in_drs_zone:
		lbl_drs.text = "DRS ZONE"
		lbl_drs.modulate = GOLD_COL
	else:
		lbl_drs.text = "DRS —"
		lbl_drs.modulate = MUTED

	bar_ers.value = float(p["ers"]) * 100.0
	lbl_ers.text = "ERS %d%%" % int(round(float(p["ers"]) * 100.0))

	bar_tyre.value = float(p["tyre"]) * 100.0
	lbl_tyre.text = "%s  %d%%" % [GameData.tyre_short(int(p["compound"])), int(round(float(p["tyre"]) * 100.0))]

	var aero_pct: int = int(round((1.0 - float(p["damage"])) * 100.0))
	lbl_aero.text = "AERO %d%%" % aero_pct
	btn_pit.visible = game.can_pit_now

	var show_cd: bool = (game.phase == GameData.RacePhase.COUNTDOWN)
	gantry_box.visible = show_cd
	if show_cd:
		for i in range(5):
			gantry_discs[i].color = RACE_RED if i < game.lights_on else Color(0.15, 0.16, 0.20)

	var show_pop: bool = game.popup_t > 0.0 and game.popup_text != ""
	popup_box.visible = show_pop
	if show_pop:
		lbl_popup.text = game.popup_text

	lbl_combo.text = "SLIPSTREAM TOW!" if game.drafting else (("COMBO x%d  •  SCORE %d" % [game.combo, game.score]) if game.combo > 0 else "")
	lbl_brake_cue.visible = game.brake_hint and game.phase == GameData.RacePhase.RACING

	var is_tilt: bool = int(game.save.controls) == GameData.ControlScheme.TILT
	steer_container.visible = not is_tilt
	lbl_tilt_hint.visible = is_tilt

	if last_map_circuit != game.circuit_idx:
		last_map_circuit = game.circuit_idx
		minimap.set_track(game.spline)
	minimap.update_racers(game.racers)

# --- Clean StyleBox UI Builders ---
func _make_style(bg: Color, radius: int = 12, border: float = 1.5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(int(round(border)))
	sb.border_color = Color(1, 1, 1, 0.15)
	return sb

func _set_anchors(c: Control, x0: float, y0: float, x1: float, y1: float) -> void:
	c.anchor_left = x0; c.anchor_top = y0; c.anchor_right = x1; c.anchor_bottom = y1
	c.offset_left = 0; c.offset_top = 0; c.offset_right = 0; c.offset_bottom = 0

func _make_area(parent: Node, x0: float, y0: float, x1: float, y1: float) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_anchors(c, x0, y0, x1, y1)
	parent.add_child(c)
	return c

func _make_rect(parent: Node, x0: float, y0: float, x1: float, y1: float, col: Color) -> ColorRect:
	var cr := ColorRect.new()
	cr.color = col
	_set_anchors(cr, x0, y0, x1, y1)
	parent.add_child(cr)
	return cr

func _make_card(parent: Node, x0: float, y0: float, x1: float, y1: float, col: Color) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", _make_style(col))
	_set_anchors(p, x0, y0, x1, y1)
	parent.add_child(p)
	return p

func _make_card_container(parent: Node, x0: float, y0: float, x1: float, y1: float, col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _make_style(col))
	_set_anchors(p, x0, y0, x1, y1)
	parent.add_child(p)
	return p

func _make_label(parent: Node, txt: String, fsize: int, col: Color, x0: float, y0: float, x1: float, y1: float, align: HorizontalAlignment, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if not wrap else VERTICAL_ALIGNMENT_TOP
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_set_anchors(l, x0, y0, x1, y1)
	parent.add_child(l)
	return l

func _make_bar(parent: Node, x0: float, y0: float, x1: float, y1: float, fill_col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.min_value = 0.0
	pb.max_value = 100.0
	pb.value = 100.0
	pb.add_theme_stylebox_override("background", _make_style(Color(1, 1, 1, 0.10), 6, 0))
	pb.add_theme_stylebox_override("fill", _make_style(fill_col, 6, 0))
	_set_anchors(pb, x0, y0, x1, y1)
	parent.add_child(pb)
	return pb

func _make_btn(parent: Node, txt: String, fsize: int, x0: float, y0: float, x1: float, y1: float, bg: Color, fg: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.add_theme_font_size_override("font_size", fsize)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	var st: StyleBoxFlat = _make_style(bg, 10, 1.5)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", _make_style(bg.lightened(0.12), 10, 1.5))
	b.add_theme_stylebox_override("pressed", _make_style(bg.lightened(0.25), 10, 2.0))
	b.pressed.connect(cb)
	_set_anchors(b, x0, y0, x1, y1)
	parent.add_child(b)
	return b

func _make_touch_pad(parent: Node, txt: String, fsize: int, x0: float, y0: float, x1: float, y1: float, bg: Color, fg: Color) -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _make_style(bg, 16, 2.0))
	_set_anchors(p, x0, y0, x1, y1)
	parent.add_child(p)
	_make_label(p, txt, fsize, fg, 0, 0, 1, 1, HORIZONTAL_ALIGNMENT_CENTER)
	return p
