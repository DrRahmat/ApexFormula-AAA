extends RefCounted

# Modes, Phases, Compounds, Controls, Cameras, Quality
enum RaceMode { SPRINT = 0, GRAND_PRIX = 1, SURVIVAL = 2, TIME_TRIAL = 3, DAILY = 4 }
enum RacePhase { MENU = 0, COUNTDOWN = 1, RACING = 2, PIT_STOP = 3, FINISHED = 4, REPLAY = 5 }
enum TyreCompound { SOFT = 0, MEDIUM = 1, HARD = 2, WET = 3 }
enum ControlScheme { BUTTONS = 0, TILT = 1 }
enum CameraView { TCAM = 0, CHASE = 1, COCKPIT = 2, HELI = 3 }
enum QualityTier { LOW = 0, MEDIUM = 1, HIGH = 2, ULTRA = 3 }

const MODE_NAMES: Array = ["APEX SPRINT", "GRAND PRIX", "SURVIVAL", "TIME TRIAL", "DAILY SPRINT"]
const MODE_DESCS: Array = [
	"60 seconds. Start P12 — carve through the grid to P1.",
	"3 laps, 12 cars, tyre strategy, pit stops & championship points.",
	"Knockout elimination every 11s — survive to the finish!",
	"Hotlap against your saved ghost car. Chase the circuit record.",
	"Seeded daily circuit & weather challenge + streak rewards."
]
const DIFF_NAMES: Array = ["ROOKIE", "PRO", "ACE", "LEGEND"]
const CHAMP_POINTS: Array = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1, 0, 0]

const RIVAL_DRIVERS: Array = [
	{"name": "DUARTE", "code": "DUA"},
	{"name": "HALE", "code": "HAL"},
	{"name": "HEJSA", "code": "HEJ"},
	{"name": "SATO", "code": "SAT"},
	{"name": "VANCE", "code": "VAN"},
	{"name": "MORETTI", "code": "MOR"},
	{"name": "KOWALSKI", "code": "KOW"},
	{"name": "SILVA", "code": "SIL"},
	{"name": "LINDQVIST", "code": "LIN"},
	{"name": "ROSSI", "code": "ROS"},
	{"name": "CHEN", "code": "CHE"}
]

