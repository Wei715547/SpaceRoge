extends Node
## OpenAI Sound one-shots, edited and gain-staged offline. Debounce simultaneous impacts and
## vary the pitch per voice so repeated shots never bend an existing tail.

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
	if AudioServer.get_driver_name() != "Dummy" or OS.has_feature("movie"):
		_player.play()


func shutdown() -> void:
	# Give the audio thread time to release any voices still playing.
	if _player.playing:
		_player.stop()
		await get_tree().create_timer(0.08, true, false, true).timeout


func set_volume(level: float) -> void:
	_player.volume_linear = clampf(level, 0.0, 1.0)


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
