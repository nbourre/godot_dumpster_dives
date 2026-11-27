class_name LineGraph
extends Control
## Scrolling time plot of one or more SensorHub channels.
## Configure `channels` and `colors` in the inspector to plot any sensor.

@export var channels: Array[StringName] = [&"accel_x", &"accel_y", &"accel_z"]
@export var colors: Array[Color] = [Color(1, 0.35, 0.35), Color(0.4, 0.9, 0.4), Color(0.4, 0.6, 1)]
@export var window_seconds: float = 5.0
## When false, the Y axis uses y_min / y_max.
@export var auto_scale: bool = true
@export var y_min: float = -20.0
@export var y_max: float = 20.0
## Smallest Y span when auto-scaling, so noise is not magnified.
@export var min_span: float = 1.0

const LEFT_MARGIN := 56.0
const GRID_LINES := 4


func _ready() -> void:
	SensorHub.sampled.connect(func(_t: float, _v: PackedFloat32Array) -> void: queue_redraw())


func _draw() -> void:
	var font := get_theme_default_font()
	var font_size := int(get_theme_default_font_size() * 0.75)
	var plot := Rect2(Vector2(LEFT_MARGIN, 4), size - Vector2(LEFT_MARGIN + 4, 8))
	draw_rect(plot, Color(0, 0, 0, 0.5))

	var n := maxi(int(window_seconds * SensorHub.sample_rate_hz), 2)
	var series: Array[PackedFloat32Array] = []
	var lo := INF
	var hi := -INF
	for id in channels:
		var buf := SensorHub.history(id)
		var data: PackedFloat32Array = buf.get_last(n) if buf else PackedFloat32Array()
		series.append(data)
		for v in data:
			lo = minf(lo, v)
			hi = maxf(hi, v)

	if not auto_scale or lo > hi:
		lo = y_min
		hi = y_max
	else:
		var span := maxf(hi - lo, min_span) * 1.1
		var mid := (hi + lo) * 0.5
		lo = mid - span * 0.5
		hi = mid + span * 0.5

	# Grid and Y labels.
	for g in GRID_LINES + 1:
		var value := lerpf(lo, hi, float(g) / GRID_LINES)
		var y := remap(value, lo, hi, plot.end.y, plot.position.y)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(1, 1, 1, 0.12))
		draw_string(font, Vector2(0, y + font_size * 0.35), "%.2f" % value,
				HORIZONTAL_ALIGNMENT_RIGHT, LEFT_MARGIN - 6, font_size)
	if lo < 0.0 and hi > 0.0:
		var y0 := remap(0.0, lo, hi, plot.end.y, plot.position.y)
		draw_line(Vector2(plot.position.x, y0), Vector2(plot.end.x, y0), Color(1, 1, 1, 0.35))

	# Series, newest sample on the right edge.
	var dx := plot.size.x / (n - 1)
	for s in series.size():
		var data := series[s]
		if data.size() < 2:
			continue
		var pts := PackedVector2Array()
		pts.resize(data.size())
		var x0 := plot.end.x - (data.size() - 1) * dx
		for i in data.size():
			pts[i] = Vector2(x0 + i * dx, remap(data[i], lo, hi, plot.end.y, plot.position.y))
		draw_polyline(pts, colors[s % colors.size()], 2.0, true)

	# Legend.
	var lx := plot.position.x + 8
	for s in channels.size():
		var label := String(channels[s])
		var label_w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_rect(Rect2(lx - 4, plot.position.y + 2, label_w + 8, font_size + 6), Color(0, 0, 0, 0.75))
		draw_string(font, Vector2(lx, plot.position.y + font_size + 2), label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colors[s % colors.size()])
		lx += label_w + 16
