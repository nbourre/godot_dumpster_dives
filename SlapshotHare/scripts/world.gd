extends Node2D

const MENU_SCENE_PATH := "res://scenes/main.tscn"
const BonusItemScript := preload("res://scripts/bonus_item.gd")

const GROUND_Y: float = 580.0
const START_X: float = 340.0
const PIXELS_PER_METER: float = 26.0
const PERCH_POS := Vector2(340.0, 108.0)
const MOOSE_POS := Vector2(236.0, 494.0)
const SWEET_Y: float = 505.0
const FALL_GRAVITY: float = 840.0
const FLIGHT_GRAVITY: float = 900.0

enum Phase {
	READY,
	FALLING,
	FLIGHT,
	SLIDING,
	RESULT,
	MATCH_OVER,
}

@onready var camera: Camera2D = $Camera2D
@onready var world_draw: Node2D = $WorldDraw
@onready var moose_sprite: Sprite2D = $MooseSprite
@onready var hare_sprite: Sprite2D = $HareSprite
@onready var bonus_container: Node2D = $BonusContainer
@onready var bg_a: Sprite2D = $BgLayer/BgA
@onready var bg_b: Sprite2D = $BgLayer/BgB

# HUD Nodes
@onready var mode_label: Label = $HudLayer/TopLeft/ModeLabel
@onready var record_label: Label = $HudLayer/TopLeft/RecordLabel
@onready var distance_label: Label = $HudLayer/TopRight/DistanceLabel
@onready var speed_label: Label = $HudLayer/TopRight/SpeedLabel
@onready var prompt_label: Label = $HudLayer/PromptLabel
@onready var popup_label: Label = $HudLayer/PopupLabel
@onready var altitude_label: Label = $HudLayer/AltitudeLabel
@onready var result_panel: PanelContainer = $HudLayer/ResultPanel
@onready var result_title: Label = $HudLayer/ResultPanel/Margin/VBox/ResultTitle
@onready var result_body: Label = $HudLayer/ResultPanel/Margin/VBox/ResultBody
@onready var result_hint: Label = $HudLayer/ResultPanel/Margin/VBox/ResultHint

# Audio
@onready var sfx_jump: AudioStreamPlayer = $Audio/SfxJump
@onready var sfx_slapshot: AudioStreamPlayer = $Audio/SfxSlapshot
@onready var sfx_bounce: AudioStreamPlayer = $Audio/SfxBounce
@onready var sfx_faceplant: AudioStreamPlayer = $Audio/SfxFaceplant
@onready var sfx_beaver: AudioStreamPlayer = $Audio/SfxBeaver
@onready var sfx_goose: AudioStreamPlayer = $Audio/SfxGoose
@onready var sfx_syrup: AudioStreamPlayer = $Audio/SfxSyrup
@onready var sfx_sasquatch: AudioStreamPlayer = $Audio/SfxSasquatch
@onready var sfx_record: AudioStreamPlayer = $Audio/SfxRecord

var _tex_beaver: Texture2D = preload("res://assets/sprites/beaver.png")
var _tex_goose: Texture2D = preload("res://assets/sprites/goose.png")
var _tex_syrup: Texture2D = preload("res://assets/sprites/syrup.png")
var _tex_sasquatch: Texture2D = preload("res://assets/sprites/sasquatch.png")

var _phase: Phase = Phase.READY
var _hare_vel: Vector2 = Vector2.ZERO
var _swing_attempted: bool = false
var _swing_timer: float = 0.0
var _popup_timer: float = 0.0
var _shake_amount: float = 0.0
var _next_spawn_x: float = 0.0
var _next_sasquatch_x: float = 0.0
var _bonus_hits: int = 0
var _impulse_cooldown: float = 0.0
var _distance_m: float = 0.0
var _trail_points: PackedVector2Array = PackedVector2Array()
var _trail_accum: float = 0.0
var _idle_time: float = 0.0


func _ready() -> void:
	_reset_round()


