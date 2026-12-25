extends RefCounted

const GameData = preload("res://scripts/game_data.gd")
const SAVE_PATH: String = "user://apex_formula_v2.cfg"

var cfg := ConfigFile.new()

var coins: int = 350
var xp: int = 0
var selected_livery: int = 0
var selected_compound: int = 0
var wins: int = 0
var podiums: int = 0
var races: int = 0
var champ_pts: int = 0
var best_combo: int = 0
var photo_finishes: int = 0
var daily_streak: int = 0
var best_streak: int = 0
var daily_done_day: int = 0
var last_login_day: int = 0

var sound_on: bool = true
var haptics_on: bool = true
var auto_accel: bool = false
var controls: int = 0 # 0 = BUTTONS, 1 = TILT
var quality: int = 2  # 2 = HIGH

func load_save() -> void:
	if cfg.load(SAVE_PATH) != OK:
		save_now()
		return
	coins = int(cfg.get_value("career", "coins", 350))
	xp = int(cfg.get_value("career", "xp", 0))
	selected_livery = int(cfg.get_value("career", "selected_livery", 0))
	selected_compound = int(cfg.get_value("career", "selected_compound", 0))
	wins = int(cfg.get_value("career", "wins", 0))
	podiums = int(cfg.get_value("career", "podiums", 0))
	races = int(cfg.get_value("career", "races", 0))
	champ_pts = int(cfg.get_value("career", "champ_pts", 0))
	best_combo = int(cfg.get_value("career", "best_combo", 0))
	photo_finishes = int(cfg.get_value("career", "photo_finishes", 0))
	daily_streak = int(cfg.get_value("daily", "daily_streak", 0))
	best_streak = int(cfg.get_value("daily", "best_streak", 0))
	daily_done_day = int(cfg.get_value("daily", "daily_done_day", 0))
	last_login_day = int(cfg.get_value("daily", "last_login_day", 0))

	sound_on = bool(cfg.get_value("settings", "sound_on", true))
	haptics_on = bool(cfg.get_value("settings", "haptics_on", true))
	auto_accel = bool(cfg.get_value("settings", "auto_accel", false))
	controls = int(cfg.get_value("settings", "controls", 0))
	quality = int(cfg.get_value("settings", "quality", 2))

func save_now() -> void:
	cfg.set_value("career", "coins", coins)
	cfg.set_value("career", "xp", xp)
	cfg.set_value("career", "selected_livery", selected_livery)
	cfg.set_value("career", "selected_compound", selected_compound)
	cfg.set_value("career", "wins", wins)
	cfg.set_value("career", "podiums", podiums)
	cfg.set_value("career", "races", races)
	cfg.set_value("career", "champ_pts", champ_pts)
	cfg.set_value("career", "best_combo", best_combo)
	cfg.set_value("career", "photo_finishes", photo_finishes)
	cfg.set_value("daily", "daily_streak", daily_streak)
	cfg.set_value("daily", "best_streak", best_streak)
	cfg.set_value("daily", "daily_done_day", daily_done_day)
	cfg.set_value("daily", "last_login_day", last_login_day)

	cfg.set_value("settings", "sound_on", sound_on)
	cfg.set_value("settings", "haptics_on", haptics_on)
	cfg.set_value("settings", "auto_accel", auto_accel)
	cfg.set_value("settings", "controls", controls)
	cfg.set_value("settings", "quality", quality)
	cfg.save(SAVE_PATH)

func get_level() -> int:
	return 1 + int(xp / 500)

func get_level_progress() -> float:
	return float(xp % 500) / 500.0

func add_xp(delta: int) -> bool:
	var old_l: int = get_level()
	xp += maxi(0, delta)
	return get_level() > old_l

func today_key() -> int:
	var d: Dictionary = Time.get_date_dict_from_system(true)
	return int(d["year"]) * 10000 + int(d["month"]) * 100 + int(d["day"])

func claim_login_bonus() -> int:
	var tk: int = today_key()
	if last_login_day == tk:
		return 0
	last_login_day = tk
	var bonus: int = 120 + mini(daily_streak, 7) * 30
	coins += bonus
	save_now()
	return bonus

func is_daily_done() -> bool:
	return daily_done_day == today_key()

func mark_daily_done() -> void:
	var tk: int = today_key()
	if daily_done_day == tk:
		return
	daily_streak += 1
	best_streak = maxi(best_streak, daily_streak)
	daily_done_day = tk

func is_livery_unlocked(idx: int) -> bool:
	var livs: Array = GameData.get_liveries()
	if idx <= 0 or idx >= livs.size():
		return idx == 0
	if bool(cfg.get_value("liveries", "unl_%d" % idx, false)):
		return true
	var lid: String = String(livs[idx]["id"])
	if lid == "carbon_ghost" and podiums >= 15:
		return true
	if lid == "neon_night" and best_streak >= 3:
		return true
	if lid == "champion_gold" and wins >= 10:
		return true
	return false

