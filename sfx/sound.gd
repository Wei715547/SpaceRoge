extends Node
## OpenAI Sound loops and one-shots, edited and gain-staged offline.

const MUSIC := {
	"menu": preload("res://sfx/music/menu.ogg"),
	"battle": preload("res://sfx/music/battle.ogg"),
	"boss": preload("res://sfx/music/boss.ogg"),
}
const FADE_SECONDS := .65

# [sample, minimum interval in ms, random pitch variation]
const CUES := {
	"hover":   [preload("res://sfx/hover.wav"), 55, 0.0],
	"click":   [preload("res://sfx/click.wav"), 35, 0.0],
	"buy":     [preload("res://sfx/buy.wav"), 65, 0.0],
	"deny":    [preload("res://sfx/deny.wav"), 160, 0.0],
	"start":   [preload("res://sfx/start.wav"), 200, 0.0],
	"charge":  [preload("res://sfx/charge.wav"), 240, 0.0],
	"barrage": [preload("res://sfx/barrage.wav"), 100, 0.045],
	"shoot":   [preload("res://sfx/shoot.wav"), 45, 0.065],
	"hit":     [preload("res://sfx/hit.wav"), 65, 0.145],
	"break":   [preload("res://sfx/break.wav"), 85, 0.13],
	"gem":     [preload("res://sfx/gem.wav"), 55, 0.03],
	"dash":    [preload("res://sfx/dash.wav"), 200, 0.045],
	"impact":  [preload("res://sfx/impact.wav"), 130, 0.095],
	"bomb":    [preload("res://sfx/bomb.wav"), 260, 0.04],
	"death":   [preload("res://sfx/death.wav"), 320, 0.0],
	"over":    [preload("res://sfx/over.wav"), 440, 0.0],
	"ready":   [preload("res://sfx/ready.wav"), 230, 0.0],
}

var track := ""
var _music: Dictionary[String, AudioStreamPlayer] = {}
var _gain: Dictionary[String, float] = {}
var _music_volume := .5
var _player := AudioStreamPlayer.new()
var _rng := RandomNumberGenerator.new()
var _last: Dictionary[String, int] = {}
var _gem_pitch := 1.0


func _init() -> void:
	var pool := AudioStreamPolyphonic.new()
	pool.polyphony = 12
	_player.stream = pool
	add_child(_player)


func _ready() -> void:
	set_process(false)
	if AudioServer.get_driver_name() != "Dummy" or OS.has_feature("movie"):
		_player.play()
		for id: String in MUSIC:
			var voice := AudioStreamPlayer.new()
			voice.stream = MUSIC[id]
			voice.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
			voice.volume_linear = 0.
			add_child(voice)
			_music[id] = voice
			_gain[id] = 0.


func play_music(id: String) -> void:
	if id == track:
		return
	track = id
	if _music.is_empty():
		return
	if id != "" and not _music[id].playing:
		_music[id].play()
	set_process(true)


func _process(dt: float) -> void:
	# Keep the fade independent of the sliders. A second change during a
	# transition can reverse it from the current mix without a volume jump.
	var fading := false
	for id: String in _music:
		var target := 1. if id == track else 0.
		_gain[id] = move_toward(_gain[id], target, dt / FADE_SECONDS)
		_music[id].volume_linear = _gain[id] * _music_volume
		if _gain[id] == 0. and _music[id].playing:
			_music[id].stop()
		if _gain[id] != target:
			fading = true
	set_process(fading)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			for id: String in _music:
				_music[id].stream_paused = true
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			for id: String in _music:
				_music[id].stream_paused = false


func shutdown() -> void:
	# Give the audio thread time to release any voices still playing.
	set_process(false)
	for id: String in _music:
		_music[id].stop()
	if _player.playing:
		_player.stop()
		await get_tree().create_timer(0.08, true, false, true).timeout


func set_levels(music: float, sfx: float) -> void:
	_player.volume_linear = sfx
	_music_volume = music
	for id: String in _music:
		_music[id].volume_linear = _gain[id] * music


func play(id: String, pitch_scale := 1., gain_db := 0.) -> void:
	if not CUES.has(id) or _player.volume_linear <= 0.0 or not _player.playing:
		return
	var spec: Array = CUES[id]
	var now := Time.get_ticks_msec()
	var elapsed := now - int(_last.get(id, -1000))
	if elapsed < spec[1]:
		return
	_last[id] = now
	var pitch := 1.0 + _rng.randf_range(-spec[2], spec[2])
	if id == "gem":
		_gem_pitch = minf(1.33, _gem_pitch + 0.06) if elapsed < 360 else 1.0
		pitch *= _gem_pitch
	var voices := _player.get_stream_playback() as AudioStreamPlaybackPolyphonic
	voices.play_stream(spec[0], 0.0, gain_db, pitch*pitch_scale)
