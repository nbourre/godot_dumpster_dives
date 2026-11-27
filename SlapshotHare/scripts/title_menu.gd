extends Control

const WORLD_SCENE_PATH := "res://scenes/world.tscn"
const BONUS_ROW_INDEX := 2
const IMPULSE_ROW_INDEX := 3
const QUIT_ROW_INDEX := 4

@onready var menu_items_box: VBoxContainer = $CenterPanel/Margin/VBox/MenuItems
@onready var btn_bonus: Button = $CenterPanel/Margin/VBox/MenuItems/BtnBonusFactor
@onready var btn_impulse: Button = $CenterPanel/Margin/VBox/MenuItems/BtnImpulseMode
@onready var best_none_label: Label = $CenterPanel/Margin/VBox/ScoresBox/BestNoneLabel
@onready var best_normal_label: Label = $CenterPanel/Margin/VBox/ScoresBox/BestNormalLabel
@onready var best_chaos_label: Label = $CenterPanel/Margin/VBox/ScoresBox/BestChaosLabel
@onready var moose_preview: Sprite2D = $MoosePreview
@onready var hare_preview: Sprite2D = $HarePreview
@onready var sfx_move: AudioStreamPlayer = $SfxMove
@onready var sfx_select: AudioStreamPlayer = $SfxSelect

var _selected_index: int = 0
var _buttons: Array[Button] = []
var _anim_time: float = 0.0
var _nav_cooldown: float = 0.0


func _ready() -> void:
	for child in menu_items_box.get_children():
		if child is Button:
			var btn := child as Button
			var idx := _buttons.size()
			btn.set_meta("label_text", btn.text)
			btn.pressed.connect(_on_button_pressed.bind(idx))
			btn.mouse_entered.connect(_on_button_hovered.bind(idx))
			_buttons.append(btn)

	_update_option_texts()
	_refresh_scores()
	_update_selection_visuals()


func _process(delta: float) -> void:
	_anim_time += delta
	if _nav_cooldown > 0.0:
		_nav_cooldown -= delta

	if moose_preview:
		moose_preview.position.y = 500.0 + sin(_anim_time * 2.2) * 5.0
		moose_preview.frame = 1 if int(_anim_time * 1.4) % 4 == 3 else 0
	if hare_preview:
		hare_preview.position.y = 515.0 + absf(sin(_anim_time * 3.8)) * -14.0


func _unhandled_input(event: InputEvent) -> void:
	if _nav_cooldown <= 0.0:
		if event.is_action_pressed("arcade_down") or event.is_action_pressed("ui_down"):
			_move_selection(1)
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("arcade_up") or event.is_action_pressed("ui_up"):
			_move_selection(-1)
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("arcade_left") or event.is_action_pressed("ui_left"):
			_handle_horizontal(-1)
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("arcade_right") or event.is_action_pressed("ui_right"):
			_handle_horizontal(1)
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("arcade_action") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_activate_selected()
	elif event.is_action_pressed("arcade_back"):
		get_viewport().set_input_as_handled()
		get_tree().quit()


func _move_selection(dir: int) -> void:
	if _buttons.is_empty():
		return
	_selected_index = posmod(_selected_index + dir, _buttons.size())
	_nav_cooldown = 0.14
	if sfx_move and sfx_move.stream:
		sfx_move.play()
	_update_selection_visuals()


func _handle_horizontal(dir: int) -> void:
	if _selected_index == IMPULSE_ROW_INDEX:
		_toggle_impulse()
	else:
		_cycle_bonus(dir)


func _cycle_bonus(dir: int) -> void:
	GameState.cycle_bonus_factor(dir)
	_nav_cooldown = 0.14
	if sfx_move and sfx_move.stream:
		sfx_move.play()
	_update_option_texts()
	_refresh_scores()
	_update_selection_visuals()


func _toggle_impulse() -> void:
	GameState.toggle_impulse_mode()
	_nav_cooldown = 0.14
	if sfx_move and sfx_move.stream:
		sfx_move.play()
	_update_option_texts()
	_refresh_scores()
	_update_selection_visuals()


func _on_button_hovered(idx: int) -> void:
	if _selected_index != idx:
		_selected_index = idx
		_update_selection_visuals()


func _on_button_pressed(idx: int) -> void:
	_selected_index = idx
	_activate_selected()


func _update_option_texts() -> void:
	if btn_bonus:
		var base_lbl := GameState.get_bonus_label(GameState.bonus_factor, false)
		btn_bonus.set_meta("label_text", "FACTEUR BONUS : ◀ %s ▶" % base_lbl)
	if btn_impulse:
		if not GameState.bonuses_enabled():
			btn_impulse.set_meta("label_text", "IMPULSION BONUS : N/A (SANS BONUS)")
		elif GameState.impulse_mode:
			btn_impulse.set_meta("label_text", "IMPULSION BONUS : ◀ ACTIVÉE ▶")
		else:
			btn_impulse.set_meta("label_text", "IMPULSION BONUS : ◀ DÉSACTIVÉE ▶")


func _update_selection_visuals() -> void:
	for i in range(_buttons.size()):
		var btn := _buttons[i]
		var base_text := btn.get_meta("label_text", btn.text) as String
		if i == _selected_index:
			btn.text = "▶  " + base_text + "  ◀"
			btn.modulate = Color(1.0, 0.92, 0.35)
			btn.scale = Vector2(1.04, 1.04)
		else:
			btn.text = base_text
			btn.modulate = Color(0.92, 0.96, 1.0)
			btn.scale = Vector2(1.0, 1.0)


func _activate_selected() -> void:
	if _selected_index == BONUS_ROW_INDEX:
		_cycle_bonus(1)
		return
	if _selected_index == IMPULSE_ROW_INDEX:
		_toggle_impulse()
		return

	if sfx_select and sfx_select.stream:
		sfx_select.play()

	match _selected_index:
		0:
			GameState.start_new_session(GameState.GameMode.SOLO)
			get_tree().change_scene_to_file(WORLD_SCENE_PATH)
		1:
			GameState.start_new_session(GameState.GameMode.VERSUS_2P)
			get_tree().change_scene_to_file(WORLD_SCENE_PATH)
		QUIT_ROW_INDEX:
			get_tree().quit()


func _refresh_scores() -> void:
	var imp := GameState.impulse_mode
	best_none_label.text = "PUR : %.1f m" % GameState.get_best_for(GameState.BonusFactor.NONE, false)
	var tag := "+IMP" if imp else ""
	best_normal_label.text = "NORMAL%s : %.1f m" % [tag, GameState.get_best_for(GameState.BonusFactor.NORMAL, imp)]
	best_chaos_label.text = "FOLIE%s : %.1f m" % [tag, GameState.get_best_for(GameState.BonusFactor.CHAOS, imp)]

	best_none_label.modulate = Color(1.0, 0.92, 0.35) if GameState.bonus_factor == GameState.BonusFactor.NONE else Color(0.75, 0.85, 0.95)
	best_normal_label.modulate = Color(1.0, 0.92, 0.35) if GameState.bonus_factor == GameState.BonusFactor.NORMAL else Color(0.75, 0.85, 0.95)
	best_chaos_label.modulate = Color(1.0, 0.92, 0.35) if GameState.bonus_factor == GameState.BonusFactor.CHAOS else Color(0.75, 0.85, 0.95)
