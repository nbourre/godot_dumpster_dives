extends Node

const SAVE_PATH := "user://slapshot_hare_scores.json"
const ROUNDS_2P := 3

enum GameMode {
	SOLO,
	VERSUS_2P,
}

enum BonusFactor {
	NONE,
	NORMAL,
	CHAOS,
}

var current_mode: GameMode = GameMode.SOLO
var bonus_factor: BonusFactor = BonusFactor.NORMAL
var impulse_mode: bool = false
var last_distance: float = 0.0

var best_scores: Dictionary = {
	"none": 0.0,
	"normal": 0.0,
	"chaos": 0.0,
	"normal_imp": 0.0,
	"chaos_imp": 0.0,
}

# 2-player match tracking
var current_player: int = 1
var current_round: int = 1
var p1_scores: Array[float] = []
var p2_scores: Array[float] = []


func _ready() -> void:
	load_scores()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		var mode := DisplayServer.window_get_mode()
		if mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func start_new_session(mode: GameMode) -> void:
	current_mode = mode
	current_player = 1
	current_round = 1
	p1_scores.clear()
	p2_scores.clear()


func cycle_bonus_factor(dir: int) -> void:
	var next_val := posmod(int(bonus_factor) + dir, 3)
	bonus_factor = next_val as BonusFactor


func bonuses_enabled() -> bool:
	return bonus_factor != BonusFactor.NONE


func is_impulse_active() -> bool:
	return impulse_mode and bonuses_enabled()


func toggle_impulse_mode() -> void:
	impulse_mode = not impulse_mode


func get_bonus_key(factor: BonusFactor = bonus_factor, use_impulse: bool = impulse_mode) -> String:
	match factor:
		BonusFactor.NONE:
			return "none"
		BonusFactor.CHAOS:
			return "chaos_imp" if use_impulse else "chaos"
		_:
			return "normal_imp" if use_impulse else "normal"


func get_bonus_label(factor: BonusFactor = bonus_factor, use_impulse: bool = impulse_mode) -> String:
	var base: String
	match factor:
		BonusFactor.NONE:
			return "AUCUN (PUR)"
		BonusFactor.CHAOS:
			base = "FOLIE (×2)"
		_:
			base = "NORMAL (×1)"
	return base + (" + IMPULSION" if use_impulse else "")


func get_bonus_config() -> Dictionary:
	match bonus_factor:
		BonusFactor.NONE:
			return {
				"max_hits": 0,
				"first_min_m": 9999.0,
				"first_max_m": 9999.0,
				"spacing_min_m": 9999.0,
				"spacing_max_m": 9999.0,
				"max_spawn_m": 0.0,
				"sasquatch_min_m": 9999.0,
				"sasquatch_max_m": 9999.0,
				"boost_mult": 0.0,
				"max_vx": 1350.0,
			}
		BonusFactor.CHAOS:
			return {
				"max_hits": 6,
				"first_min_m": 22.0,
				"first_max_m": 32.0,
				"spacing_min_m": 22.0,
				"spacing_max_m": 34.0,
				"max_spawn_m": 420.0,
				"sasquatch_min_m": 60.0,
				"sasquatch_max_m": 105.0,
				"boost_mult": 1.38,
				"max_vx": 1580.0,
			}
		_:
			return {
				"max_hits": 3,
				"first_min_m": 32.0,
				"first_max_m": 46.0,
				"spacing_min_m": 34.0,
				"spacing_max_m": 50.0,
				"max_spawn_m": 250.0,
				"sasquatch_min_m": 80.0,
				"sasquatch_max_m": 125.0,
				"boost_mult": 1.05,
				"max_vx": 1400.0,
			}


func get_best_for(factor: BonusFactor, use_impulse: bool = false) -> float:
	return float(best_scores.get(get_bonus_key(factor, use_impulse), 0.0))


func get_active_best() -> float:
	return get_best_for(bonus_factor, impulse_mode)


func record_throw(distance_m: float) -> bool:
	last_distance = distance_m
	var key := get_bonus_key()
	var prev := float(best_scores.get(key, 0.0))
	var is_new_record := distance_m > prev
	if is_new_record:
		best_scores[key] = distance_m

	if current_mode == GameMode.VERSUS_2P:
		if current_player == 1:
			p1_scores.append(distance_m)
		else:
			p2_scores.append(distance_m)

	if is_new_record:
		save_scores()
	return is_new_record


func advance_2p_turn() -> bool:
	if current_player == 1:
		current_player = 2
		return true
	current_player = 1
	current_round += 1
	return current_round <= ROUNDS_2P


func get_p1_best() -> float:
	var m := 0.0
	for s in p1_scores:
		m = maxf(m, s)
	return m


func get_p2_best() -> float:
	var m := 0.0
	for s in p2_scores:
		m = maxf(m, s)
	return m


func get_p1_total() -> float:
	var total := 0.0
	for s in p1_scores:
		total += s
	return total


func get_p2_total() -> float:
	var total := 0.0
	for s in p2_scores:
		total += s
	return total


func is_active_player_action_pressed(event: InputEvent) -> bool:
	if current_mode != GameMode.VERSUS_2P:
		return event.is_action_pressed("arcade_action")
	if current_player == 1:
		return event.is_action_pressed("p1_action")
	return event.is_action_pressed("p2_action")


func load_scores() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		if parsed.has("best_scores") and typeof(parsed["best_scores"]) == TYPE_DICTIONARY:
			var d: Dictionary = parsed["best_scores"]
			for k in best_scores.keys():
				best_scores[k] = float(d.get(k, 0.0))
		else:
			best_scores["none"] = float(parsed.get("best_pure", 0.0))
			best_scores["normal"] = float(parsed.get("best_arcade", 0.0))


func save_scores() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	var saved_dict: Dictionary = {}
	for k in best_scores.keys():
		saved_dict[k] = snappedf(float(best_scores.get(k, 0.0)), 0.1)
	var payload := {
		"best_scores": saved_dict
	}
	file.store_string(JSON.stringify(payload, "\t"))
