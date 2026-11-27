class_name DataRecorder
extends RefCounted
## Streams every SensorHub sample to a CSV file, one row per sample.
##
## Columns: time_s, then one column per channel ("accel_x (m/s²)", ...).
## time_s is relative to the start of the recording.
##
## Output folder:
##   Android: Documents/SensorTester on shared storage, if writable.
##   Otherwise (and on desktop): user://recordings.

signal state_changed(recording: bool)

var path := ""
var sample_count := 0

var _file: FileAccess
var _start_time := 0.0


func is_recording() -> bool:
	return _file != null


func start() -> Error:
	if _file:
		return OK
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	var file_name := "sensors_%s.csv" % stamp

	var err := ERR_CANT_CREATE
	for dir in _candidate_dirs():
		if DirAccess.make_dir_recursive_absolute(dir) != OK:
			continue
		path = dir.path_join(file_name)
		_file = FileAccess.open(path, FileAccess.WRITE)
		if _file:
			err = OK
			break
		err = FileAccess.get_open_error()
	if err != OK:
		path = ""
		return err

	var header := PackedStringArray(["time_s"])
	for id in SensorHub.channel_ids():
		header.append("%s (%s)" % [id, SensorHub.unit_of(id)])
	_file.store_line(",".join(header))

	sample_count = 0
	_start_time = SensorHub.now_s()
	SensorHub.sampled.connect(_on_sampled)
	state_changed.emit(true)
	return OK


func stop() -> void:
	if not _file:
		return
	SensorHub.sampled.disconnect(_on_sampled)
	_file.close()
	_file = null
	state_changed.emit(false)


## Writes buffered data to disk. Call when the app goes to background.
func flush() -> void:
	if _file:
		_file.flush()


func _on_sampled(time_s: float, values: PackedFloat32Array) -> void:
	var row := PackedStringArray()
	row.resize(values.size() + 1)
	row[0] = "%.4f" % (time_s - _start_time)
	for i in values.size():
		row[i + 1] = "%.5f" % values[i]
	_file.store_line(",".join(row))
	sample_count += 1


static func _candidate_dirs() -> PackedStringArray:
	var dirs := PackedStringArray()
	if OS.get_name() == "Android":
		var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
		if docs != "":
			dirs.append(docs.path_join("SensorTester"))
	dirs.append(ProjectSettings.globalize_path("user://recordings"))
	return dirs
