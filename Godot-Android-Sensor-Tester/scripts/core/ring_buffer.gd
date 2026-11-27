class_name RingBuffer
extends RefCounted
## Fixed-capacity circular buffer of floats. Oldest values are overwritten.

var _data := PackedFloat32Array()
var _head := 0   # Index of the next write.
var _count := 0


func _init(capacity: int) -> void:
	_data.resize(maxi(capacity, 1))


func capacity() -> int:
	return _data.size()


func size() -> int:
	return _count


func clear() -> void:
	_head = 0
	_count = 0


func push(value: float) -> void:
	_data[_head] = value
	_head = (_head + 1) % _data.size()
	_count = mini(_count + 1, _data.size())


## Most recent value, or 0.0 when empty.
func last() -> float:
	if _count == 0:
		return 0.0
	return _data[(_head - 1 + _data.size()) % _data.size()]


## Last `n` values, ordered oldest to newest. Returns fewer if not enough data.
func get_last(n: int) -> PackedFloat32Array:
	n = mini(n, _count)
	var out := PackedFloat32Array()
	out.resize(n)
	var cap := _data.size()
	var start := (_head - n + cap) % cap
	for i in n:
		out[i] = _data[(start + i) % cap]
	return out
