extends Node3D
class_name EnvironmentLighting3D

## TASK-3D-VIS-001-3 Environment / Lighting Prototype.
## Top-down stylized low-poly look의 최소 environment/lighting 레이어.
## world3d.tscn(world_root_3d.gd)은 Foundation 소유라 수정하지 않고, 이 신규
## scene을 World Root 위에 add_child로 얹는다(camera_controller_3d와 동일 방식).
## Main World wiring은 TASK-3D-INT-001이 수행한다(INTEGRATION_NOTE_VIS.md 참조).
##
## - WorldEnvironment + DirectionalLight3D(sun/moon 1등)만 사용한다.
##   과도한 bloom/fog/post-processing 금지(태스크 요구)를 코드로 고정한다:
##   fog/volumetric_fog/ssil/sdfgi/adjustment는 항상 off, glow는 2026-12-23부터 이펙트 전용 약한 번짐(문턱 1.0),
##   tonemap은 LINEAR(stylized 저채도 억제 없음)다.
##   통합(2026-10-27): SSAO만 약하게 켠다. 건물·나무·절벽 밑에 접지 그림자가 없어 물체가 바닥에
##   떠 보이던 문제(참고작 비교)를 해결하는 최소한의 처리다. 색감은 바꾸지 않는다.
## - GameTime 진행률에 따라 TIME_KEYS의 조명을 보간한다.
##   프리셋 모드에서는 GameTime.phase_changed에 맞춰 PRESETS를 적용한다.
## - Shadow: DirectionalLight3D.shadow_enabled 상시 on. orthographic top-down
##   카메라에 맞게 SHADOW_ORTHOGONAL 단일 분할 + max distance로 overview까지
##   커버한다. 그림자가 지형/건물 가독성을 개선하는지는 HUMAN_CHECK 항목이다.
## - Ambient: AMBIENT_SOURCE_COLOR로 직접 제어한다. NIGHT는 어둡지만
##   유닛/길이 읽히도록 ambient energy를 유지한다(top-down 가독성 우선).

## GameTime.Phase(DAY=0, NIGHT=1)와 순서를 맞춘 로컬 미러. autoload 식별자는
## const 초기화에 쓸 수 없으므로 프리셋 키는 이 enum으로 고정한다.
enum Phase { DAY, NIGHT }

## 그림자 커버 거리(unit). min_zoom 0.4에서 세로 가시 범위 약 202 unit까지
## 덮이도록 설정한다(카메라 controller의 zoom clamp 기준).
const SHADOW_MAX_DISTANCE := 220.0
## 접지 그림자(SSAO) 세기: 건물·나무 밑만 살짝 어둡게.
const SSAO_RADIUS := 1.0
const SSAO_INTENSITY := 1.2

const NIGHT_LIGHT_ENERGY := 0.407
const NIGHT_LIGHT_COLOR := Color(0.68, 0.77, 1.0)
const NIGHT_AMBIENT_COLOR := Color(0.434, 0.505, 0.658)
const NIGHT_AMBIENT_ENERGY := 0.788

## DAY/NIGHT 고정 look. 2027-01-02: 두 문의 도시 승인 그림의 빛.
## sun_rotation_degrees: (pitch, yaw, roll). pitch = 태양 고도(음수 = 하늘 방향),
## yaw는 화면상 그림자 방향을 결정한다(기존 캡처 도구 관례 -50/-35를 DAY 기본으로 승계).
const PRESETS := {
	# 통합(2026-10-27): 참고작(Thronefall·Northgard)처럼 해를 낮춰 그림자를 길고 진하게, 햇빛은 따뜻하게,
	# 그늘(ambient)은 푸르게 해서 절벽·건물의 높이와 방향이 위에서도 읽히게 한다.
	Phase.DAY: {
		"sun_rotation_degrees": Vector3(-47.5, 36.0, 0.0),
		"sun_energy": 1.58,
		"sun_color": Color(1.0, 0.946, 0.849),
		"ambient_color": Color(0.632, 0.693, 0.776),
		"ambient_energy": 0.76,
		"background_color": Color(0.58, 0.72, 0.84),
	},
	# 통합(2026-10-27): 픽셀 렌더(toon·밝기 단계화)에서는 기존 밤 값이 거의 검게 뭉개져 달빛 수준으로 올렸다.
	# 건물·길의 형태는 달빛으로, 따뜻한 강조는 횃불·창문 점광원(NightLights3D)으로 만든다.
	Phase.NIGHT: {
		"sun_rotation_degrees": Vector3(-55.0, 25.0, 0.0),
		"sun_energy": NIGHT_LIGHT_ENERGY,
		"sun_color": NIGHT_LIGHT_COLOR,
		"ambient_color": NIGHT_AMBIENT_COLOR,
		"ambient_energy": NIGHT_AMBIENT_ENERGY,
		"background_color": Color(0.05, 0.07, 0.12),
	},
}

