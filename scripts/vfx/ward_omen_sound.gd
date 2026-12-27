extends RefCounted
## 청동 걸쇠가 풀리는 한 번의 낮은 충격음. 원정 진입 때만 합성한다.
## 전투 난수와 분리하고, 회피·전량 흡수·예고 취소에는 재생하지 않는다.

const RATE := 48000
const SECONDS := 0.166


static func make() -> AudioStreamWAV:
	var count := roundi(RATE * SECONDS)
	var data := PackedByteArray()
	data.resize(count * 2)
	var random := RandomNumberGenerator.new()
	random.seed = 7849
	var low := 0.0
	var previous := 0.0
	var soft := 0.0
	for i in count:
		var t := float(i) / RATE
		var grain := random.randf_range(-1.0, 1.0)
		low = lerpf(low, grain, 0.26)
		soft = lerpf(soft, low, 0.064)
		var click := (grain - previous) * 0.065 * exp(-t * 280.0)
		var latch := low * (0.58 * exp(-t * 64.0) + 0.36 * exp(-absf(t - 0.019) * 340.0))
		latch += soft * 0.25 * exp(-t * 32.0)
		previous = grain
		var body := 0.37 * sin(TAU * (94.0 * t + 0.86 * (1.0 - exp(-t * 164.0)))) * exp(-t * 28.0)
		var rim := 0.135 * sin(TAU * 397.0 * t) * exp(-t * 45.0)
		rim += 0.08 * sin(TAU * 1226.0 * t) * exp(-t * 48.0)
		rim += 0.068 * sin(TAU * 3172.0 * t) * exp(-t * 74.0)
		var tail := maxf(0.0, t - 0.018)
		rim += 0.076 * sin(TAU * 1854.0 * tail) * exp(-tail * 37.0)
		var env := smoothstep(0.0, 0.00055, t) * (1.0 - smoothstep(0.13, SECONDS, t))
		data.encode_s16(i * 2, roundi(clampf((body + rim + click + latch) * env, -0.96, 0.96) * 32767.0))
	var sound := AudioStreamWAV.new()
	sound.resource_name = "ward_omen_break"
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = data
	return sound
