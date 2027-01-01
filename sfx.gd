extends Node

# Autoload. Every sound effect is synthesised into a PCM buffer at boot, so the
# game still ships with zero audio files. Each entry is a short waveform sweep
# with an envelope — the same trick a chiptune sound chip used.
#
# Sfx.play("jump") from anywhere. A small round-robin pool of players means
# overlapping hits do not cut each other off.

const RATE := 22050
const VOICES := 12

var _bank: Dictionary = {}
var _players: Array = []
var _next: int = 0
var _muted: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.bus = "Master"
		add_child(p)
		_players.append(p)

	# name              dur   from    to    wave     noise decay  gain
	_bank["jump"]        = _synth(0.13, 320.0, 760.0, "square", 0.00, 2.4, 0.30)
	_bank["land"]        = _synth(0.09, 240.0, 90.0,  "square", 0.35, 3.6, 0.24)
	_bank["swing"]       = _synth(0.11, 900.0, 260.0, "saw",    0.55, 3.0, 0.22)
	_bank["charged"]     = _synth(0.26, 260.0, 980.0, "saw",    0.20, 1.6, 0.30)
	_bank["charge_full"] = _synth(0.12, 700.0, 1180.0,"sine",   0.00, 2.0, 0.22)
	_bank["hit"]         = _synth(0.09, 420.0, 160.0, "square", 0.45, 3.4, 0.30)
	_bank["boss_hit"]    = _synth(0.16, 150.0, 70.0,  "square", 0.30, 2.6, 0.34)
	_bank["hurt"]        = _synth(0.28, 440.0, 110.0, "square", 0.15, 2.0, 0.32)
	_bank["death"]       = _synth(0.38, 520.0, 60.0,  "saw",    0.50, 1.8, 0.30)
	_bank["pickup"]      = _arp([660.0, 880.0, 1320.0], 0.07, "square", 0.26)
	_bank["memory"]      = _arp([523.0, 659.0, 784.0, 1046.0], 0.11, "sine", 0.30)
	_bank["dash"]        = _synth(0.16, 180.0, 900.0, "saw",    0.60, 2.2, 0.24)
	_bank["recall"]      = _synth(0.45, 120.0, 620.0, "sine",   0.10, 1.2, 0.34)
	_bank["ui_move"]     = _synth(0.05, 520.0, 620.0, "square", 0.00, 2.0, 0.18)
	_bank["ui_select"]   = _arp([523.0, 784.0], 0.07, "square", 0.24)
	_bank["ui_deny"]     = _synth(0.18, 200.0, 120.0, "square", 0.10, 2.4, 0.24)
	_bank["glitch"]      = _synth(0.20, 900.0, 120.0, "square", 0.85, 1.6, 0.20)


# One swept tone with an exponential decay envelope.
func _synth(dur: float, f0: float, f1: float, wave: String,
		noise: float, decay: float, gain: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0

	for i in range(n):
		var t := float(i) / float(n)
		var f: float = lerpf(f0, f1, t)
		phase += TAU * f / float(RATE)

		var s := 0.0
		match wave:
			"square":
				s = 1.0 if sin(phase) > 0.0 else -1.0
			"saw":
				s = fmod(phase / TAU, 1.0) * 2.0 - 1.0
			_:
				s = sin(phase)
		if noise > 0.0:
			s = lerpf(s, randf_range(-1.0, 1.0), noise)

		var env := pow(1.0 - t, decay)
		var v := int(clampf(s * env * gain, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)

	return _wav(data)


# A little run of notes, for pickups and the memory sting.
func _arp(notes: Array, per: float, wave: String, gain: float) -> AudioStreamWAV:
	var n := int(per * notes.size() * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var step := int(per * RATE)

	for i in range(n):
		var idx := mini(i / maxi(step, 1), notes.size() - 1)
		var f: float = notes[idx]
		phase += TAU * f / float(RATE)

		var s := 1.0 if sin(phase) > 0.0 else -1.0
		if wave == "sine":
			s = sin(phase)

		var local := float(i % maxi(step, 1)) / float(maxi(step, 1))
		var env := pow(1.0 - local, 1.6) * pow(1.0 - float(i) / float(n), 0.6)
		var v := int(clampf(s * env * gain, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)

	return _wav(data)


func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


func play(sound: String, pitch_jitter: float = 0.06) -> void:
	if _muted or not _bank.has(sound):
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _bank[sound]
	# A touch of pitch variance stops repeated hits sounding like a machine.
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


func set_muted(v: bool) -> void:
	_muted = v