func _reset_round() -> void:
	_phase = Phase.READY
	_hare_vel = Vector2.ZERO
	_swing_attempted = false
	_swing_timer = 0.0
	_popup_timer = 0.0
	_shake_amount = 0.0
	_distance_m = 0.0
	_trail_points.clear()
	_trail_accum = 0.0

	for child in bonus_container.get_children():
		child.queue_free()

	var bcfg := GameState.get_bonus_config()
	_bonus_hits = 0
	_impulse_cooldown = 0.0
	if GameState.bonuses_enabled():
		# Only the first bonus is visible on screen at start, at a random reachable height
		var first_x := randf_range(760.0, 980.0)
		var first_y := randf_range(140.0, 485.0)
		var first_type := BonusItemScript.BonusType.GOOSE if randf() < 0.5 else BonusItemScript.BonusType.SYRUP
		var first_tex := _tex_goose if first_type == BonusItemScript.BonusType.GOOSE else _tex_syrup
		_spawn_bonus(first_type, Vector2(first_x, first_y), first_tex, 0.0)

		var spacing := randf_range(float(bcfg["spacing_min_m"]), float(bcfg["spacing_max_m"])) * PIXELS_PER_METER
		_next_spawn_x = maxf(1580.0, first_x + spacing)
		_next_sasquatch_x = START_X + randf_range(float(bcfg["sasquatch_min_m"]), float(bcfg["sasquatch_max_m"])) * PIXELS_PER_METER
	else:
		_next_spawn_x = 999999.0
		_next_sasquatch_x = 999999.0

	moose_sprite.position = MOOSE_POS
	moose_sprite.frame = 0
	hare_sprite.position = PERCH_POS
	hare_sprite.rotation = 0.0
	hare_sprite.scale = Vector2(0.46, 0.46)
	hare_sprite.frame = 0

	camera.position = Vector2(640.0, 360.0)
	camera.zoom = Vector2.ONE
	camera.offset = Vector2.ZERO

	world_draw.cam_x = camera.position.x
	world_draw.cam_zoom = 1.0
	world_draw.record_meters = GameState.get_active_best()
	world_draw.show_hit_bracket = false
	world_draw.trail_points = _trail_points

	result_panel.visible = false
	popup_label.visible = false
	altitude_label.visible = false
	prompt_label.visible = true
	_update_hud_headers()
	_update_prompt_text()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("arcade_back"):
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file(MENU_SCENE_PATH)
		return

	if not GameState.is_active_player_action_pressed(event):
		return

	get_viewport().set_input_as_handled()

	match _phase:
		Phase.READY:
			_start_fall()
		Phase.FALLING:
			if not _swing_attempted:
				_attempt_slapshot()
		Phase.FLIGHT, Phase.SLIDING:
			if GameState.is_impulse_active():
				_attempt_bonus_impulse()
		Phase.RESULT:
			if GameState.current_mode == GameState.GameMode.VERSUS_2P:
				if GameState.advance_2p_turn():
					_reset_round()
				else:
					_show_2p_match_over()
			else:
				_reset_round()
		Phase.MATCH_OVER:
			GameState.start_new_session(GameState.GameMode.VERSUS_2P)
			_reset_round()


func _start_fall() -> void:
	_phase = Phase.FALLING
	_hare_vel = Vector2(0.0, 40.0)
	hare_sprite.frame = 1
	moose_sprite.frame = 1  # Moose winds up stick!
	world_draw.show_hit_bracket = true
	prompt_label.text = _action_hint_prefix() + "FRAPPER AU BON MOMENT !"
	_play(sfx_jump)