## ── 2026-11-23 시간 따라 빛 바뀌기(사용자: 아침 → 점심 → 해질녘 → 저녁이 실시간으로 보이게) ──
## 한 바퀴(낮 0~0.5, 밤 0.5~1) 위의 열쇠 지점 사이를 부드럽게 섞는다. 그림은 그대로, 해 각도·색·그늘·하늘색만 바뀐다.
## 해는 동쪽 낮은 곳(긴 그림자)에서 떠 한낮에 높아지고(짧은 그림자) 서쪽 낮은 곳으로 진다.
## 오후(0.375)와 밤 한가운데(0.58~0.94)는 각각 DAY/NIGHT 프리셋과 일치한다.
## [t, 해 각도(pitch,yaw,roll), 햇빛 세기, 햇빛 색, 그늘 색, 그늘 세기, 하늘색]
const TIME_KEYS := [
	[0.00, Vector3(-14.0, 84.0, 0.0), 1.05, Color(1.0, 0.74, 0.6), Color(0.62, 0.58, 0.70), 0.66, Color(0.86, 0.68, 0.64)],   # 새벽·아침놀
	[0.09, Vector3(-34.0, 56.0, 0.0), 1.40, Color(1.0, 0.89, 0.76), Color(0.61, 0.66, 0.77), 0.72, Color(0.66, 0.74, 0.84)],  # 아침
	[0.16, Vector3(-47.5, 36.0, 0.0), 1.58, Color(1.0, 0.946, 0.849), Color(0.632, 0.693, 0.776), 0.76, Color(0.60, 0.76, 0.90)],  # 한낮
	[0.375, Vector3(-47.5, 36.0, 0.0), 1.58, Color(1.0, 0.946, 0.849), Color(0.632, 0.693, 0.776), 0.76, Color(0.58, 0.72, 0.84)],  # 오후(DAY 프리셋)
	[0.47, Vector3(-15.0, 8.0, 0.0), 1.05, Color(1.0, 0.68, 0.46), Color(0.60, 0.54, 0.62), 0.66, Color(0.92, 0.56, 0.36)],  # 해질녘
	[0.52, Vector3(-24.0, 14.0, 0.0), 0.48, Color(0.78, 0.60, 0.86), Color(0.46, 0.45, 0.62), 0.72, Color(0.26, 0.18, 0.32)],   # 저녁
	[0.58, Vector3(-55.0, 25.0, 0.0), NIGHT_LIGHT_ENERGY, NIGHT_LIGHT_COLOR, NIGHT_AMBIENT_COLOR, NIGHT_AMBIENT_ENERGY, Color(0.05, 0.07, 0.12)],  # 밤(NIGHT 프리셋)
	[0.94, Vector3(-55.0, 25.0, 0.0), NIGHT_LIGHT_ENERGY, NIGHT_LIGHT_COLOR, NIGHT_AMBIENT_COLOR, NIGHT_AMBIENT_ENERGY, Color(0.05, 0.07, 0.12)],
	[1.00, Vector3(-14.0, 84.0, 0.0), 1.05, Color(1.0, 0.74, 0.6), Color(0.62, 0.58, 0.70), 0.66, Color(0.86, 0.68, 0.64)],   # 다음 새벽
]
## false면 낮·밤 두 프리셋만 쓴다(프리셋 고정 검사용).
var follow_time_of_day := true

@onready var _world_environment: WorldEnvironment = $WorldEnvironment
@onready var _sun: DirectionalLight3D = $SunLight


func _ready() -> void:
	add_to_group("environment_3d")
	GameTime.phase_changed.connect(_on_phase_changed)
	_apply_postfx_budget()
	_apply_shadow_config()
	_on_phase_changed(GameTime.get_phase(), GameTime.get_day_number())


func _process(_delta: float) -> void:
	if follow_time_of_day:
		apply_time_of_day(_cycle_now())