static func get_liveries() -> Array:
	return [
		{"id": "crimson_apex", "name": "Crimson Apex", "code": "APX", "sponsor": "APEX", "num": 1,
			"pri": Color(0.86, 0.08, 0.12), "sec": Color(0.10, 0.10, 0.13), "acc": Color(1.0, 0.84, 0.14),
			"met": 0.55, "rough": 0.10, "cost": 0, "hint": "Starter Works Team"},
		{"id": "silver_arrow", "name": "Silver Arrow", "code": "SLV", "sponsor": "AERO", "num": 44,
			"pri": Color(0.76, 0.80, 0.85), "sec": Color(0.08, 0.10, 0.12), "acc": Color(0.02, 0.88, 0.78),
			"met": 0.86, "rough": 0.07, "cost": 450, "hint": "450 CR"},
		{"id": "papaya_rush", "name": "Papaya Rush", "code": "PAP", "sponsor": "VELO", "num": 4,
			"pri": Color(0.98, 0.44, 0.04), "sec": Color(0.09, 0.10, 0.14), "acc": Color(0.18, 0.72, 1.0),
			"met": 0.45, "rough": 0.12, "cost": 750, "hint": "750 CR"},
		{"id": "cobalt_bull", "name": "Cobalt Bull", "code": "CBL", "sponsor": "VOLT", "num": 33,
			"pri": Color(0.07, 0.13, 0.34), "sec": Color(0.92, 0.12, 0.20), "acc": Color(1.0, 0.82, 0.08),
			"met": 0.56, "rough": 0.14, "cost": 1000, "hint": "1,000 CR"},
		{"id": "emerald_gt", "name": "Emerald British", "code": "EMR", "sponsor": "ASTRA", "num": 14,
			"pri": Color(0.03, 0.34, 0.26), "sec": Color(0.06, 0.10, 0.10), "acc": Color(0.78, 0.96, 0.14),
			"met": 0.74, "rough": 0.08, "cost": 1400, "hint": "1,400 CR"},
		{"id": "sakura_white", "name": "Sakura Works", "code": "SKR", "sponsor": "KAZE", "num": 22,
			"pri": Color(0.94, 0.95, 0.97), "sec": Color(0.88, 0.12, 0.24), "acc": Color(1.0, 0.48, 0.68),
			"met": 0.32, "rough": 0.08, "cost": 1800, "hint": "1,800 CR"},
		{"id": "carbon_ghost", "name": "Carbon Ghost", "code": "CRB", "sponsor": "ZERO", "num": 7,
			"pri": Color(0.11, 0.12, 0.15), "sec": Color(0.05, 0.05, 0.07), "acc": Color(0.62, 0.94, 0.06),
			"met": 0.42, "rough": 0.18, "cost": 2200, "hint": "2,200 CR or 15 Podiums"},
		{"id": "solaris_gt", "name": "Solaris Hyper", "code": "SOL", "sponsor": "HELIOS", "num": 16,
			"pri": Color(0.96, 0.72, 0.08), "sec": Color(0.14, 0.08, 0.24), "acc": Color(1.0, 0.28, 0.16),
			"met": 0.78, "rough": 0.08, "cost": 2800, "hint": "2,800 CR"},
		{"id": "neon_night", "name": "Neon Night", "code": "NEO", "sponsor": "CYBER", "num": 88,
			"pri": Color(0.07, 0.08, 0.18), "sec": Color(0.94, 0.12, 0.68), "acc": Color(0.10, 0.94, 1.0),
			"met": 0.68, "rough": 0.06, "cost": 3200, "hint": "3,200 CR or 3-Day Streak"},
		{"id": "champion_gold", "name": "Champion Gold", "code": "CHP", "sponsor": "APEX", "num": 99,
			"pri": Color(0.92, 0.74, 0.24), "sec": Color(0.08, 0.08, 0.10), "acc": Color(1.0, 0.96, 0.76),
			"met": 0.92, "rough": 0.05, "cost": 4500, "hint": "4,500 CR or 10 Wins"}
	]