func _attempt_slapshot() -> void:
	_swing_attempted = true
	moose_sprite.frame = 2  # Swing!
	_swing_timer = 0.1
	_play(sfx_slapshot)

	var hy := hare_sprite.position.y
	if hy < 385.0 or hy > 575.0:
		_show_popup("TROP TÔT !" if hy < 385.0 else "RATÉ !", Color(1.0, 0.42, 0.35), 1.1)
		return

	# Timing determines angle & speed
	var delta_norm := clampf((hy - SWEET_Y) / 100.0, -1.0, 1.0)
	var accuracy := 1.0 - absf(delta_norm)

	# Sweet spot = ~40 deg; early = up to 72 deg; late = down to 16 deg
	var launch_deg := 40.0 - delta_norm * 26.0
	launch_deg = clampf(launch_deg, 15.0, 72.0)
	var launch_rad := deg_to_rad(-launch_deg)

	var launch_speed := 780.0 + 680.0 * pow(accuracy, 1.3)
	_hare_vel = Vector2(cos(launch_rad), sin(launch_rad)) * launch_speed

	_phase = Phase.FLIGHT
	world_draw.show_hit_bracket = false
	prompt_label.visible = false
	hare_sprite.frame = 2
	_shake_amount = 6.0 + accuracy * 12.0

	if accuracy >= 0.88:
		_show_popup("SLAPSHOT PARFAIT !", Color(1.0, 0.92, 0.25), 1.3)
	elif accuracy >= 0.62:
		_show_popup("SOLIDE LANCER !", Color(0.45, 0.98, 0.72), 1.1)
	elif accuracy >= 0.35:
		_show_popup("PAS PIRE !", Color(0.95, 0.98, 1.0), 1.0)
	else:
		_show_popup("BOF...", Color(1.0, 0.72, 0.35), 0.9)


func _physics_process(delta: float) -> void:
	_idle_time += delta

	if _impulse_cooldown > 0.0:
		_impulse_cooldown -= delta

	if _swing_timer > 0.0:
		_swing_timer -= delta
		if _swing_timer <= 0.0:
			moose_sprite.frame = 3  # Follow-through

	if _popup_timer > 0.0:
		_popup_timer -= delta
		if _popup_timer <= 0.0:
			popup_label.visible = false

	match _phase:
		Phase.READY:
			hare_sprite.position.y = PERCH_POS.y + sin(_idle_time * 4.5) * 4.0
		Phase.FALLING:
			_step_falling(delta)
		Phase.FLIGHT:
			_step_flight(delta)
		Phase.SLIDING:
			_step_sliding(delta)

	_update_camera_and_bg(delta)
	_update_live_hud()


func _step_falling(delta: float) -> void:
	_hare_vel.y += FALL_GRAVITY * delta
	hare_sprite.position.y += _hare_vel.y * delta

	if hare_sprite.position.y >= GROUND_Y - 26.0:
		hare_sprite.position.y = GROUND_Y - 26.0
		world_draw.show_hit_bracket = false
		_finish_with_faceplant()


func _step_flight(delta: float) -> void:
	_hare_vel.y += FLIGHT_GRAVITY * delta
	_hare_vel.x *= maxf(0.0, 1.0 - 0.10 * delta)
	hare_sprite.position += _hare_vel * delta

	# Rotate hare along velocity vector
	hare_sprite.rotation = clampf(_hare_vel.angle(), -0.95, 1.15)

	# Trail update
	_trail_accum += delta
	if _trail_accum >= 0.02:
		_trail_accum = 0.0
		_trail_points.append(hare_sprite.position)
		if _trail_points.size() > 22:
			_trail_points.remove_at(0)
		world_draw.trail_points = _trail_points

	# Bonuses (capped per run by selected BonusFactor)
	var bcfg := GameState.get_bonus_config()
	if GameState.bonuses_enabled() and _bonus_hits < int(bcfg["max_hits"]):
		if hare_sprite.position.x > 740.0:
			_spawn_bonuses_ahead(bcfg)
		if GameState.is_impulse_active():
			_update_bonus_timing_rings()
		_check_bonus_collisions()

	# Ground check (only when moving downward)
	if _hare_vel.y > 0.0 and hare_sprite.position.y >= GROUND_Y - 24.0:
		hare_sprite.position.y = GROUND_Y - 24.0
		var impact_ratio := _hare_vel.y / maxf(_hare_vel.x, 1.0)
		if (impact_ratio > 1.38 and _hare_vel.y > 460.0) or _hare_vel.x < 160.0:
			_finish_with_faceplant()
		else:
			# Snow bounce / skip!
			_hare_vel.y = -_hare_vel.y * 0.50
			_hare_vel.x *= 0.74
			world_draw.add_snow_burst(Vector2(hare_sprite.position.x, GROUND_Y), 10, 0.9)
			_play(sfx_bounce)
			if absf(_hare_vel.y) < 195.0:
				_phase = Phase.SLIDING
				_hare_vel.y = 0.0
				hare_sprite.frame = 4
				hare_sprite.rotation = 0.0
				hare_sprite.position.y = GROUND_Y - 50.0


