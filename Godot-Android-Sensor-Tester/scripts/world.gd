extends Control
## Main screen. Reads all data from the SensorHub autoload; the graph,
## spectrogram and recorder are independent components fed by the same hub.

## Channels offered in the spectrogram selector.
const SPECTRO_CHANNELS: Array[StringName] = [&"accel_mag", &"accel_x", &"accel_y", &"accel_z"]

@onready var ui_x: LabelNText = %AccX
@onready var ui_y: LabelNText = %AccY
@onready var ui_z: LabelNText = %AccZ
@onready var ui_mag: LabelNText = %AccMagnitude

@onready var ui_mag_x: LabelNText = %MagX
@onready var ui_mag_y: LabelNText = %MagY
@onready var ui_mag_z: LabelNText = %MagZ

@onready var ui_gyro_x: LabelNText = %GyroX
@onready var ui_gyro_y: LabelNText = %GyroY
@onready var ui_gyro_z: LabelNText = %GyroZ

@onready var ui_grav_x: LabelNText = %GravX
@onready var ui_grav_y: LabelNText = %GravY
@onready var ui_grav_z: LabelNText = %GravZ

@onready var lpf_checkbox: CheckBox = %LPFEnable
@onready var spectrogram: Spectrogram = %Spectrogram
@onready var spectro_channel: OptionButton = %SpectroChannel
@onready var btn_record: Button = %RecordButton
@onready var record_status: Label = %RecordStatus
@onready var btn_quit: Button = %QuitButton

# Low pass filter time constant, in seconds. Applies to the accelerometer
# labels only; the graph, spectrogram and recording use raw data.
# Larger = smoother but laggier. 0.16 s is about alpha = 0.1 at 60 FPS.
var lpf_time_constant: float = 0.16
var last_accel: Vector3 = Vector3.ZERO

var recorder := DataRecorder.new()


func _ready() -> void:
	btn_quit.pressed.connect(_quit)
	btn_record.toggled.connect(_on_record_toggled)

	for id in SPECTRO_CHANNELS:
		spectro_channel.add_item(String(id))
	spectro_channel.select(SPECTRO_CHANNELS.find(spectrogram.channel))
	spectro_channel.item_selected.connect(
		func(i: int) -> void: spectrogram.set_channel(SPECTRO_CHANNELS[i]))

	ui_x.set_sensor_name("Accelerometer X : ")
	ui_y.set_sensor_name("Accelerometer Y : ")
	ui_z.set_sensor_name("Accelerometer Z : ")
	ui_mag.set_sensor_name("Total Magnitude : ")

	ui_mag_x.set_sensor_name("Magnetometer X : ")
	ui_mag_y.set_sensor_name("Magnetometer Y : ")
	ui_mag_z.set_sensor_name("Magnetometer Z : ")

	ui_gyro_x.set_sensor_name("Gyroscope X : ")
	ui_gyro_y.set_sensor_name("Gyroscope Y : ")
	ui_gyro_z.set_sensor_name("Gyroscope Z : ")

	ui_grav_x.set_sensor_name("Gravity X : ")
	ui_grav_y.set_sensor_name("Gravity Y : ")
	ui_grav_z.set_sensor_name("Gravity Z : ")

	record_status.text = "Not recording"


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			recorder.flush()
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_WM_GO_BACK_REQUEST:
			recorder.stop()


func _quit() -> void:
	recorder.stop()
	get_tree().quit()


func _on_record_toggled(on: bool) -> void:
	if on:
		var err := recorder.start()
		if err != OK:
			record_status.text = "Error: %s" % error_string(err)
			btn_record.set_pressed_no_signal(false)
			return
		btn_record.text = "Stop recording"
	else:
		recorder.stop()
		btn_record.text = "Start recording"
		record_status.text = "Saved %d samples to\n%s" % [recorder.sample_count, recorder.path]


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("quit"):
		_quit()

	var raw_accel := SensorHub.latest_vector("accel")
	var filtered_accel: Vector3
	if lpf_checkbox.button_pressed:
		# Frame-rate independent alpha: alpha = 1 - e^(-dt / tau)
		var alpha := 1.0 - exp(-delta / lpf_time_constant)
		filtered_accel = last_accel.lerp(raw_accel, alpha)
	else:
		filtered_accel = raw_accel
	last_accel = filtered_accel

	var mag_data := SensorHub.latest_vector("mag")     # µT
	var gyro_data := SensorHub.latest_vector("gyro")   # rad/s
	var grav_data := SensorHub.latest_vector("grav")   # m/s²

	ui_x.update_value(filtered_accel.x)
	ui_y.update_value(filtered_accel.y)
	ui_z.update_value(filtered_accel.z)
	ui_mag.update_value(filtered_accel.length())

	ui_mag_x.update_value(mag_data.x)
	ui_mag_y.update_value(mag_data.y)
	ui_mag_z.update_value(mag_data.z)

	ui_gyro_x.update_value(gyro_data.x)
	ui_gyro_y.update_value(gyro_data.y)
	ui_gyro_z.update_value(gyro_data.z)

	ui_grav_x.update_value(grav_data.x)
	ui_grav_y.update_value(grav_data.y)
	ui_grav_z.update_value(grav_data.z)

	if recorder.is_recording():
		record_status.text = "Recording: %d samples\n%s" % [recorder.sample_count, recorder.path]
