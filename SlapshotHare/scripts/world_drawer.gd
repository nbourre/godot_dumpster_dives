extends Node2D

const GROUND_Y: float = 580.0
const START_X: float = 340.0
const PIXELS_PER_METER: float = 26.0

var cam_x: float = 640.0
var cam_zoom: float = 1.0
var record_meters: float = 0.0
var show_hit_bracket: bool = false
var sweet_y: float = 505.0
var trail_points: PackedVector2Array = PackedVector2Array()
var snow_puffs: Array[Dictionary] = []

var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font


func _process(delta: float) -> void:
	for i in range(snow_puffs.size() - 1, -1, -1):
		var p := snow_puffs[i]
		p["pos"] += p["vel"] * delta
		p["vel"].y += 420.0 * delta
		p["life"] -= delta
		if p["life"] <= 0.0:
			snow_puffs.remove_at(i)
	queue_redraw()


func add_snow_burst(origin: Vector2, count: int = 12, power: float = 1.0) -> void:
	for i in range(count):
		var angle := randf_range(-PI * 0.92, -PI * 0.08)
		var spd := randf_range(90.0, 290.0) * power
		snow_puffs.append({
			"pos": origin + Vector2(randf_range(-14.0, 14.0), randf_range(-6.0, 4.0)),
			"vel": Vector2(cos(angle) * spd, sin(angle) * spd),
			"radius": randf_range(5.0, 12.0),
			"life": randf_range(0.35, 0.65),
			"max_life": 0.65,
		})


func _draw() -> void:
	var half_w := (640.0 / maxf(cam_zoom, 0.45)) + 260.0
	var left_x := cam_x - half_w
	var right_x := cam_x + half_w

	# 1. Snow ground bank
	var ground_rect := Rect2(left_x, GROUND_Y, right_x - left_x, 380.0)
	draw_rect(ground_rect, Color(0.92, 0.96, 1.0, 1.0))
	draw_rect(Rect2(left_x, GROUND_Y + 26.0, right_x - left_x, 354.0), Color(0.83, 0.91, 0.98, 1.0))
	draw_line(Vector2(left_x, GROUND_Y), Vector2(right_x, GROUND_Y), Color(0.08, 0.14, 0.24, 1.0), 4.5, true)

	# 2. Snowy cliff / pine tree perch on the left (only when near start)
	if left_x < 520.0:
		_draw_perch()

	# 3. Subtle timing zone bracket near the moose during FALLING
	if show_hit_bracket:
		var bracket_x := START_X + 54.0
		draw_rect(Rect2(bracket_x - 8.0, sweet_y - 72.0, 16.0, 144.0), Color(1.0, 0.9, 0.25, 0.22))
		draw_line(Vector2(bracket_x - 10.0, sweet_y - 72.0), Vector2(bracket_x + 10.0, sweet_y - 72.0), Color(1.0, 0.85, 0.2, 0.9), 3.0)
		draw_line(Vector2(bracket_x - 10.0, sweet_y + 72.0), Vector2(bracket_x + 10.0, sweet_y + 72.0), Color(1.0, 0.85, 0.2, 0.9), 3.0)
		draw_line(Vector2(bracket_x - 14.0, sweet_y), Vector2(bracket_x + 14.0, sweet_y), Color(0.25, 1.0, 0.45, 0.95), 4.0)

	# 4. Distance markers every 25 meters
	var first_m := maxi(0, int(floor((left_x - START_X) / PIXELS_PER_METER / 25.0)) * 25)
	var last_m := maxi(0, int(ceil((right_x - START_X) / PIXELS_PER_METER / 25.0)) * 25)
	for m in range(first_m, last_m + 1, 25):
		var sx := START_X + float(m) * PIXELS_PER_METER
		if m == 0:
			draw_line(Vector2(sx, GROUND_Y), Vector2(sx, GROUND_Y + 18.0), Color(0.85, 0.2, 0.2), 5.0)
		else:
			_draw_distance_sign(sx, m)

	# 5. Best record flag
	if record_meters >= 1.0:
		var rx := START_X + record_meters * PIXELS_PER_METER
		if rx >= left_x - 60.0 and rx <= right_x + 60.0:
			_draw_record_flag(rx, record_meters)

	# 6. Hare flight ribbon trail
	if trail_points.size() >= 2:
		for i in range(1, trail_points.size()):
			var t := float(i) / float(trail_points.size() - 1)
			draw_line(trail_points[i - 1], trail_points[i], Color(1.0, 0.95, 0.65, t * 0.65), 2.0 + t * 8.0, true)

	# 7. Snow puffs
	for p in snow_puffs:
		var alpha := clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		draw_circle(p["pos"], float(p["radius"]) * alpha, Color(1.0, 1.0, 1.0, alpha))
		draw_arc(p["pos"], float(p["radius"]) * alpha, 0.0, TAU, 12, Color(0.15, 0.25, 0.38, alpha * 0.7), 2.0)


