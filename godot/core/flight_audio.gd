extends Node

# Port of the original game's oscillator envelopes and score-driven sequence.
const ROOTS := [110.0, 123.47, 98.0, 130.81]
const SCALE := [1.0, 1.1892, 1.3348, 1.4983, 1.7818, 2.0]
const MIX_RATE := 22050
const CACHE_LIMIT := 64

var enabled := true
var volume := 1.0
var score := 0
var beat := 0
var music := false
var voices: Array[AudioStreamPlayer] = []
var voice_index := 0
var cache := {}
var timer: Timer


func _ready() -> void:
	for index in 8:
		var player := AudioStreamPlayer.new()
		voices.append(player)
		add_child(player)
	timer = Timer.new()
	timer.one_shot = true
	timer.timeout.connect(_beat)
	add_child(timer)


func start_music() -> void:
	if not enabled:
		return
	beat = 0
	music = true
	timer.start(0.12)


func stop_music() -> void:
	music = false
	if timer != null:
		timer.stop()
	for index in range(1, voices.size()):
		voices[index].stop()


func ping(frequency: float, duration: float, wave: String) -> void:
	_tone(frequency, duration, wave, 0.055, true)


func _beat() -> void:
	if not music or not enabled:
		return
	var root: float = ROOTS[floori(score / 6.0) % ROOTS.size()]
	var seconds := 60.0 / (68.0 + minf(72.0, score * 1.45))
	var step := floori(score / 3.0)
	if beat % 4 == 0:
		_tone(root, seconds * 3.4, "sine", 0.012)
	if beat % 2 == 0:
		_tone(root / 2.0, seconds * 1.5, "triangle", 0.018)
	if score >= 4:
		_tone(root * SCALE[(beat + step) % SCALE.size()], seconds * 1.1, "sine", 0.009)
	if score >= 10 and beat % 2 == 1:
		_tone(root * 4.0, 0.035, "square", 0.0045)
	if score >= 18 and beat % 4 == 2:
		_tone(root * SCALE[4], seconds * 2.2, "triangle", 0.007)
	if score >= 30:
		_tone(root * 2.0 * SCALE[(beat * 2 + 1) % SCALE.size()], 0.06, "sine", 0.005, false, seconds * 0.35)
	beat = (beat + 1) % 32
	timer.start(seconds)


func _tone(frequency: float, duration: float, wave: String, gain: float, sfx := false, delay := 0.0) -> void:
	if not enabled or volume <= 0.0 or voices.is_empty():
		return
	var length := maxi(1, roundi(duration * MIX_RATE))
	var silence := roundi(delay * MIX_RATE)
	var key := "%s/%d/%d/%d" % [wave, roundi(frequency * 100.0), length, silence]
	if not cache.has(key):
		var samples := PackedByteArray()
		samples.resize((length + silence) * 2)
		var attack := mini(roundi(0.018 * MIX_RATE), length - 1)
		var envelope := 0.001
		var attack_step := pow(1000.0, 1.0 / maxi(1, attack))
		var decay_step := pow(0.001, 1.0 / maxi(1, length - attack))
		for index in length:
			var phase := fposmod(frequency * index / MIX_RATE, 1.0)
			var amplitude := sin(phase * TAU)
			match wave:
				"triangle":
					amplitude = 1.0 - 4.0 * absf(phase - 0.5)
				"square":
					amplitude = 1.0 if phase < 0.5 else -1.0
				"sawtooth":
					amplitude = phase * 2.0 - 1.0
			envelope *= attack_step if index < attack else decay_step
			samples.encode_s16((index + silence) * 2, roundi(amplitude * envelope * 32760.0))
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = MIX_RATE
		stream.data = samples
		if cache.size() >= CACHE_LIMIT:
			cache.erase(cache.keys()[0])
		cache[key] = stream
	var voice := voices[0] if sfx else voices[1 + voice_index]
	if not sfx:
		voice_index = (voice_index + 1) % (voices.size() - 1)
	voice.stream = cache[key]
	voice.volume_db = linear_to_db(gain * volume)
	voice.play()