func _step_sliding(delta: float) -> void:
	_hare_vel.x = maxf(0.0, _hare_vel.x - 300.0 * delta)
	hare_sprite.position.x += _hare_vel.x * delta
	hare_sprite.position.y = GROUND_Y - 50.0
	hare_sprite.frame = 4
	hare_sprite.rotation = lerpf(hare_sprite.rotation, 0.0, 14.0 * delta)

	if randf() < 0.55:
		world_draw.add_snow_burst(Vector2(hare_sprite.position.x - 24.0, GROUND_Y), 2, 0.45)

	var bcfg := GameState.get_bonus_config()
	if GameState.bonuses_enabled() and _bonus_hits < int(bcfg["max_hits"]):
		if GameState.is_impulse_active():
			_update_bonus_timing_rings()
		_check_bonus_collisions()

	if _hare_vel.x <= 8.0:
		_hare_vel = Vector2.ZERO
		_trail_points.clear()
		world_draw.trail_points = _trail_points
		_finish_run()


func _finish_with_faceplant() -> void:
	_hare_vel = Vector2.ZERO
	hare_sprite.frame = 3  # Hind feet & fluffy tail sticking up!
	hare_sprite.rotation = 0.0
	hare_sprite.position.y = GROUND_Y - 48.0
	_trail_points.clear()
	world_draw.trail_points = _trail_points
	world_draw.add_snow_burst(Vector2(hare_sprite.position.x, GROUND_Y), 18, 1.2)
	_shake_amount = 10.0
	_play(sfx_faceplant)
	_finish_run()


func _finish_run() -> void:
	_phase = Phase.RESULT
	prompt_label.visible = false
	altitude_label.visible = false

	_distance_m = maxf(0.0, (hare_sprite.position.x - START_X) / PIXELS_PER_METER)
	var is_new_record := GameState.record_throw(_distance_m)
	world_draw.record_meters = GameState.get_active_best()
	_update_hud_headers()

	if is_new_record and _distance_m > 1.0:
		_play(sfx_record)

	result_panel.visible = true
	if is_new_record and _distance_m > 1.0:
		result_title.text = "NOUVEAU RECORD !  %.1f m" % _distance_m
		result_title.modulate = Color(1.0, 0.9, 0.25)
	else:
		result_title.text = "DISTANCE : %.1f m" % _distance_m
		result_title.modulate = Color(0.95, 0.98, 1.0)

	if GameState.current_mode == GameState.GameMode.VERSUS_2P:
		result_body.text = "J1 Meilleur : %.1f m  (Total : %.1f m)\nJ2 Meilleur : %.1f m  (Total : %.1f m)\nManche %d / %d" % [
			GameState.get_p1_best(), GameState.get_p1_total(),
			GameState.get_p2_best(), GameState.get_p2_total(),
			GameState.current_round, GameState.ROUNDS_2P,
		]
		if GameState.current_player == 1:
			result_hint.text = "[BOUTON A / ENTRÉE (J2)] Tour du Joueur 2   •   [ESC / B] Menu"
		elif GameState.current_round < GameState.ROUNDS_2P:
			result_hint.text = "[BOUTON A / ESPACE (J1)] Manche suivante   •   [ESC / B] Menu"
		else:
			result_hint.text = "[BOUTON A / ENTRÉE (J2)] Voir le gagnant   •   [ESC / B] Menu"
	else:
		result_body.text = "Meilleure distance (%s) : %.1f m" % [GameState.get_bonus_label(), GameState.get_active_best()]
		result_hint.text = "[BOUTON A / ESPACE] Rejouer   •   [ESC / B] Menu"