func _draw_perch() -> void:
	# Snow cliff mound on far left + tall Canadian spruce branch at y=160
	var cliff := PackedVector2Array([
		Vector2(-120, GROUND_Y),
		Vector2(-120, 175),
		Vector2(175, 175),
		Vector2(210, 225),
		Vector2(180, GROUND_Y),
	])
	draw_colored_polygon(cliff, Color(0.24, 0.33, 0.44))
	draw_polyline(cliff, Color(0.08, 0.14, 0.24), 4.0)

	# Tree trunk + branch perch reaching x=342, y=164
	draw_rect(Rect2(130, 130, 32, GROUND_Y - 130), Color(0.42, 0.26, 0.16))
	draw_rect(Rect2(130, 130, 32, GROUND_Y - 130), Color(0.08, 0.14, 0.24), false, 3.5)

	var branch := PackedVector2Array([
		Vector2(150, 152),
		Vector2(362, 158),
		Vector2(362, 178),
		Vector2(150, 184),
	])
	draw_colored_polygon(branch, Color(0.42, 0.26, 0.16))
	draw_polyline(branch, Color(0.08, 0.14, 0.24), 3.5)

	# Snow cap on the branch
	var snow_cap := PackedVector2Array([
		Vector2(155, 150),
		Vector2(368, 154),
		Vector2(364, 166),
		Vector2(155, 164),
	])
	draw_colored_polygon(snow_cap, Color(0.95, 0.98, 1.0))
	draw_polyline(snow_cap, Color(0.08, 0.14, 0.24), 3.0)


func _draw_distance_sign(sx: float, meters: int) -> void:
	draw_line(Vector2(sx, GROUND_Y), Vector2(sx, GROUND_Y - 46.0), Color(0.38, 0.24, 0.14), 5.0)
	var box := Rect2(sx - 30.0, GROUND_Y - 76.0, 60.0, 32.0)
	draw_rect(box, Color(1.0, 0.92, 0.42))
	draw_rect(box, Color(0.08, 0.14, 0.24), false, 3.0)
	if _font:
		var label := "%dm" % meters
		draw_string(_font, Vector2(sx - 23.0, GROUND_Y - 53.0), label, HORIZONTAL_ALIGNMENT_CENTER, 46, 17, Color(0.08, 0.12, 0.2))


func _draw_record_flag(rx: float, meters: float) -> void:
	draw_line(Vector2(rx, GROUND_Y), Vector2(rx, GROUND_Y - 115.0), Color(0.9, 0.9, 0.95), 4.0)
	var flag := PackedVector2Array([
		Vector2(rx, GROUND_Y - 115.0),
		Vector2(rx + 68.0, GROUND_Y - 96.0),
		Vector2(rx, GROUND_Y - 77.0),
	])
	draw_colored_polygon(flag, Color(0.92, 0.18, 0.22))
	draw_polyline(flag, Color(0.08, 0.14, 0.24), 3.0)
	if _font:
		draw_string(_font, Vector2(rx - 44.0, GROUND_Y - 124.0), "RECORD %.1fm" % meters, HORIZONTAL_ALIGNMENT_CENTER, 120, 16, Color(1.0, 0.9, 0.28))
