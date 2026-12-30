extends RefCounted

const SPLIT := 0.144
const SOUND := "skill_shield"
var pieces := {}
var audio: Node
var input := {}
var last := {}
var reserve: AudioStreamPlayer
var last_fill := -1

# One cache per AudioManager. No audio nodes are added until a capped hit lands.
static func for_tree(tree: SceneTree):
	var manager := tree.root.get_node_or_null("AudioManager")
	if manager == null or not manager.has_method("_streams_for"):
		return null
	if not manager.has_meta(&"_bar_shield_cue"):
		var cue = new()
		cue.warm(manager)
		manager.set_meta(&"_bar_shield_cue", cue)
	return manager.get_meta(&"_bar_shield_cue")

func warm(manager: Node) -> void:
	audio = manager
	var rate := int(AudioServer.get_mix_rate())
	for stream: AudioStream in manager._streams_for(SOUND):
		var decoder := stream.instantiate_playback()
		decoder.start()
		var pcm := decoder.mix_audio(1.0, roundi(stream.get_length() * rate))
		decoder.stop()
		var cut := roundi(SPLIT * rate)
		if pcm.size() <= cut:
			continue
		var wind := _clip(pcm, rate, 0, cut, pcm.size())
		var thump := _clip(pcm, rate, cut, pcm.size(), pcm.size() - cut)
		pieces[stream] = [wind, thump]

func _clip(pcm: PackedVector2Array, hz: int, start: int, end: int, length: int) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(length * 4)
	var fade := maxf(4.0, hz * 0.001)
	for i in range(start, end):
		var gain := clampf(float(mini(i - start, end - 1 - i)) / fade, 0.0, 1.0)
		var lr := pcm[i] * (32767.0 * gain)
		bytes.encode_s16((i-start)*4, clampi(roundi(lr.x), -32768, 32767))
		bytes.encode_s16((i-start)*4+2, clampi(roundi(lr.y), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = hz
	wav.data = bytes
	return wav

# play_id creates and starts its player synchronously. Replace only this swing's
# selected stream before play(), preserving pitch, pan and random selection.
func listen() -> void:
	input = {}
	audio.child_entered_tree.connect(_prepare)

func _prepare(node: Node) -> void:
	if node is AudioStreamPlayer and pieces.has(node.stream) and input.is_empty():
		input = split(node)

func split(player: AudioStreamPlayer) -> Dictionary:
	var original := player.stream
	if not pieces.has(original):
		return {}
	var halves: Array = pieces[original]
	player.stream = halves[0]
	last = {"id":original.resource_path.get_file(), "voice":weakref(player),
		"wind":halves[0], "hit":halves[1], "played":false, "pitch":player.pitch_scale}
	return last

func finish_listening(origin: Vector3) -> Callable:
	audio.child_entered_tree.disconnect(_prepare)
	var cue := input
	input = {}
	if cue.is_empty():
		# A merged bash may share the first bash's player, never an unrelated skill.
		if audio.last_skip_reason == "merged" and not last.is_empty():
			var voice = last.voice.get_ref()
			if is_instance_valid(voice) and audio._id_frame.get(SOUND, {}).get("player") == voice:
				cue = last
		else:
			cue = if_saturated(origin, audio.last_skip_reason)
	if cue.is_empty():
		return Callable()
	return strike.bind(cue)

# No new random draw or eviction on either cap. Keep all other skip policies.
func if_saturated(origin: Vector3, reason: String) -> Dictionary:
	if reason not in ["voices", "max"] or pieces.is_empty() or not is_instance_valid(audio):
		return {}
	var data := SoundBank.get_def(SOUND)
	var uv: Vector2 = audio._screen_position(origin)
	var outside: float = audio._outside(uv)
	var bus := str(data.bus)
	if bus == "SFX" and int(data.pri) != SoundBank.PRI_HIGH:
		var requested: String = audio.PAN_BUSES[clampi(floori(uv.x * 5.0), 0, 4)]
		if audio.bus_exists(requested):
			bus = requested
	var distance_db := lerpf(0.0, audio.OFFSCREEN_MIN_DB, clampf(outside / audio.OFFSCREEN_SKIP, 0.0, 1.0))
	if outside > audio.OFFSCREEN_SKIP:
		distance_db = audio.OFFSCREEN_MIN_DB - 6.0
	var clip: AudioStream = pieces.keys()[0]
	return {"id":clip.resource_path.get_file(),"reserve":true,"reason":reason,"hit":pieces[clip][1],
		"played":false, "pitch":1.0,"db":float(data.db)+distance_db,"bus":bus}

func _fill(cue: Dictionary, parent: Node) -> bool:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.get_tree().paused:
		return false
	if last_fill == Engine.get_process_frames() or (is_instance_valid(reserve) and reserve.playing):
		return false
	if not is_instance_valid(reserve):
		reserve = AudioStreamPlayer.new()
		reserve.name = "ShieldContact"
		reserve.process_mode = Node.PROCESS_MODE_PAUSABLE
		reserve.max_polyphony = 1
		parent.add_child(reserve)
	reserve.stream = cue.hit
	reserve.bus = cue.bus
	reserve.volume_db = cue.db
	reserve.pitch_scale = cue.pitch
	reserve.play()
	last_fill = Engine.get_process_frames()
	cue.played = true
	return true

func strike(cue: Dictionary) -> bool:
	if cue.is_empty() or cue.played:
		return false
	if cue.get("reserve", false):
		var scene := audio.get_tree().current_scene
		return _fill(cue, scene if scene != null else audio)
	var player := cue.voice.get_ref() as AudioStreamPlayer
	if not is_instance_valid(player) or not player.is_inside_tree() or player.is_queued_for_deletion() or player.stream != cue.wind:
		return false
	cue.played = true
	player.stop()
	player.stream = cue.hit
	player.play()
	return true