func _show_2p_match_over() -> void:
	_phase = Phase.MATCH_OVER
	result_panel.visible = true
	var p1 := GameState.get_p1_total()
	var p2 := GameState.get_p2_total()
	if absf(p1 - p2) < 0.05:
		result_title.text = "ÉGALITÉ PARFAITE !"
	elif p1 > p2:
		result_title.text = "VICTOIRE DU JOUEUR 1 !"
	else:
		result_title.text = "VICTOIRE DU JOUEUR 2 !"
	result_title.modulate = Color(1.0, 0.9, 0.25)

	result_body.text = "Total 3 lancers — J1 : %.1f m  |  J2 : %.1f m\nMeilleur tir — J1 : %.1f m  |  J2 : %.1f m" % [
		p1, p2, GameState.get_p1_best(), GameState.get_p2_best()
	]
	result_hint.text = "[BOUTON A / ESPACE] Nouvelle partie 2J   •   [ESC / B] Menu"


func _spawn_bonuses_ahead(bcfg: Dictionary) -> void:
	var max_spawn_x := START_X + float(bcfg["max_spawn_m"]) * PIXELS_PER_METER
	var horizon_x := minf(hare_sprite.position.x + 1500.0, max_spawn_x)
	while _next_spawn_x < horizon_x:
		var roll := randf()
		if _next_spawn_x >= _next_sasquatch_x:
			_spawn_bonus(BonusItemScript.BonusType.SASQUATCH, Vector2(_next_spawn_x, GROUND_Y - 68.0), _tex_sasquatch)
			_next_sasquatch_x = max_spawn_x + 9999.0  # Max 1 Sasquatch per throw
		elif roll < 0.35:
			_spawn_bonus(BonusItemScript.BonusType.BEAVER, Vector2(_next_spawn_x, GROUND_Y - 38.0), _tex_beaver)
		elif roll < 0.70:
			_spawn_bonus(BonusItemScript.BonusType.GOOSE, Vector2(_next_spawn_x, randf_range(160.0, 440.0)), _tex_goose, 45.0)
		else:
			_spawn_bonus(BonusItemScript.BonusType.SYRUP, Vector2(_next_spawn_x, randf_range(160.0, 440.0)), _tex_syrup)

		_next_spawn_x += randf_range(float(bcfg["spacing_min_m"]), float(bcfg["spacing_max_m"])) * PIXELS_PER_METER


func _spawn_bonus(b_type: int, pos: Vector2, tex: Texture2D, drift: float = 0.0) -> void:
	var item := BonusItemScript.new()
	item.setup(b_type, pos, tex)
	item.drift_x = drift
	bonus_container.add_child(item)


func _check_bonus_collisions() -> void:
	for child in bonus_container.get_children():
		if not (child is BonusItem):
			continue
		var item := child as BonusItem
		if item.triggered:
			continue
		# Cleanup items far behind
		if item.position.x < hare_sprite.position.x - 1000.0:
			item.queue_free()
			continue

		if hare_sprite.position.distance_to(item.position) <= item.hit_radius + 26.0:
			item.trigger_pop()
			var passive_mult := 0.78 if GameState.is_impulse_active() else 1.0
			_apply_bonus_effect(item.bonus_type, passive_mult, "")


func _update_bonus_timing_rings() -> void:
	var any_in_range := false
	for child in bonus_container.get_children():
		if not (child is BonusItem):
			continue
		var item := child as BonusItem
		if item.triggered:
			continue
		var dist := hare_sprite.position.distance_to(item.position)
		if dist <= 360.0 and item.position.x >= hare_sprite.position.x - 45.0:
			item.ring_progress = clampf(1.0 - (dist - (item.hit_radius + 20.0)) / 270.0, 0.0, 1.0)
			item.is_locked_out = (_impulse_cooldown > 0.0)
			any_in_range = true
		else:
			item.ring_progress = -1.0

	if any_in_range and _impulse_cooldown <= 0.0:
		prompt_label.visible = true
		prompt_label.text = _action_hint_prefix() + "IMPULSION !"
	elif _phase == Phase.FLIGHT or _phase == Phase.SLIDING:
		prompt_label.visible = false


