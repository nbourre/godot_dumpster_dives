class_name Spectrogram
extends Control
## Scrolling spectrogram of one SensorHub channel.
## X = time (newest on the right), Y = frequency (0 Hz at the bottom,
## Nyquist = sample_rate / 2 at the top), color = amplitude in dB.

## Channel to analyse. Change at runtime with set_channel().
@export var channel: StringName = &"accel_mag"
## FFT window length in samples. Must be a power of two.
## Frequency resolution = sample_rate / fft_size.
@export var fft_size: int = 128
## Compute one new column every `hop` samples.
@export var hop: int = 4
## Number of columns kept on screen.
@export var columns: int = 200
## Color scale, in dB relative to 1 unit of the channel (1 m/s² for accel).
@export var db_min: float = -50.0
@export var db_max: float = 10.0

const LEFT_MARGIN := 56.0

var _image: Image
var _texture: ImageTexture
var _write_x := 0
var _since_last := 0
var _gradient := Gradient.new()


func _ready() -> void:
	_gradient.offsets = PackedFloat32Array([0.0, 0.3, 0.6, 0.85, 1.0])
	_gradient.colors = PackedColorArray([
		Color.BLACK, Color(0.1, 0.1, 0.6), Color(0.7, 0.1, 0.5),
		Color(1.0, 0.5, 0.0), Color(1.0, 1.0, 0.6)])
	_image = Image.create(columns, fft_size / 2, false, Image.FORMAT_RGB8)
	_image.fill(Color.BLACK)
	_texture = ImageTexture.create_from_image(_image)
	SensorHub.sampled.connect(_on_sampled)


func set_channel(id: StringName) -> void:
	channel = id
	clear()


func clear() -> void:
	_image.fill(Color.BLACK)
	_texture.update(_image)
	_write_x = 0
	queue_redraw()


func _on_sampled(_time_s: float, _values: PackedFloat32Array) -> void:
	_since_last += 1
	if _since_last < hop:
		return
	_since_last = 0

	var buf := SensorHub.history(channel)
	if buf == null or buf.size() < fft_size:
		return

	var spectrum := FFT.amplitude_spectrum(buf.get_last(fft_size))
	var bins := spectrum.size()
	for b in bins:
		var db := 20.0 * log(maxf(spectrum[b], 1e-9)) / log(10.0)
		var t := clampf(inverse_lerp(db_min, db_max, db), 0.0, 1.0)
		_image.set_pixel(_write_x, bins - 1 - b, _gradient.sample(t))
	_write_x = (_write_x + 1) % columns
	_texture.update(_image)
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var font_size := int(get_theme_default_font_size() * 0.75)
	var plot := Rect2(Vector2(LEFT_MARGIN, 4), size - Vector2(LEFT_MARGIN + 4, 8))
	draw_rect(plot, Color.BLACK)

	# The image is a circular buffer: the oldest column is at _write_x.
	var bins := _image.get_height()
	var col_w := plot.size.x / columns
	var older := columns - _write_x
	draw_texture_rect_region(_texture,
			Rect2(plot.position, Vector2(older * col_w, plot.size.y)),
			Rect2(_write_x, 0, older, bins))
	if _write_x > 0:
		draw_texture_rect_region(_texture,
				Rect2(plot.position + Vector2(older * col_w, 0), Vector2(_write_x * col_w, plot.size.y)),
				Rect2(0, 0, _write_x, bins))

	# Frequency axis.
	var nyquist := SensorHub.sample_rate_hz / 2.0
	for f in [0.0, nyquist * 0.25, nyquist * 0.5, nyquist * 0.75, nyquist]:
		var y: float = plot.end.y - (f / nyquist) * plot.size.y
		draw_line(Vector2(plot.position.x - 4, y), Vector2(plot.position.x, y), Color.WHITE)
		draw_string(font, Vector2(0, clampf(y + font_size * 0.35, font_size, size.y)),
				"%.1f Hz" % f, HORIZONTAL_ALIGNMENT_RIGHT, LEFT_MARGIN - 8, font_size)