static func get_circuits() -> Array:
	return [
		{
			"name": "Harbour GP", "loc": "MONTE CARLO BAY", "theme": "harbour",
			"tagline": "Tight marina chicanes & high-speed waterfront sweep.",
			"half_width": 9.5, "night": false, "sun_elev": 42.0, "sun_azim": 138.0, "sun_energy": 1.35,
			"sun_col": Color(1.0, 0.96, 0.88), "sky_top": Color(0.08, 0.30, 0.68), "sky_hor": Color(0.62, 0.82, 0.96),
			"ground": Color(0.08, 0.32, 0.48), "accent": Color(0.05, 0.78, 0.96),
			"points": PackedVector3Array([
				Vector3(0, 0.0, 0), Vector3(0, 0.0, 160), Vector3(55, 3.5, 275), Vector3(175, 7.0, 310),
				Vector3(265, 5.5, 235), Vector3(235, 2.0, 125), Vector3(320, 0.5, 30), Vector3(310, 0.0, -110),
				Vector3(185, 0.0, -165), Vector3(70, 0.0, -135)
			]),
			"banks": PackedFloat32Array([0, 0, 4, 5, 6, -4, 4, 5, 3, 2]),
			"drs": [Vector2(0.02, 0.14), Vector2(0.72, 0.86)]
		},
		{
			"name": "Desert GP", "loc": "SAKHIR DUNES", "theme": "desert",
			"tagline": "Blistering straights & heavy braking hairpins.",
			"half_width": 10.5, "night": false, "sun_elev": 34.0, "sun_azim": 225.0, "sun_energy": 1.50,
			"sun_col": Color(1.0, 0.90, 0.72), "sky_top": Color(0.16, 0.38, 0.72), "sky_hor": Color(0.92, 0.78, 0.56),
			"ground": Color(0.76, 0.58, 0.36), "accent": Color(0.98, 0.62, 0.12),
			"points": PackedVector3Array([
				Vector3(0, 0.0, 0), Vector3(0, 0.5, 210), Vector3(85, 2.0, 355), Vector3(245, 4.5, 360),
				Vector3(355, 2.5, 250), Vector3(280, 1.0, 130), Vector3(370, 3.0, -15), Vector3(295, 1.5, -175),
				Vector3(135, 0.0, -205), Vector3(15, 0.0, -130)
			]),
			"banks": PackedFloat32Array([0, 0, 6, 5, 7, -5, 6, 5, 4, 0]),
			"drs": [Vector2(0.01, 0.16), Vector2(0.48, 0.62), Vector2(0.78, 0.91)]
		},
		{
			"name": "Sunset GP", "loc": "SOLARIS COAST", "theme": "sunset",
			"tagline": "Golden-hour sweepers & relentless aero corners.",
			"half_width": 10.0, "night": false, "sun_elev": 15.0, "sun_azim": 258.0, "sun_energy": 1.45,
			"sun_col": Color(1.0, 0.62, 0.30), "sky_top": Color(0.16, 0.14, 0.36), "sky_hor": Color(0.98, 0.48, 0.24),
			"ground": Color(0.22, 0.32, 0.17), "accent": Color(1.0, 0.36, 0.22),
			"points": PackedVector3Array([
				Vector3(0, 0.0, 0), Vector3(0, 1.0, 185), Vector3(-75, 4.0, 320), Vector3(65, 6.5, 415),
				Vector3(235, 3.5, 365), Vector3(295, 1.0, 210), Vector3(195, 2.5, 90), Vector3(285, 1.5, -75),
				Vector3(165, 0.0, -195), Vector3(25, 0.0, -135)
			]),
			"banks": PackedFloat32Array([0, 0, -6, 7, 6, 5, -5, 6, 5, 2]),
			"drs": [Vector2(0.02, 0.15), Vector2(0.68, 0.84)]
		},
		{
			"name": "Night GP", "loc": "NEON BAY CITY", "theme": "night",
			"tagline": "Neon city floodlights. Brake later.",
			"half_width": 9.5, "night": true, "sun_elev": 28.0, "sun_azim": 45.0, "sun_energy": 0.55,
			"sun_col": Color(0.62, 0.78, 1.0), "sky_top": Color(0.02, 0.03, 0.08), "sky_hor": Color(0.08, 0.11, 0.24),
			"ground": Color(0.09, 0.10, 0.14), "accent": Color(0.18, 0.92, 1.0),
			"points": PackedVector3Array([
				Vector3(0, 0.0, 0), Vector3(0, 0.0, 200), Vector3(95, 0.0, 310), Vector3(245, 0.0, 305),
				Vector3(315, 0.0, 195), Vector3(220, 0.0, 105), Vector3(295, 0.0, -35), Vector3(215, 0.0, -165),
				Vector3(85, 0.0, -175), Vector3(10, 0.0, -110)
			]),
			"banks": PackedFloat32Array([0, 0, 4, 4, 5, -4, 4, 5, 3, 0]),
			"drs": [Vector2(0.02, 0.17), Vector2(0.24, 0.36), Vector2(0.75, 0.89)]
		},
		{
			"name": "Alpine Ridge GP", "loc": "STELVIO PASS", "theme": "alpine",
			"tagline": "Eau-Rouge climbs, blind crests & mountain blasts.",
			"half_width": 10.5, "night": false, "sun_elev": 48.0, "sun_azim": 165.0, "sun_energy": 1.40,
			"sun_col": Color(0.98, 0.98, 1.0), "sky_top": Color(0.06, 0.22, 0.56), "sky_hor": Color(0.68, 0.82, 0.95),
			"ground": Color(0.18, 0.36, 0.20), "accent": Color(0.62, 0.94, 0.08),
			"points": PackedVector3Array([
				Vector3(0, 0.0, 0), Vector3(0, 4.0, 220), Vector3(70, 15.0, 360), Vector3(230, 18.0, 410),
				Vector3(365, 11.0, 300), Vector3(340, 5.0, 130), Vector3(245, 7.5, 15), Vector3(305, 3.0, -135),
				Vector3(165, 1.0, -210), Vector3(20, 0.0, -130)
			]),
			"banks": PackedFloat32Array([0, 3, 8, 7, 8, 5, -6, 6, 5, 0]),
			"drs": [Vector2(0.03, 0.17), Vector2(0.42, 0.55)]
		},
		{
			"name": "Sakura GP", "loc": "MIE CIRCUIT", "theme": "sakura",
			"tagline": "Rhythmic esses, high-G spoon curve & flat-out finale.",
			"half_width": 10.0, "night": false, "sun_elev": 36.0, "sun_azim": 110.0, "sun_energy": 1.38,
			"sun_col": Color(1.0, 0.92, 0.90), "sky_top": Color(0.14, 0.34, 0.68), "sky_hor": Color(0.95, 0.80, 0.84),
			"ground": Color(0.20, 0.38, 0.22), "accent": Color(1.0, 0.42, 0.68),
			"points": PackedVector3Array([
				Vector3(0, 0.0, 0), Vector3(0, 0.5, 195), Vector3(80, 3.0, 290), Vector3(155, 4.5, 225),
				Vector3(250, 6.0, 305), Vector3(365, 4.0, 230), Vector3(330, 1.5, 75), Vector3(255, 0.5, -95),
				Vector3(130, 0.0, -185), Vector3(15, 0.0, -125)
			]),
			"banks": PackedFloat32Array([0, 0, 6, -6, 7, 8, 5, 6, 4, 0]),
			"drs": [Vector2(0.02, 0.16), Vector2(0.76, 0.92)]
		}
	]