func _attempt_bonus_impulse() -> void:
	if _impulse_cooldown > 0.0:
		return
	var bcfg := GameState.get_bonus_config()
	if _bonus_hits >= int(bcfg["max_hits"]):
		return

	var best_item: BonusItem = null
	var best_dist := 99999.0
	for child in bonus_container.get_children():
		if not (child is BonusItem):
			continue
		var item := child as BonusItem
		if item.triggered:
			continue
		var d := hare_sprite.position.distance_to(item.position)
		if d < best_dist:
			best_dist = d
			best_item = item

	if best_item != null and best_dist <= best_item.hit_radius + 115.0:
		var acc := clampf(1.0 - maxf(0.0, best_dist - best_item.hit_radius) / 115.0, 0.0, 1.0)
		best_item.trigger_pop()
		if acc >= 0.55:
			_apply_bonus_effect(best_item.bonus_type, 1.56, "IMPULSION PARFAITE !!")
		else:
			_apply_bonus_effect(best_item.bonus_type, 1.28, "BONNE IMPULSION !")
		prompt_label.visible = false
	else:
		# Missed timing window -> anti-mash lockout (red ring only)
		_impulse_cooldown = 0.42


func _apply_bonus_effect(b_type: int, impulse_mult: float = 1.0, impulse_tag: String = "") -> void:
	_bonus_hits += 1
	_phase = Phase.FLIGHT
	hare_sprite.frame = 2
	var bcfg := GameState.get_bonus_config()
	if _bonus_hits >= int(bcfg["max_hits"]):
		prompt_label.visible = false
		for child in bonus_container.get_children():
			if child is BonusItem:
				(child as BonusItem).ring_progress = -1.0
				(child as BonusItem).queue_redraw()
	var mult := float(bcfg["boost_mult"]) * impulse_mult
	var max_vx := float(bcfg["max_vx"]) * (1.12 if impulse_mult > 1.05 else 1.0)
	var up_mult := lerpf(1.0, mult, 0.45)

	match b_type:
		BonusItemScript.BonusType.BEAVER:
			hare_sprite.position.y = minf(hare_sprite.position.y, GROUND_Y - 30.0)
			_hare_vel.y = -660.0 * up_mult
			_hare_vel.x = clampf(_hare_vel.x + 220.0 * mult, 560.0, max_vx * 0.92)
			_shake_amount = 8.0 * impulse_mult
			_play(sfx_beaver)
			_show_popup(impulse_tag if impulse_tag != "" else "REBOND CASTOR !", Color(0.95, 0.75, 0.35), 1.0)
		BonusItemScript.BonusType.GOOSE:
			_hare_vel.x = minf(_hare_vel.x + 240.0 * mult, max_vx * 0.96)
			_hare_vel.y = minf(_hare_vel.y - 200.0 * up_mult, -540.0 * up_mult)
			_shake_amount = 7.0 * impulse_mult
			_play(sfx_goose)
			_show_popup(impulse_tag if impulse_tag != "" else "BOOST OUTARDE !", Color(0.55, 0.92, 1.0), 1.0)
		BonusItemScript.BonusType.SYRUP:
			_hare_vel.x = minf(_hare_vel.x + 320.0 * mult, max_vx)
			_hare_vel.y = minf(_hare_vel.y - 180.0 * up_mult, -440.0 * up_mult)
			_shake_amount = 9.0 * impulse_mult
			_play(sfx_syrup)
			_show_popup(impulse_tag if impulse_tag != "" else "TURBO ÉRABLE !", Color(1.0, 0.72, 0.18), 1.1)
		BonusItemScript.BonusType.SASQUATCH:
			_hare_vel.x = clampf(_hare_vel.x * 1.2 + 280.0 * mult, 960.0, max_vx)
			_hare_vel.y = -760.0 * up_mult
			_shake_amount = 16.0 * impulse_mult
			_play(sfx_sasquatch)
			_show_popup(impulse_tag if impulse_tag != "" else "SASQUATCH SMASH !!", Color(1.0, 0.38, 0.35), 1.3)


