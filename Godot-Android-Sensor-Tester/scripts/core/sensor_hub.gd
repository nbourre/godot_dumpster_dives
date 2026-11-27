extends Node
## Autoload "SensorHub".
##
## Single source of sensor data for the whole app. It samples every registered
## channel at a fixed rate, keeps a rolling history per channel, and emits
## `sampled` so that views (graphs, spectrogram) and the recorder stay in sync.
##
## To add a sensor: call register_vector() or register_scalar() in _ready().
## Every view and the CSV recorder pick up the new channel by its id.
##
## Note: Godot on Android reads sensors with SENSOR_DELAY_GAME (about 50 Hz).
## Sampling faster than that only repeats values, so the default rate is 50 Hz
## and the highest frequency that can be analysed (Nyquist) is about 25 Hz.

## Emitted once per sample. `values` follows the order of channel_ids().
signal sampled(time_s: float, values: PackedFloat32Array)
## Emitted when a channel is registered.
signal channels_changed

@export var sample_rate_hz: int = 50
@export var history_seconds: float = 30.0

var _ids: Array[StringName] = []
var _units: Array[String] = []
var _getters: Array[Callable] = []
var _history: Array[RingBuffer] = []
var _index: Dictionary = {}   # StringName -> int
var _values := PackedFloat32Array()
var _start_usec := 0


func _ready() -> void:
	# This app has no physics, so the physics tick is used as the sample clock.
	Engine.physics_ticks_per_second = sample_rate_hz
	_start_usec = Time.get_ticks_usec()

	register_vector("accel", "m/s²", func() -> Vector3: return Input.get_accelerometer())
	register_scalar("accel_mag", "m/s²", func() -> float: return Input.get_accelerometer().length())
	register_vector("gyro", "rad/s", func() -> Vector3: return Input.get_gyroscope())
	register_vector("grav", "m/s²", func() -> Vector3: return Input.get_gravity())
	register_vector("mag", "µT", func() -> Vector3: return Input.get_magnetometer())


## Registers one channel. `getter` takes no argument and returns a float.
func register_scalar(id: String, unit: String, getter: Callable) -> void:
	var key := StringName(id)
	assert(not _index.has(key), "Channel already registered: %s" % id)
	_index[key] = _ids.size()
	_ids.append(key)
	_units.append(unit)
	_getters.append(getter)
	_history.append(RingBuffer.new(int(history_seconds * sample_rate_hz)))
	_values.resize(_ids.size())
	channels_changed.emit()


## Registers three channels `<prefix>_x`, `<prefix>_y`, `<prefix>_z`.
## `getter` takes no argument and returns a Vector3.
func register_vector(prefix: String, unit: String, getter: Callable) -> void:
	register_scalar(prefix + "_x", unit, func() -> float: return getter.call().x)
	register_scalar(prefix + "_y", unit, func() -> float: return getter.call().y)
	register_scalar(prefix + "_z", unit, func() -> float: return getter.call().z)


func channel_ids() -> Array[StringName]:
	return _ids


func has_channel(id: StringName) -> bool:
	return _index.has(StringName(id))


func unit_of(id: StringName) -> String:
	return _units[_index[StringName(id)]]


## Rolling history of one channel, or null if the id is unknown.
func history(id: StringName) -> RingBuffer:
	var i: int = _index.get(StringName(id), -1)
	return _history[i] if i >= 0 else null


## Most recent value of one channel.
func latest(id: StringName) -> float:
	var buf := history(id)
	return buf.last() if buf else 0.0


## Most recent value of a vector sensor registered with register_vector().
func latest_vector(prefix: String) -> Vector3:
	return Vector3(latest(prefix + "_x"), latest(prefix + "_y"), latest(prefix + "_z"))


## Seconds since the hub started.
func now_s() -> float:
	return (Time.get_ticks_usec() - _start_usec) / 1_000_000.0


func _physics_process(_delta: float) -> void:
	for i in _ids.size():
		var v: float = _getters[i].call()
		_values[i] = v
		_history[i].push(v)
	sampled.emit(now_s(), _values)
