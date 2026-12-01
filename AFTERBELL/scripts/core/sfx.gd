## Sound library + playback helpers (autoload "Sfx").
## Loads every WAV under res://audio once; variations named name_0..name_N are picked
## at random with slight pitch changes so repeated sounds never feel mechanical.
extends Node

var streams := {}      # base name -> Array[AudioStream]

func _ready() -> void:
	_buses()
	_scan("res://audio")
	Settings.changed.connect(_apply_volumes)
	_apply_volumes()

func _buses() -> void:
	for n in ["Music", "SFX", "Ambience"]:
		if AudioServer.get_bus_index(n) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, n)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	# large-room reverb used by the gym, assembly hall and stairwells
	if AudioServer.get_bus_index("Reverb") == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "Reverb")
		AudioServer.set_bus_send(i, "SFX")
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.8
		rv.damping = 0.4
		rv.wet = 0.35
		AudioServer.add_bus_effect(i, rv)

func _apply_volumes() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(max(0.0001, Settings.get_v("master"))))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(max(0.0001, Settings.get_v("music"))))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(max(0.0001, Settings.get_v("sfx"))))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambience"), linear_to_db(max(0.0001, Settings.get_v("music"))))

func _scan(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_scan(dir_path + "/" + sub)
	for f in dir.get_files():
		var file := f.trim_suffix(".import").trim_suffix(".remap")
		if not file.ends_with(".wav") and not file.ends_with(".ogg"):
			continue
		var stream: AudioStream = load(dir_path + "/" + file)
		if stream == null:
			continue
		var base := file.get_basename()
		var parts := base.rsplit("_", true, 1)
		if parts.size() == 2 and parts[1].is_valid_int():
			base = parts[0]
		if not streams.has(base):
			streams[base] = []
		if not streams[base].has(stream):
			streams[base].append(stream)

func get_stream(name: String) -> AudioStream:
	if not streams.has(name) or streams[name].is_empty():
		return null
	var arr: Array = streams[name]
	return arr[randi() % arr.size()]

func play(name: String, db := 0.0, bus := "SFX") -> void:
	var s := get_stream(name)
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	p.bus = bus
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func play_at(name: String, pos: Vector3, db := 0.0, max_dist := 30.0, bus := "SFX") -> void:
	var s := get_stream(name)
	var scene := get_tree().current_scene
	if s == null or scene == null or not scene is Node3D:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = db
	p.max_distance = max_dist
	p.unit_size = 4.0
	p.attenuation_filter_cutoff_hz = 6000.0
	p.attenuation_filter_db = -18.0
	p.pitch_scale = randf_range(0.93, 1.07)
	p.bus = bus
	scene.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)

## Looping player attached to a node (ambience, hums).
func loop(name: String, parent: Node, db := -10.0, positional := false, bus := "Ambience") -> Node:
	var s := get_stream(name)
	if s == null:
		return null
	if s is AudioStreamWAV:
		s = s.duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	var p: Node
	if positional:
		var p3 := AudioStreamPlayer3D.new()
		p3.max_distance = 18.0
		p3.unit_size = 3.0
		p = p3
	else:
		p = AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	p.bus = bus
	p.autoplay = true
	parent.add_child(p)
	return p