func _update_camera_and_bg(delta: float) -> void:
	var target_x := 640.0
	var target_zoom := 1.0
	var target_y := 360.0

	if _phase == Phase.FLIGHT or _phase == Phase.SLIDING or _phase == Phase.RESULT or _phase == Phase.MATCH_OVER:
		target_x = maxf(640.0, hare_sprite.position.x + 220.0)
		if hare_sprite.position.y < 140.0:
			var high := clampf((140.0 - hare_sprite.position.y) / 680.0, 0.0, 1.0)
			target_zoom = lerpf(1.0, 0.62, high)
			target_y = lerpf(360.0, 265.0, high)

	camera.position.x = lerpf(camera.position.x, target_x, 9.0 * delta)
	camera.position.y = lerpf(camera.position.y, target_y, 6.0 * delta)
	var z := lerpf(camera.zoom.x, target_zoom, 5.0 * delta)
	camera.zoom = Vector2(z, z)

	if _shake_amount > 0.1:
		_shake_amount = lerpf(_shake_amount, 0.0, 10.0 * delta)
		camera.offset = Vector2(randf_range(-_shake_amount, _shake_amount), randf_range(-_shake_amount, _shake_amount))
	else:
		camera.offset = Vector2.ZERO

	world_draw.cam_x = camera.position.x
	world_draw.cam_zoom = z

	# Seamless parallax scroll for winter background
	var scroll_x := fposmod((camera.position.x - 640.0) * 0.25, 1280.0)
	bg_a.position = Vector2(640.0 - scroll_x, 360.0)
	bg_b.position = Vector2(1920.0 - scroll_x, 360.0)

	# Altitude indicator when hare flies above top edge
	var top_visible_y := camera.position.y - (360.0 / maxf(z, 0.45))
	if _phase == Phase.FLIGHT and hare_sprite.position.y < top_visible_y + 20.0:
		var alt_m := maxf(0.0, (GROUND_Y - hare_sprite.position.y) / PIXELS_PER_METER)
		altitude_label.visible = true
		altitude_label.text = "▲ %.0f m" % alt_m
		var screen_x := clampf((hare_sprite.position.x - camera.position.x) * z + 640.0 - 60.0, 40.0, 1120.0)
		altitude_label.position = Vector2(screen_x, 18.0)
	else:
		altitude_label.visible = false


func _update_live_hud() -> void:
	_distance_m = maxf(0.0, (hare_sprite.position.x - START_X) / PIXELS_PER_METER)
	distance_label.text = "%.1f m" % _distance_m
	var kmh := _hare_vel.length() / PIXELS_PER_METER * 3.6
	speed_label.text = "%.0f km/h" % kmh


func _update_hud_headers() -> void:
	var b_label := GameState.get_bonus_label()
	match GameState.current_mode:
		GameState.GameMode.SOLO:
			mode_label.text = "1 JOUEUR  •  BONUS : %s" % b_label
		GameState.GameMode.VERSUS_2P:
			mode_label.text = "JOUEUR %d (%d/%d)  •  %s" % [GameState.current_player, GameState.current_round, GameState.ROUNDS_2P, b_label]
	record_label.text = "RECORD (%s) : %.1f m" % [b_label, GameState.get_active_best()]


func _action_hint_prefix() -> String:
	if GameState.current_mode != GameState.GameMode.VERSUS_2P:
		return "[BOUTON A / ESPACE] "
	if GameState.current_player == 1:
		return "[J1 : STICK 1 / ESPACE] "
	return "[J2 : STICK 2 / ENTRÉE] "


func _update_prompt_text() -> void:
	prompt_label.text = _action_hint_prefix() + "SAUTER !"


func _show_popup(txt: String, col: Color, duration: float = 1.0) -> void:
	popup_label.text = txt
	popup_label.modulate = col
	popup_label.visible = true
	_popup_timer = duration


func _play(player: AudioStreamPlayer) -> void:
	if player and player.stream:
		player.play()