## 한 바퀴에서 지금 위치: 0 = 새벽, 0.5 = 해 진 순간, 1 = 다음 새벽.
func _cycle_now() -> float:
	var p := clampf(GameTime.get_phase_progress(), 0.0, 1.0)
	return p * 0.5 if GameTime.get_phase() == GameTime.Phase.DAY else 0.5 + p * 0.5


## 한 바퀴 위치 t(0~1)의 빛을 적용한다.
func apply_time_of_day(t: float) -> void:
	t = clampf(t, 0.0, 1.0)
	var i := 0
	while i < TIME_KEYS.size() - 2 and t > float(TIME_KEYS[i + 1][0]):
		i += 1
	var a: Array = TIME_KEYS[i]
	var b: Array = TIME_KEYS[i + 1]
	var span := maxf(float(b[0]) - float(a[0]), 0.0001)
	var w := smoothstep(0.0, 1.0, clampf((t - float(a[0])) / span, 0.0, 1.0))
	_sun.rotation_degrees = (a[1] as Vector3).lerp(b[1], w)
	_sun.light_energy = lerpf(a[2], b[2], w)
	_sun.light_color = (a[3] as Color).lerp(b[3], w)
	var env := get_environment()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = (a[4] as Color).lerp(b[4], w)
	env.ambient_light_energy = lerpf(a[5], b[5], w)
	env.background_color = (a[6] as Color).lerp(b[6], w)


## 그림자 설정. orthographic top-down 카메라에는 단일 분할 SHADOW_ORTHOGONAL이
## 대응하며, phase와 무관하게 상시 유지된다(NIGHT에서도 실루엣 가독성 제공).
func _apply_shadow_config() -> void:
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = SHADOW_MAX_DISTANCE
	# 통합(2026-10-27): 픽셀 화면에서는 부드러운 그림자 필터가 디더링 얼룩으로 보여 딱딱한 가장자리로 둔다.
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	_sun.shadow_blur = 0.0
	# 그림자를 완전히 검게 두지 않아 부드러운 깊이감만 남긴다.
	_sun.shadow_opacity = 0.85


## post-processing 예산 고정(태스크 금지 항목의 코드화).
## LINEAR tonemap 외의 색감 재해석을 하지 않아 stylized low-poly 원색을 유지한다.
func _apply_postfx_budget() -> void:
	var env := get_environment()
	env.background_mode = Environment.BG_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	# 2026-12-23 사용자 선택(비교안 "약"): 밝기 1을 넘는 스킬 이펙트만 번지게 한다. 건물·풀·UI는 문턱 아래라 그대로다.
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.0
	env.glow_hdr_scale = 2.0
	env.glow_bloom = 0.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for i in 7:
		env.set_glow_level(i, 1.0 if i in [2, 3, 4] else 0.0)
	env.glow_intensity = 0.45
	env.glow_strength = 0.9
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	env.ssao_enabled = true
	env.ssao_radius = SSAO_RADIUS
	env.ssao_intensity = SSAO_INTENSITY
	# 반지름을 좁혀 큰 건물 옆 디더링 얼룩 없이 바로 밑만 어둡게 한다.
	env.ssao_power = 1.6
	env.ssao_detail = 0.0
	env.ssao_sharpness = 0.98
	env.ssil_enabled = false
	env.sdfgi_enabled = false
	env.adjustment_enabled = false


func _on_phase_changed(phase: int, _day_number: int) -> void:
	if follow_time_of_day:
		apply_time_of_day(_cycle_now())
	else:
		apply_phase(phase)


## phase(GameTime.Phase 값)에 대응하는 기본 look을 적용한다.
## 알 수 없는 값은 현재 상태를 유지한다(기본 look 훼손 방지).
func apply_phase(phase: int) -> void:
	if not PRESETS.has(phase):
		return
	var preset: Dictionary = PRESETS[phase]
	_sun.rotation_degrees = preset["sun_rotation_degrees"]
	_sun.light_energy = preset["sun_energy"]
	_sun.light_color = preset["sun_color"]
	var env := get_environment()
	env.background_color = preset["background_color"]
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = preset["ambient_color"]
	env.ambient_light_energy = preset["ambient_energy"]


func is_night() -> bool:
	return GameTime.get_phase() == GameTime.Phase.NIGHT


func get_sun_light() -> DirectionalLight3D:
	return _sun


func get_world_environment() -> WorldEnvironment:
	return _world_environment


func get_environment() -> Environment:
	return _world_environment.environment