func try_buy_livery(idx: int) -> bool:
	var livs: Array = GameData.get_liveries()
	if idx < 0 or idx >= livs.size():
		return false
	if is_livery_unlocked(idx):
		selected_livery = idx
		save_now()
		return true
	var cost: int = int(livs[idx]["cost"])
	if coins < cost:
		return false
	coins -= cost
	cfg.set_value("liveries", "unl_%d" % idx, true)
	selected_livery = idx
	save_now()
	return true

func get_best_lap(circuit_idx: int) -> float:
	return float(cfg.get_value("laps", "best_%d" % circuit_idx, 0.0))

func record_best_lap(circuit_idx: int, sec: float) -> bool:
	if sec <= 6.0:
		return false
	var prev: float = get_best_lap(circuit_idx)
	if prev <= 0.0 or sec < prev:
		cfg.set_value("laps", "best_%d" % circuit_idx, sec)
		save_now()
		return true
	return false

func save_ghost(circuit_idx: int, samples: PackedVector2Array) -> void:
	cfg.set_value("ghosts", "g_%d" % circuit_idx, samples)
	save_now()

func load_ghost(circuit_idx: int) -> PackedVector2Array:
	var v: Variant = cfg.get_value("ghosts", "g_%d" % circuit_idx, PackedVector2Array())
	if v is PackedVector2Array:
		return v
	return PackedVector2Array()

func get_daily_missions() -> Array:
	_ensure_mission_day()
	var defs: Array = [
		{"title": "Finish in the top 3", "target": 1, "reward": 150},
		{"title": "Hit a near-miss combo x3", "target": 3, "reward": 180},
		{"title": "Complete the Daily Sprint", "target": 1, "reward": 220}
	]
	var out: Array = []
	for i in range(3):
		var prog: int = int(cfg.get_value("missions", "p_%d" % i, 0))
		var clm: bool = bool(cfg.get_value("missions", "c_%d" % i, false))
		out.append({
			"title": defs[i]["title"],
			"target": defs[i]["target"],
			"reward": defs[i]["reward"],
			"progress": prog,
			"complete": prog >= int(defs[i]["target"]),
			"claimed": clm
		})
	return out

func report_missions_and_achievements(start_pos: int, finish_pos: int, max_combo: int, mode: int, photo_win: bool) -> Array:
	_ensure_mission_day()
	var feed: Array = []
	if finish_pos <= 3:
		_adv_mission(0, 1, 1, "Finish in the top 3", 150, feed)
	if max_combo >= 3:
		_adv_mission(1, max_combo, 3, "Hit a near-miss combo x3", 180, feed)
	if mode == GameData.RaceMode.DAILY:
		_adv_mission(2, 1, 1, "Complete the Daily Sprint", 220, feed)

	_chk_ach("first_win", "First Victory", wins >= 1, 250, feed)
	_chk_ach("podium_10", "10 Podiums", podiums >= 10, 450, feed)
	_chk_ach("wins_10", "10 Wins — Champion Gold Unlocked", wins >= 10, 750, feed)
	_chk_ach("races_25", "25 Races Veteran", races >= 25, 500, feed)
	_chk_ach("combo_5", "Near-Miss Combo x5", max_combo >= 5 or best_combo >= 5, 300, feed)
	_chk_ach("charge_8", "Gain 8 Places in One Race", (start_pos - finish_pos) >= 8, 350, feed)
	_chk_ach("photo_win", "Photo Finish Winner", photo_win or photo_finishes >= 1, 400, feed)
	_chk_ach("streak_3", "3-Day Streak — Neon Night Unlocked", best_streak >= 3, 500, feed)
	save_now()
	return feed

func _adv_mission(slot: int, val: int, target: int, title: String, reward: int, feed: Array) -> void:
	if bool(cfg.get_value("missions", "c_%d" % slot, false)):
		return
	var cur: int = maxi(int(cfg.get_value("missions", "p_%d" % slot, 0)), val)
	cfg.set_value("missions", "p_%d" % slot, cur)
	if cur >= target:
		cfg.set_value("missions", "c_%d" % slot, true)
		coins += reward
		feed.append("%s (+%d CR)" % [title, reward])

func _chk_ach(id: String, title: String, met: bool, reward: int, feed: Array) -> void:
	if not met or bool(cfg.get_value("ach", id, false)):
		return
	cfg.set_value("ach", id, true)
	coins += reward
	feed.append("ACHIEVEMENT: %s (+%d CR)" % [title, reward])

func _ensure_mission_day() -> void:
	var tk: int = today_key()
	if int(cfg.get_value("missions", "day", 0)) != tk:
		cfg.set_value("missions", "day", tk)
		for i in range(3):
			cfg.set_value("missions", "p_%d" % i, 0)
			cfg.set_value("missions", "c_%d" % i, false)

func pulse_haptic(ms: int) -> void:
	if haptics_on:
		Input.vibrate_handheld(ms)
