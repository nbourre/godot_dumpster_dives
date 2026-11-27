extends Node2D
class_name BonusItem

enum BonusType {
	BEAVER,
	GOOSE,
	SYRUP,
	SASQUATCH,
}

var bonus_type: BonusType = BonusType.BEAVER
var hit_radius: float = 56.0
var triggered: bool = false
var drift_x: float = 0.0
var ring_progress: float = -1.0  # 0.0 (far) -> 1.0 (impact); < 0 hidden
var is_locked_out: bool = false

var _base_y: float = 0.0
var _time: float = 0.0
var _sprite: Sprite2D


func setup(b_type: int, pos: Vector2, tex: Texture2D) -> void:
	bonus_type = b_type as BonusType
	position = pos
	_base_y = pos.y

	_sprite = Sprite2D.new()
	_sprite.texture = tex
	add_child(_sprite)

	match bonus_type:
		BonusType.BEAVER:
			_sprite.scale = Vector2(0.56, 0.56)
			hit_radius = 56.0
		BonusType.GOOSE:
			_sprite.scale = Vector2(0.58, 0.58)
			hit_radius = 58.0
		BonusType.SYRUP:
			_sprite.scale = Vector2(0.46, 0.46)
			hit_radius = 52.0
		BonusType.SASQUATCH:
			_sprite.scale = Vector2(0.84, 0.84)
			hit_radius = 78.0


func _process(delta: float) -> void:
	_time += delta
	if triggered:
		if ring_progress >= 0.0:
			ring_progress = -1.0
			queue_redraw()
		return

	match bonus_type:
		BonusType.GOOSE:
			position.x += drift_x * delta
			position.y = _base_y + sin(_time * 4.5) * 14.0
		BonusType.SYRUP:
			position.y = _base_y + sin(_time * 3.4) * 12.0
			_sprite.rotation = sin(_time * 2.5) * 0.14
		BonusType.BEAVER:
			_sprite.scale = Vector2(0.56 + sin(_time * 4.0) * 0.025, 0.56 - sin(_time * 4.0) * 0.025)
		BonusType.SASQUATCH:
			_sprite.scale = Vector2(0.84, 0.84 + sin(_time * 3.2) * 0.03)

	if ring_progress >= 0.0:
		queue_redraw()


func _draw() -> void:
	if triggered or ring_progress < 0.0:
		return

	var target_r := hit_radius + 14.0
	var outer_r := lerpf(hit_radius + 95.0, target_r, clampf(ring_progress, 0.0, 1.0))

	if is_locked_out:
		draw_arc(Vector2.ZERO, target_r, 0.0, TAU, 36, Color(0.95, 0.25, 0.25, 0.65), 3.0)
		return

	var in_sweet := ring_progress >= 0.45
	var col := Color(1.0, 0.92, 0.22, 0.95) if in_sweet else Color(0.65, 0.92, 1.0, 0.78)
	draw_arc(Vector2.ZERO, target_r, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.42), 2.5)
	draw_arc(Vector2.ZERO, outer_r, 0.0, TAU, 40, col, 4.5 if in_sweet else 3.5)


func trigger_pop() -> void:
	triggered = true
	ring_progress = -1.0
	queue_redraw()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_sprite, "scale", _sprite.scale * 1.45, 0.22).set_trans(Tween.TRANS_BACK)
	tw.tween_property(_sprite, "modulate:a", 0.0, 0.25)
	tw.chain().tween_callback(queue_free)