static func tyre_color(c: int) -> Color:
	match c:
		TyreCompound.SOFT: return Color(0.95, 0.16, 0.18)
		TyreCompound.MEDIUM: return Color(0.98, 0.80, 0.12)
		TyreCompound.HARD: return Color(0.92, 0.94, 0.96)
		TyreCompound.WET: return Color(0.14, 0.65, 0.98)
	return Color.WHITE

static func tyre_name(c: int) -> String:
	match c:
		TyreCompound.SOFT: return "SOFT"
		TyreCompound.MEDIUM: return "MEDIUM"
		TyreCompound.HARD: return "HARD"
		TyreCompound.WET: return "FULL WET"
	return "SOFT"

static func tyre_short(c: int) -> String:
	match c:
		TyreCompound.SOFT: return "S"
		TyreCompound.MEDIUM: return "M"
		TyreCompound.HARD: return "H"
		TyreCompound.WET: return "W"
	return "S"

static func tyre_grip(c: int, rain: bool) -> float:
	if rain:
		match c:
			TyreCompound.WET: return 1.05
			TyreCompound.SOFT: return 0.78
			TyreCompound.MEDIUM: return 0.74
			_: return 0.70
	match c:
		TyreCompound.SOFT: return 1.07
		TyreCompound.MEDIUM: return 1.00
		TyreCompound.HARD: return 0.94
		TyreCompound.WET: return 0.84
	return 1.0

static func tyre_wear_rate(c: int) -> float:
	match c:
		TyreCompound.SOFT: return 1.45
		TyreCompound.MEDIUM: return 1.00
		TyreCompound.HARD: return 0.65
		TyreCompound.WET: return 0.85
	return 1.0

static func format_time(sec: float) -> String:
	if sec <= 0.0 or is_nan(sec):
		return "--:--.---"
	var mins: int = int(floor(sec / 60.0))
	var rem: float = sec - float(mins) * 60.0
	var whole: int = int(floor(rem))
	var ms: int = int(round((rem - float(whole)) * 1000.0))
	if ms >= 1000:
		ms = 999
	return "%d:%02d.%03d" % [mins, whole, ms]
