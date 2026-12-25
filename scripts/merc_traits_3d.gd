extends RefCounted

## 용병 특성(2026-12-24, 기획 D:/game-art/traits-20261224/SPEC.md). 규칙·숫자·확률은 모두 이 파일에 있고, 다른 파일은 짧게 부르기만 한다.
## - 처음 2개(좋음 1 + 장단점이나 나쁨 1)는 고용 전에 정해지고, 게임을 하며 최대 2개가 더 생긴다.
## - 용병 데이터에는 문자열·숫자 meta로만 남겨 저장 코드가 그대로 싣는다: traits(타고난 것), traits_gained(생긴 것),
##   traits_lost(치료로 비운 자리 수), trait_events(오늘 겪은 일), trait_fed(오늘 먹은 정도), cure_trait·cure_days(입원).
## - 전장 유닛(용병·망령)과 던전 전투의 유닛은 traits 사전을 들고 다닌다. 특성 이름은 true, 밑줄로 시작하는 칸은 그 전투의 상태다.
## - 난수는 모두 게임 번호(MercCandidates.game_seed)·날짜·용병 id로 정한다. 저장을 다시 불러와도 같은 결과가 나온다.
## - 오토로드는 /root에서 찾는다(이름을 바로 쓰면 --script 검사에서 저장까지 깨진다).

const BORN := "traits"
const GAINED := "traits_gained"
const LOST := "traits_lost"
const EVENTS := "trait_events"
const FED := "trait_fed"
const CURE := "cure_trait"
const CURE_DAYS := "cure_days"
const TEAR := "forgotten_tear"
const TEAR_NAME := "잊힌 이의 눈물"

## id: [이름, 갈래(good 좋음 · mixed 장단점 · bad 나쁨), 한 줄 설명]
const TRAITS := {
	"tough": ["강인함", "good", "맞아도 피해를 덜 받습니다"],
	"quick_heal": ["빠른 회복", "good", "다친 몸이 남보다 일찍 낫습니다"],
	"night_eyes": ["밤눈이 밝음", "good", "어두워도 멀리서 적을 알아채고 먼저 공격합니다"],
	"guardian": ["감싸는 사람", "good", "옆의 다친 동료 대신 맞습니다"],
	"hunter_eye": ["사냥꾼의 눈", "good", "다친 적을 먼저 노려 마무리합니다"],
	"brave": ["용감함", "good", "체력이 낮아지면 오히려 더 세게 싸웁니다"],
	"bloodthirst": ["피에 굶주림", "mixed", "적을 잡을 때마다 빨라지지만, 쫓다가 자리를 벗어납니다"],
	"loner": ["외톨이", "mixed", "곁에 다른 용병이 없으면 강하고, 뭉치면 약합니다"],
	"brawler": ["싸움꾼", "mixed", "가까운 적에게 강하고, 탑이나 성벽 위에서는 약합니다"],
	"rapid": ["난사광", "mixed", "빨리 쏘지만 덜 맞습니다"],
	"careful": ["신중한 사수", "mixed", "정확하고 강하게 쏘지만 느립니다"],
	"glutton": ["대식가", "mixed", "잘 먹은 날은 강하지만 식량을 두 배로 먹습니다"],
	"conspicuous": ["눈에 띔", "mixed", "적이 먼저 노립니다. 단단한 용병이면 동료를 지켜 줍니다"],
	"frail": ["약골", "bad", "조금만 다쳐도 약해지고 느려집니다"],
	"sleepyhead": ["늦잠꾸러기", "bad", "밤이 시작돼도 늦게 나옵니다"],
	"clumsy": ["덤벙댐", "bad", "공격이 가끔 빗나갑니다"],
	"sticky": ["손버릇이 나쁨", "bad", "던전에서 가져온 골드를 가끔 슬쩍합니다"],
	"last_stand": ["끝까지 버팀", "good", "쓰러질 공격을 밤마다 한 번 버팁니다"],
	"coward": ["겁쟁이", "bad", "많이 다치면 밤마다 한 번 잠깐 도망칩니다"],
	"reckless": ["몸을 안 사림", "mixed", "공격이 강해지지만 더 다칩니다"],
	"giant_slayer": ["거인 사냥꾼", "good", "정예와 보스에게 강합니다"],
	"arrogant": ["자만함", "bad", "강한 적에게 먼저 달려듭니다"],
	"ghost_hunter": ["망령 사냥꾼", "good", "망령에게 강하고 먼저 노립니다"],
	"ghost_fear": ["망령 공포증", "bad", "망령에게 약하고 피하려 합니다"],
	"fire_proof": ["불에 익숙함", "good", "불에 덜 다칩니다"],
	"fire_fear": ["불 공포증", "bad", "불에 더 다치고 불을 쓰는 적을 피합니다"],
	"pyromaniac": ["방화광", "mixed", "공격이 가끔 불을 붙이지만, 엉뚱한 곳에 붙기도 합니다"],
	"calm": ["침착함", "good", "적에게 둘러싸일수록 덜 다칩니다"],
	"nightmare": ["악몽에 시달림", "bad", "가끔 아침에 피로가 덜 풀립니다"],
}
const FIRST_GOOD := ["tough", "quick_heal", "night_eyes", "guardian", "hunter_eye", "brave"]
const FIRST_OTHER := ["bloodthirst", "loner", "brawler", "rapid", "careful", "glutton", "conspicuous", "frail", "sleepyhead", "clumsy", "sticky"]
const ARCHER_ONLY := ["rapid", "careful"]
## 함께 가질 수 없는 짝.
const CLASH := [["brave", "coward"], ["brave", "frail"], ["tough", "frail"], ["tough", "reckless"], ["rapid", "careful"], ["careful", "clumsy"],
	["guardian", "loner"], ["ghost_hunter", "ghost_fear"], ["fire_proof", "fire_fear"], ["pyromaniac", "fire_fear"], ["calm", "nightmare"]]
## 레전더리는 처음 2개가 캐릭터마다 정해져 있다. 뒤 네 명은 아직 고용 목록에 없다(외형이 정해지면 열쇠만 맞춘다).
const LEGENDS := {
	"navy_musketeer": ["night_eyes", "careful"], "immortal_knight": ["guardian", "conspicuous"], "kardin_blade": ["brave", "bloodthirst"],
	"legend_harna": ["tough", "brawler"], "legend_neb": ["hunter_eye", "loner"], "legend_orbin": ["night_eyes", "rapid"], "legend_noxia": ["brave", "loner"],
}
## 오늘 겪은 일 → 생길 수 있는 특성.
const CAUSES := {
	"brink": ["last_stand", "coward", "reckless"],
	"boss": ["giant_slayer", "arrogant"],
	"ghost": ["ghost_hunter", "ghost_fear"],
	"fire": ["fire_proof", "fire_fear", "pyromaniac"],
	"loss": ["calm", "nightmare"],
}

## ── 조정할 숫자 ──
const N := {
	"discount": 0.83,          # 나쁜 특성이 있으면 고용비
	"third": 0.25, "fourth": 0.12,   # 일을 겪은 용병에게 특성이 생길 확률(세 번째, 네 번째)
	"common": 0.3,             # 다른 용병이 이미 가진 특성이 뽑힐 비율
	"tough": 0.85, "bed": 1.5, "morning": 0.2,   # 강인함 피해, 빠른 회복(병상 배율, 아침에 더 낫는 비율)
	"night_sight": 36.0, "sight": 26.0, "hunt_sight": 34.0, "proud_sight": 40.0,
	"cover_near": 4.5, "cover_ally": 0.5, "cover_self": 0.35, "cover_wait": 1.0,   # 감싸기: 거리, 동료 체력, 내 체력, 쉬는 시간
	"finish": 1.25, "finish_below": 0.5,
	"brave": 1.3, "brave_below": 0.4,
	"thirst": 0.06, "thirst_max": 5, "thirst_sec": 8.0,
	"alone": 1.25, "crowded": 0.88, "near": 8.0,
	"brawl": 1.2, "brawl_near": 4.5, "high": 0.75,
	"rapid_wait": 0.7, "rapid_miss": 0.2, "careful": 1.35, "careful_wait": 1.3,
	"fed": 1.12, "hungry": 0.88, "extra_food": 2,
	"lure": 5.0,
	"frail": 0.8, "frail_speed": 0.85, "frail_below": 0.6,
	"nap": 25.0, "nap_window": 5.0,
	"clumsy": 0.12,
	"steal_chance": 0.35, "steal": 0.15,
	"stand": 2.0, "flee_below": 0.3, "flee": 5.0, "flee_run": 40.0, "flee_speed": 1.3,
	"reckless": 1.2, "reckless_hurt": 1.15,
	"giant": 1.25, "ghost": 1.3, "ghost_weak": 0.75, "ghost_hurt": 1.2,
	"fire_less": 0.5, "fire_more": 1.3, "spark": 0.15, "spark_dot": 0.25, "spark_sec": 3.0, "stray": 0.35,
	"calm": 0.7, "calm_foes": 3, "calm_near": 6.0,
	"bad_dream": 0.3, "dream_fatigue": 0.85,
	"brink_below": 0.12, "hurt_share": 0.3, "loss_near": 8.0,   # 겪은 일: 남은 체력, 그날 밤 잃은 체력, 동료와의 거리
	"tear": 0.2, "cure_gold": 60, "cure_gold_level": 20,
	"ghost_steal_gold": 15, "ghost_steal_food": 8, "ghost_run": 12.0, "dread_near": 10.0, "dread": 1.2,
}
const DEEPEST := "ne_crypt"   # 눈물은 지금 가장 깊은 던전의 보스만 떨군다
const FIRE_LOOKS := ["flame_imp"]
const TICK := 0.3
const COVERS := &"trait_guardians"
const COLORS := {"good": "a9d878", "mixed": "ffd27a", "bad": "ff9d8c"}        # 어두운 판
const INK := {"good": "3d7a2c", "mixed": "7a3412", "bad": "a3301f"}           # 종이

static var burning := false     # 지금 들어가는 피해가 화상이다(rune_burn_3d.gd가 켠다)
static var _covering := false   # 대신 맞는 중에는 또 넘기지 않는다


# ── 정하기 ───────────────────────────────────────────────────

static func dice(parts: Array) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d|%s" % [MercCandidates.game_seed, "|".join(PackedStringArray(parts.map(func(p): return str(p))))]).hash()
	return rng


## 처음 특성 2개. 같은 게임의 같은 용병이면 언제 불러도 같다.
static func born(id: String, look: String, merc_class: int) -> Array:
	if LEGENDS.has(look):
		return LEGENDS[look].duplicate()
	var rng := dice(["born", id, look])
	var good: String = FIRST_GOOD[rng.randi() % FIRST_GOOD.size()]
	var rest := FIRST_OTHER.filter(func(t): return fits(t, [good], merc_class))
	return [good, rest[rng.randi() % rest.size()]]


## 이 특성들에 하나를 더해도 되는가(직업, 어긋나는 짝, 중복).
static func fits(id: String, have: Array, merc_class: int) -> bool:
	if id in have or (id in ARCHER_ONLY and merc_class != MercenaryData.MercClass.ARCHER):
		return false
	return not CLASH.any(func(pair): return id in pair and have.any(func(h): return h != id and h in pair))


static func is_bad(id: String) -> bool:
	return TRAITS[id][1] == "bad"


static func price(cost: int, ids: Array) -> int:
	return roundi(cost * N.discount) if ids.any(is_bad) else cost


static func _ids(m: MercenaryData, key: String) -> Array:
	return Array(str(m.get_meta(key, "")).split(",", false)).filter(func(t): return TRAITS.has(t)) if m != null else []


static func gained(m: MercenaryData) -> Array:
	return _ids(m, GAINED)


static func of(m: MercenaryData) -> Array:
	return _ids(m, BORN) + gained(m)


## 특성이 없는 용병(예전 저장, 시작 용병)에게 처음 특성을 준다. 결과가 정해져 있어 저장 전에 다시 열어도 같다.
static func ensure(m: MercenaryData) -> void:
	if m != null and not m.has_meta(BORN):
		m.set_meta(BORN, ",".join(PackedStringArray(born(m.id, MercSprite3D.look_for(m.id), m.merc_class))))


## 전투에서 들고 다닐 사전. 특성이 없는 병사는 빈 사전.
static func set_of(m: MercenaryData) -> Dictionary:
	var out := {}
	for id in of(m):
		out[id] = true
	if out.has("glutton"):
		out["_fed"] = int(m.get_meta(FED, 0))
	return out


static func parse(raw: String) -> Dictionary:
	var out := {}
	for id in raw.split(",", false):
		if TRAITS.has(id):
			out[id] = true
	return out


static func raw_of(m: MercenaryData) -> String:
	return ",".join(PackedStringArray(of(m)))


static func names(ids: Array) -> String:
	return " · ".join(PackedStringArray(ids.map(func(t): return TRAITS[t][0])))


static func hint(id: String) -> String:
	return "%s: %s" % [TRAITS[id][0], TRAITS[id][2]]


static func kit(unit: Variant) -> Dictionary:
	if typeof(unit) == TYPE_DICTIONARY:
		return unit.get("traits", {})
	if not is_instance_valid(unit):
		return {}
	if unit.has_method("get_elite"):   # 감시탑·마력탑 위의 정예
		return set_of(unit.get_elite())
	var t: Variant = unit.get("traits")
	return t if t is Dictionary else {}


# ── 능력치 ───────────────────────────────────────────────────

## 상대와 상관없는 공격 배율. hp = 남은 체력 비율, near = 곁의 다른 용병 수(-1 = 따지지 않음), high = 탑이나 성벽 위.
static func power(k: Dictionary, hp: float, near: int, high: bool) -> float:
	var f := 1.0
	if k.has("brave") and hp < N.brave_below:
		f *= N.brave
	if k.has("frail") and hp < N.frail_below:
		f *= N.frail
	if k.has("loner") and near >= 0:
		f *= N.alone if near == 0 else (N.crowded if near >= 2 else 1.0)
	if k.has("careful"):
		f *= N.careful
	if k.has("reckless"):
		f *= N.reckless
	if k.has("brawler") and high:
		f *= N.high
	if k.has("glutton"):
		f *= {1: N.fed, -1: N.hungry}.get(k.get("_fed", 0), 1.0)
	return f


## 공격 간격 배율(작을수록 빠르다).
static func wait(k: Dictionary) -> float:
	return (N.rapid_wait if k.has("rapid") else 1.0) * (N.careful_wait if k.has("careful") else 1.0)


static func _hp(unit: Variant) -> float:
	if typeof(unit) == TYPE_DICTIONARY:
		return float(unit.hp) / maxf(1.0, float(unit.max_hp))
	return float(unit.current_hp) / maxf(1.0, float(Runes3D.Combat.full_hp(unit)))


static func _is_ghost(unit: Variant) -> bool:
	return unit.get("kind") == "wraith" if typeof(unit) == TYPE_DICTIONARY else is_instance_valid(unit) and unit.is_in_group("ghosts_3d")


static func _is_big(unit: Variant) -> bool:
	if typeof(unit) == TYPE_DICTIONARY:
		return unit.get("must_defeat", false) or unit.has("special")
	return str(unit.get_meta("tier", "")) in ["elite", "boss"]


## 불로 때리는 쪽인가.
static func _is_fire(unit: Variant) -> bool:
	if typeof(unit) == TYPE_DICTIONARY:
		return unit.get("special", {}).get("element", "") == "fire"
	if not is_instance_valid(unit):
		return false
	var look := str(unit.get("sprite_look")) if unit is EnemyActor3D else str(unit.get("_vfx_look"))
	if _is_ghost(unit):
		look = unit.merc_look
	return look in FIRE_LOOKS or ElementSkills3D.element_of_look(look) == "fire"


## 때리는 쪽 배율: 상대에 따라 달라지는 것. 용병의 공격력에는 power가 이미 들어 있어 여기서는 탑·망령·던전만 더 곱한다.
static func edge(by: Variant, at: Variant, battle: DungeonPanelBattle = null) -> float:
	var k := kit(by)
	if k.is_empty():
		return 1.0
	var f := 1.0
	if typeof(by) == TYPE_DICTIONARY:
		f = power(k, _hp(by), battle.party.filter(func(p): return p.alive).size() - 1, false)
	elif by.has_method("get_elite"):
		f = power(k, 1.0, -1, true)
	elif not by is MercenaryActor3D:
		f = float(k.get("_power", 1.0))
	if k.has("hunter_eye") and _hp(at) < N.finish_below:
		f *= N.finish
	if k.has("giant_slayer") and (_is_big(at) or (by is GhostActor3D and at == _strongest(by))):
		f *= N.giant
	if _is_ghost(at):
		f *= (N.ghost if k.has("ghost_hunter") else 1.0) * (N.ghost_weak if k.has("ghost_fear") else 1.0)
	if k.has("brawler") and (by.get("front", false) if typeof(by) == TYPE_DICTIONARY else not by.has_method("get_elite") \
			and WorldCoords3D.distance_xz(by.global_position, at.global_position) <= N.brawl_near):
		f *= N.brawl
	return f


## 맞는 쪽 배율. by = 때린 쪽(모르면 null), foes = 둘러싼 적 수를 아는 경우(던전).
static func guard(unit: Variant, by: Variant = null, foes := -1) -> float:
	var k := kit(unit)
	if k.is_empty():
		return 1.0
	if float(k.get("_stand", 0.0)) > 0.0:
		return 0.0
	var f := 1.0
	if k.has("tough"):
		f *= N.tough
	if k.has("reckless"):
		f *= N.reckless_hurt
	if k.has("ghost_fear") and _is_ghost(by) and not _is_ghost(unit):
		f *= N.ghost_hurt
	if k.has("calm") and (foes if foes >= 0 else _foes_near(unit)) >= N.calm_foes:
		f *= N.calm
	if (k.has("fire_proof") or k.has("fire_fear")) and (burning or _is_fire(by)):
		f *= N.fire_less if k.has("fire_proof") else N.fire_more
	return f


static func _foes_near(unit: Node3D) -> int:
	var group := "mercenaries_3d" if unit is EnemyActor3D else "enemies_3d"
	return Runes3D._near(unit.get_tree(), group, unit.global_position, N.calm_near, null, 99).size()


## 평타가 빗나가는가(덤벙댐, 난사광). 던전과 밤 전투가 함께 쓴다.
static func fumbles(unit: Variant, roll: Callable) -> bool:
	var k := kit(unit)
	var hit: float = (1.0 - N.clumsy if k.has("clumsy") else 1.0) * (1.0 - N.rapid_miss if k.has("rapid") else 1.0)
	return hit < 1.0 and roll.call() >= hit


# ── 밤 전투: 용병과 망령 ─────────────────────────────────────

static func start(actor: MercenaryActor3D) -> void:
	actor.traits = set_of(actor.merc_data)
	if actor.traits.has("guardian"):
		actor.add_to_group(COVERS)
	if actor.traits.has("sleepyhead") and actor.is_in_group("mercenaries_3d"):
		var time := actor.get_node_or_null("/root/GameTime")
		if time != null and time.get_phase() == time.Phase.NIGHT and time.get_phase_elapsed() < N.nap_window:
			actor.traits["_nap"] = N.nap
	refresh(actor)


## 매 틱. 무거운 계산은 TICK마다 한 번만 한다.
static func tick(unit: Node3D, delta: float) -> void:
	var k: Dictionary = unit.traits
	if k.is_empty():
		return
	for key in ["_stand", "_cover", "_cover_said", "_thirst_left"]:
		if k.has(key):
			k[key] -= delta
			if k[key] <= 0.0:
				k.erase(key)
				if key == "_thirst_left":
					k.erase("_thirst")
	if unit is GhostActor3D:
		_tick_ghost(unit, k, delta)
	k["_left"] = float(k.get("_left", 0.0)) - delta
	if k["_left"] <= 0.0:
		k["_left"] = TICK
		refresh(unit)
		if unit is MercenaryActor3D:
			_moods(unit, k)


static func refresh(unit: Node3D) -> void:
	var k: Dictionary = unit.traits
	if k.is_empty() or not unit.is_inside_tree():
		return
	var hp := _hp(unit)
	var ghost := unit is GhostActor3D
	var near := -1
	if k.has("loner"):
		near = unit.get_tree().get_nodes_in_group("ghosts_3d" if ghost else "mercenaries_3d").filter(func(o):
			return o != unit and o.get("alive") and not o.traits.is_empty() and WorldCoords3D.distance_xz(o.global_position, unit.global_position) <= N.near).size()
	k["_near"] = near
	var rush: float = 1.0 + N.thirst * int(k.get("_thirst", 0))
	k["_power"] = power(k, hp, near, unit.get("on_wall") == true)
	k["_wait"] = wait(k) / rush
	k["_speed"] = (N.frail_speed if k.has("frail") and hp < N.frail_below else 1.0) * (N.flee_speed if k.has("_flee") else 1.0) * rush
	if ghost:
		for o in unit.get_tree().get_nodes_in_group("ghosts_3d"):   # 망령 공포증은 뒤집혀 곁의 망령을 강하게 한다
			if o != unit and o.alive and o.traits.has("ghost_fear") and WorldCoords3D.distance_xz(o.global_position, unit.global_position) <= N.dread_near:
				k["_power"] *= N.dread
				break


## 특성이 일하기 시작하는 순간을 알리고, 자만한 용병은 강한 적으로 표적을 바꾼다.
static func _moods(unit: MercenaryActor3D, k: Dictionary) -> void:
	var hp := _hp(unit)
	if k.has("brave") and hp < N.brave_below:
		_once(unit, "_brave", "용감함!", "good")
	if k.has("frail") and hp < N.frail_below:
		_once(unit, "_weak", "힘이 빠짐", "bad")
	if k.has("loner") and k["_near"] == 0 and unit._target != null:
		_once(unit, "_alone", "혼자가 편해", "good")
	if k.has("arrogant") and not unit.drafted and unit._focus_target == null and unit.state in [MercenaryActor3D.MercState.IDLE, MercenaryActor3D.MercState.MOVE_TO_TARGET, MercenaryActor3D.MercState.ATTACK]:
		if unit._target == null or not is_instance_valid(unit._target) or not _is_big(unit._target):
			var big: Node = unit._resolve_priority_target()
			if big != null and _is_big(big):
				unit._target = big
				unit._state_to(MercenaryActor3D.MercState.MOVE_TO_TARGET)
				_once(unit, "_proud", "덤벼라!", "bad")


## 알아채는 거리.
static func sight(actor: MercenaryActor3D) -> float:
	var k := actor.traits
	var far: float = N.night_sight if k.has("night_eyes") else N.sight
	if k.has("_thirst"):
		far = maxf(far, N.hunt_sight)
	return maxf(far, N.proud_sight) if k.has("arrogant") else far


## 표적 점수에 더하는 값(낮을수록 먼저 노린다).
static func bias(actor: MercenaryActor3D, e: Node) -> float:
	var k := actor.traits
	var score := -N.lure as float if e is GhostActor3D and e.traits.has("conspicuous") else 0.0
	if k.is_empty():
		return score
	if k.has("hunter_eye") and _hp(e) < 0.7:
		score -= 16.0 * (1.0 - _hp(e))
	if k.has("giant_slayer") and _is_big(e):
		score -= 8.0
	if k.has("arrogant"):
		if _is_big(e):
			score -= 60.0
		elif WorldCoords3D.distance_xz(actor.global_position, e.global_position) > maxf(N.sight, actor._attack_range()):
			return INF   # 멀리까지 쫓는 것은 강한 적뿐
	if _is_ghost(e):
		score += (-10.0 if k.has("ghost_hunter") else 0.0) + (14.0 if k.has("ghost_fear") else 0.0)
	if k.has("fire_fear") and _is_fire(e):
		score += 14.0
	if k.has("guardian"):
		var prey: Variant = e.get("_target")
		if is_instance_valid(prey) and prey is MercenaryActor3D and prey != actor and _hp(prey) < N.cover_ally:
			score -= 12.0
	return score


const LURE_MAX: float = N.lure + 14.0   # lure()가 줄 수 있는 가장 큰 값. 이보다 멀면 적이 계산하지 않는다


## 적이 이 용병을 얼마나 가깝게 치는가(클수록 먼저 노린다).
static func lure(m: Node, by: EnemyActor3D) -> float:
	var out: float = N.lure if m is MercenaryActor3D and m.traits.has("conspicuous") else 0.0
	if by is GhostActor3D and (by.traits.has("giant_slayer") or by.traits.has("arrogant")) and m == _strongest(by):
		out += 14.0
	return out


## 우리 중 가장 강한 용병(공격력, 같으면 id).
static func _strongest(ghost: Node) -> Node:
	var best: Node = null
	for m in ghost.get_tree().get_nodes_in_group("mercenaries_3d"):
		if m is MercenaryActor3D and m.alive and not m.traits.is_empty() \
				and (best == null or [m.merc_data.attack_damage, m.merc_data.id] > [best.merc_data.attack_damage, best.merc_data.id]):
			best = m
	return best


## 맞기 직전: 곁의 감싸는 사람이 대신 맞으면 0, 아니면 특성을 곱한 피해. 용병과 망령(적)이 함께 쓴다.
static func hit(unit: Node3D, amount: int, by: Variant) -> int:
	if unit is MercenaryActor3D and by != null and not _covering and not unit.traits.has("guardian") \
			and (unit.current_hp - amount) < Runes3D.Combat.full_hp(unit) * N.cover_ally:
		for g in unit.get_tree().get_nodes_in_group(COVERS):
			if g.alive and not g.traits.has("_cover") and g.on_wall == unit.on_wall and _hp(g) > N.cover_self \
					and WorldCoords3D.distance_xz(g.global_position, unit.global_position) <= N.cover_near:
				g.traits["_cover"] = N.cover_wait
				if not g.traits.has("_cover_said"):
					g.traits["_cover_said"] = 6.0
					say(g, "내가 막는다!", "good")
				g._face_yaw(atan2(-(by.global_position.x - g.global_position.x), -(by.global_position.z - g.global_position.z)), 1.0)
				_covering = true
				g._receive_hp(amount, null, by)
				_covering = false
				return 0
	var f := guard(unit, by) * (edge(by, unit) if by != null else 1.0)
	return amount if f == 1.0 else (0 if f == 0.0 else maxi(1, roundi(amount * f)))


## 체력이 깎인 직후(아직 쓰러지기 전): 버티기, 도망, 그날 겪은 일.
static func wounded(unit: Node3D, amount: int, by: Variant) -> void:
	var k: Dictionary = unit.traits
	if k.is_empty():
		return
	if unit.current_hp <= 0 and k.has("last_stand") and not k.has("_stood"):
		k["_stood"] = true
		k["_stand"] = N.stand
		unit.current_hp = 1
		say(unit, "끝까지 버팀!", "good")
	if unit.current_hp <= 0:
		return
	var hp := _hp(unit)
	if unit is GhostActor3D:
		if (k.has("coward") and hp < N.flee_below and not k.has("_fled")) or (k.has("fire_fear") and (burning or _is_fire(by)) and not k.has("_burnt")):
			k["_burnt" if hp >= N.flee_below or not k.has("coward") else "_fled"] = true
			unit.start_panic(N.flee, true)
			say(unit, "도망친다", "bad")
		return
	if k.has("coward") and hp < N.flee_below and not k.has("_fled") and not unit.on_wall:
		k["_fled"] = true
		k["_flee"] = N.flee
		unit._target = null
		unit._has_nav_dest = false
		k["_flee_to"] = _away_from(unit, by)
		refresh(unit)
		say(unit, "으악!", "bad")
	if hp <= N.brink_below:
		note(unit.merc_data, "brink")
	for cause in ["ghost", "fire"]:
		if (_is_ghost(by) if cause == "ghost" else burning or _is_fire(by)):
			k["_by_" + cause] = int(k.get("_by_" + cause, 0)) + amount
			if k["_by_" + cause] >= N.hurt_share * unit.merc_data.max_hp:
				note(unit.merc_data, cause)


static func _away_from(actor: MercenaryActor3D, by: Variant) -> Vector3:
	var roster := actor.get_tree().get_first_node_in_group("mercenary_roster_3d")
	var home: Vector3 = roster.get_safe_rally() if roster != null else actor.defense_point
	var dir := (home - actor.global_position).slide(Vector3.UP)
	if dir.length() < 4.0 and is_instance_valid(by) and by is Node3D:
		dir = (actor.global_position - by.global_position).slide(Vector3.UP)
	return actor.global_position + dir.normalized() * N.flee_run


## 늦잠과 겁쟁이의 도망. 이 틱의 행동을 여기서 끝냈으면 true.
static func busy(actor: MercenaryActor3D, delta: float) -> bool:
	var k := actor.traits
	if k.has("_nap"):
		return _doze(actor, k, delta)
	if not k.has("_flee"):
		return false
	k["_flee"] -= delta
	if k["_flee"] > 0.0 and WorldCoords3D.distance_xz(actor.global_position, k["_flee_to"]) > 1.5 and actor._move_towards(k["_flee_to"], delta):
		return true
	k.erase("_flee")   # 다 달아났거나 길이 막히면 돌아서서 싸운다
	refresh(actor)
	actor._has_nav_dest = false
	if not actor.drafted and actor.state != MercenaryActor3D.MercState.RETREAT:
		actor._state_to(MercenaryActor3D.MercState.RETURN_TO_DEFENSE_ZONE)
	return false


## 늦잠: 마을 안에서 자다가 늦게 나선다. 플레이어가 명령하거나 맞으면 바로 깬다.
static func _doze(actor: MercenaryActor3D, k: Dictionary, delta: float) -> bool:
	if not k.has("_bed"):
		k["_bed"] = true
		var roster := actor.get_tree().get_first_node_in_group("mercenary_roster_3d")
		if roster != null and roster.get_actor(actor.merc_data.id) == actor:
			actor.global_position = roster.get_safe_rally()
		say(actor, "쿨쿨...", "bad", N.nap)
	k["_nap"] -= delta
	actor.velocity = Vector3.ZERO
	if k["_nap"] > 0.0 and not actor.drafted and actor._focus_target == null and actor.current_hp >= int(k.get_or_add("_nap_hp", actor.current_hp)) \
			and not actor.state in [MercenaryActor3D.MercState.REGROUP, MercenaryActor3D.MercState.RETREAT]:
		return true
	k.erase("_nap")
	say(actor, "늦었다!", "bad")
	if actor.state in [MercenaryActor3D.MercState.IDLE, MercenaryActor3D.MercState.ACQUIRE_TARGET]:
		actor._state_to(MercenaryActor3D.MercState.RETURN_TO_DEFENSE_ZONE)
	return false


## 적이나 용병이 쓰러지는 순간. by = 마지막으로 때린 쪽.
static func felled(by: Variant, victim: Node3D) -> void:
	if victim is MercenaryActor3D and not victim.traits.is_empty():
		for m in victim.get_tree().get_nodes_in_group("mercenaries_3d"):
			if m is MercenaryActor3D and m != victim and m.alive and not m.traits.is_empty() \
					and WorldCoords3D.distance_xz(m.global_position, victim.global_position) <= N.loss_near:
				note(m.merc_data, "loss")
	var k := kit(by)
	if k.is_empty():
		return
	if str(victim.get_meta("tier", "")) == "boss":
		note(by.get_elite() if by.has_method("get_elite") else by.get("merc_data"), "boss")
	if k.has("bloodthirst") and not by.has_method("get_elite"):
		k["_thirst"] = mini(int(k.get("_thirst", 0)) + 1, N.thirst_max)
		k["_thirst_left"] = N.thirst_sec
		if k["_thirst"] == 3:
			say(by, "더, 더!", "mixed")
		refresh(by)


## 방화광: 평타가 가끔 불을 붙인다. 그중 일부는 엉뚱한 곳에 붙는다.
static func spark(by: Node3D, at: Node3D) -> void:
	if not kit(by).has("pyromaniac") or randf() >= N.spark:
		return
	var dot := maxi(1, roundi(Runes3D.Combat.might(by) * N.spark_dot))
	if randf() >= N.stray:
		Runes3D.burn(at, dot, N.spark_sec)
		return
	var spot := by.global_position + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(2.0, 5.0)
	say(by, "앗, 거기가 아닌데", "bad")
	MercenaryActor3D.SKILL_FX.Contact.burst(by.get_parent(), spot + Vector3.UP * 0.6, "fire", 1.6)
	var group := "mercenaries_3d" if by is EnemyActor3D else "enemies_3d"
	for e in Runes3D._near(by.get_tree(), group, spot, 1.6, null, 3):
		Runes3D.burn(e, dot, N.spark_sec)


static func _once(unit: Node3D, key: String, text: String, tone: String) -> void:
	if not unit.traits.has(key):
		unit.traits[key] = true
		say(unit, text, tone)


## 머리 위에 잠깐 뜨는 짧은 말. 특성이 일하는 순간을 알아보게 한다.
static func say(unit: Node3D, text: String, tone: String, seconds := 1.6) -> void:
	if not unit.is_inside_tree():
		return
	if unit is EnemyActor3D:
		unit._show_intent(text, Color(COLORS[tone]), seconds, true)
		return
	var label := unit.get_node_or_null("TraitCue") as Label3D
	if label == null:
		label = Label3D.new()
		label.name = "TraitCue"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.alpha_cut = Label3D.ALPHA_CUT_DISCARD   # 픽셀 후처리는 불투명 패스만 읽는다(EnemyActor3D._show_intent와 같음)
		label.font_size = 48
		label.outline_size = 10
		label.outline_modulate = Color(0.05, 0.03, 0.02)
		label.pixel_size = 0.026
		label.position = Vector3.UP * (MercModel3D.HEIGHT * 1.25 + 1.0)
		unit.add_child(label)
	label.text = text
	label.modulate = Color(COLORS[tone])
	label.show()
	var serial := int(label.get_meta("serial", 0)) + 1
	label.set_meta("serial", serial)
	unit.get_tree().create_timer(seconds, false).timeout.connect(_hush.bind(weakref(label), serial))


static func _hush(ref: WeakRef, serial: int) -> void:
	var label := ref.get_ref() as Label3D
	if label != null and label.get_meta("serial") == serial:
		label.hide()


# ── 망령 ─────────────────────────────────────────────────────

## 생전 특성을 물려받는다(add_child 전). 간격처럼 변하지 않는 것은 여기서 한 번만 곱한다.
static func haunt(ghost: GhostActor3D, raw: String) -> void:
	ghost.traits = parse(raw)
	ghost.attack_interval *= wait(ghost.traits)


static func _tick_ghost(ghost: GhostActor3D, k: Dictionary, delta: float) -> void:
	if k.has("_thirst"):
		ghost._attack_cd = maxf(0.0, ghost._attack_cd - delta * N.thirst * k["_thirst"])
	# 역할과 무리가 없는 적은 EnemyActor3D가 도망 시간을 줄이지 않는다.
	if ghost._panic_left > 0.0 and ghost.role < 0 and ghost.pack == null:
		ghost._panic_left -= delta
		if ghost._panic_left <= 0.0:
			ghost._fleeing = false
			ghost._has_nav_dest = false
			if ghost.state == EnemyActor3D.EnemyState.HOLD:
				ghost.state = EnemyActor3D.EnemyState.MOVE


## 대식가와 손버릇이 나쁜 망령: 처음 친 순간 식량이나 금화를 조금 훔쳐 달아난다.
static func snatch(ghost: GhostActor3D) -> void:
	var k := ghost.traits
	var res := ghost.get_node_or_null("/root/VillageResources")
	if res == null or k.has("_loot") or not (k.has("glutton") or k.has("sticky")):
		return
	var haul := {}
	if k.has("sticky") and res.get_amount("gold") > 0:
		haul["gold"] = mini(N.ghost_steal_gold, res.get_amount("gold"))
	if k.has("glutton"):
		for id in res.FOOD_DEFS:
			if res.get_food(id) > 0:
				haul[id] = mini(N.ghost_steal_food, res.get_food(id))
				break
	if haul.is_empty() or not res.apply_transaction(haul, {}).ok:
		return
	k["_loot"] = haul
	ghost.start_panic(N.ghost_run, true)
	say(ghost, "훔쳐 달아난다", "bad", 4.0)
	tell(ghost.get_tree(), "%s의 망령이 %s 훔쳐 달아납니다. 쓰러뜨리면 되찾습니다" % [ghost.display_name, josa(_goods(res, haul), "을", "를")], true)


static func give_back(ghost: GhostActor3D) -> void:
	var haul: Dictionary = ghost.traits.get("_loot", {})
	var res := ghost.get_node_or_null("/root/VillageResources")
	if haul.is_empty() or res == null:
		return
	ghost.traits.erase("_loot")
	for id in haul:
		res.add(id, haul[id])
	tell(ghost.get_tree(), "훔쳐 간 %s 되찾았습니다" % josa(_goods(res, haul), "을", "를"), false)


## 식량은 화면 위쪽과 같은 단위(몇 인분)로 적는다.
static func _goods(res: Node, haul: Dictionary) -> String:
	return ", ".join(PackedStringArray(haul.keys().map(func(id): return "골드 %d" % haul[id] if id == "gold" else "식량 %d" % (haul[id] * res.get_food_efficiency(id)))))


## 망령 이름표 아래에 특성을 작게 적는다(한 줄에 둘).
static func tag(name_label: Label3D, ids: Array) -> void:
	var small := name_label.duplicate() as Label3D
	small.name = "TraitLabel"
	small.text = names(ids.slice(0, 2)) + ("\n" + names(ids.slice(2)) if ids.size() > 2 else "")
	small.pixel_size *= 0.62
	small.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	name_label.get_parent().add_child(small)


# ── 겪은 일과 아침 ───────────────────────────────────────────

static func note(m: MercenaryData, cause: String) -> void:
	if m == null or not m.has_meta(BORN):
		return
	var seen := str(m.get_meta(EVENTS, ""))
	if not cause in seen.split(",", false):
		m.set_meta(EVENTS, cause if seen == "" else seen + "," + cause)


## 아침에 한 번(VillageCare). 저장보다 먼저 돌고, 겪은 일은 여기서 지운다.
static func morning(tree: SceneTree, mercs: Array, day: int) -> void:
	_eat(tree, mercs)
	for m in mercs:
		if of(m).has("quick_heal"):
			MercCare3D.heal(m, N.morning)
		if of(m).has("nightmare") and dice(["dream", day, m.id]).randf() < N.bad_dream and MercCare3D.fatigue(m) >= 1.0:
			m.set_meta(MercCare3D.FATIGUE, N.dream_fatigue)
			tell(tree, "%s 악몽을 꾸어 피로가 덜 풀렸습니다" % josa(m.display_name, "이", "가"), false)
		_heal_day(tree, m)
	var won := awaken(mercs, day)
	if not won.is_empty():
		var id: String = won.id
		tell(tree, "%s 어젯밤 일로 %s 얻었습니다" % [josa(won.merc.display_name, "이", "가"), josa("'%s'" % TRAITS[id][0], "을", "를")], is_bad(id))


## 어제 일을 겪은 용병 중 하룻밤에 한 명까지 특성이 생긴다. {merc, id} 또는 빈 사전.
static func awaken(mercs: Array, day: int) -> Dictionary:
	var waiting: Array = []
	for m in mercs:
		var causes := Array(str(m.get_meta(EVENTS, "")).split(",", false))
		if m.has_meta(EVENTS):
			m.remove_meta(EVENTS)
		var open := 2 - gained(m).size() - int(m.get_meta(LOST, 0))
		if not causes.is_empty() and open > 0 and m.alive:
			var rng := dice(["awaken", day, m.id])
			var chance: float = N.third if open == 2 else N.fourth
			if rng.randf() < chance:
				waiting.append([rng.randf(), m, causes])
	waiting.sort_custom(func(a, b): return a[0] < b[0])
	for entry in waiting:
		var m: MercenaryData = entry[1]
		var id := _choose(m, entry[2], mercs, dice(["which", day, m.id]))
		if id != "":
			m.set_meta(GAINED, ",".join(PackedStringArray(gained(m) + [id])))
			return {"merc": m, "id": id}
	return {}


static func _choose(m: MercenaryData, causes: Array, mercs: Array, rng: RandomNumberGenerator) -> String:
	var have := of(m)
	var worn := {}
	for other in mercs:
		if other != m and other.alive:
			worn.merge(set_of(other))
	var pool: Array = []
	var weights := PackedFloat32Array()
	for cause in CAUSES:
		for id in CAUSES[cause] if cause in causes else []:
			if fits(id, have, m.merc_class) and not (is_bad(id) and gained(m).any(is_bad)):
				pool.append(id)
				weights.append(N.common if worn.has(id) else 1.0)
	return pool[rng.rand_weighted(weights)] if not pool.is_empty() else ""


## 대식가는 아침 식사(PopulationConsumption)가 끝난 뒤 한 사람 몫을 더 먹는다.
static func _eat(tree: SceneTree, mercs: Array) -> void:
	var eaters := mercs.filter(func(m): return of(m).has("glutton"))
	var res := tree.root.get_node_or_null("VillageResources")
	var meals := tree.root.get_node_or_null("PopulationConsumption")
	if eaters.is_empty() or res == null or meals == null:
		return
	var short: bool = meals.get_tick_state() == meals.TickState.SHORTAGE
	for m in eaters:
		m.set_meta(FED, 1 if not short and _bite(res, N.extra_food) else -1)


## 요리를 먼저, 없으면 날것을 need만큼 먹는다. 다 못 채우면 먹지 않고 false.
static func _bite(res: Node, need: int) -> bool:
	var bill := {}
	for category in [res.FoodCategory.COOKED_MEAL, res.FoodCategory.RAW_EDIBLE]:
		for id in res.FOOD_DEFS:
			var eff: int = res.get_food_efficiency(id)
			if need > 0 and eff > 0 and res.get_food_category(id) == category and res.get_food(id) > 0:
				bill[id] = mini(res.get_food(id), ceili(need / float(eff)))
				need -= bill[id] * eff
	return need <= 0 and res.apply_transaction(bill, {}).ok


# ── 던전 ─────────────────────────────────────────────────────

## 이번 공격을 받을 사람: 눈에 띄는 사람이 더 자주 맞고, 감싸는 사람이 다친 동료 대신 맞는다.
static func panel_pick(party: Array, pool: Array, chosen: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var bright := pool.filter(func(u): return kit(u).has("conspicuous"))
	if not bright.is_empty() and rng.randf() < 0.5:
		chosen = bright[0]
	if _hp(chosen) < N.cover_ally and not kit(chosen).has("guardian"):
		for u in party:
			if u.alive and kit(u).has("guardian") and _hp(u) > N.cover_self:
				return u
	return chosen


## 던전에서 체력이 깎인 직후. 겪은 일은 유닛에 모아 두고 전투가 끝나면 panel_notes가 옮긴다(미리 돌려 보는 전투와 섞이지 않게).
static func panel_wounded(battle: DungeonPanelBattle, by: Dictionary, unit: Dictionary, amount: int) -> void:
	var k := kit(unit)
	if int(unit.hp) <= 0 and by.has("merc_id") and unit.get("must_defeat", false):
		by.get_or_add("trait_events", {})["boss"] = true
	if k.is_empty():
		return
	if int(unit.hp) <= 0 and k.has("last_stand") and not k.has("_stood"):
		k["_stood"] = true
		unit.hp = 1
		battle._log("%s 끝까지 버팀" % unit.name, "rune")
	if int(unit.hp) <= 0:
		for ally in battle.party:
			if ally.alive and not is_same(ally, unit) and not kit(ally).is_empty():
				ally.get_or_add("trait_events", {})["loss"] = true
		return
	if k.has("coward") and _hp(unit) < N.flee_below and unit.front:
		unit.front = false
		battle._log("%s 겁을 먹고 뒷줄로 물러남" % unit.name, "warn")
	var seen: Dictionary = unit.get_or_add("trait_events", {})
	if _hp(unit) <= N.brink_below:
		seen["brink"] = true
	for cause in ["ghost", "fire"]:
		if (_is_ghost(by) if cause == "ghost" else _is_fire(by)):
			k["_by_" + cause] = int(k.get("_by_" + cause, 0)) + amount
			if k["_by_" + cause] >= N.hurt_share * int(unit.max_hp):
				seen[cause] = true


static func panel_notes(party: Array, roster: Node) -> void:
	for u in party:
		for cause in u.get("trait_events", {}):
			note(roster.get_mercenary(str(u.merc_id)), cause)


## 던전에서 돌아오는 길에 손버릇이 나쁜 용병이 금화를 슬쩍한다. 창고에 넣을 전리품을 돌려준다.
static func pocket(tree: SceneTree, mercs: Array, loot: Dictionary, day: int) -> Dictionary:
	var left := loot.duplicate()
	for m in mercs:
		if of(m).has("sticky") and int(left.get("gold", 0)) > 0 and dice(["pocket", day, m.id]).randf() < N.steal_chance:
			var took := maxi(1, roundi(int(left.gold) * N.steal))
			left.gold = int(left.gold) - took
			tell(tree, "%s %s 슬쩍했습니다" % [josa(m.display_name, "이", "가"), josa("골드 %d" % took, "을", "를")], true)
	return left


## 이 던전의 보스가 오늘 눈물을 떨구는가.
static func drops_tear(dungeon_id: String, day: int) -> bool:
	return dungeon_id == DEEPEST and dice(["tear", day]).randf() < N.tear


# ── 치료 ─────────────────────────────────────────────────────

## 눈물을 한 번이라도 얻은 적이 있는가: 지금 들고 있거나, 누군가에게 쓴 흔적이 있다(팔거나 버릴 수 없다).
static func knows_tear(tree: SceneTree) -> bool:
	var res := tree.root.get_node_or_null("VillageResources")
	var roster := tree.root.get_node_or_null("MercenaryRoster")
	return res != null and res.get_amount(TEAR) > 0 \
		or roster != null and roster.get_mercenaries().any(func(m): return m.has_meta(CURE) or int(m.get_meta(LOST, 0)) > 0)


static func cure_gold(m: MercenaryData) -> int:
	return N.cure_gold + N.cure_gold_level * m.level


static func cure_stay(m: MercenaryData) -> int:
	return 2 if m.level < 6 else 3


static func curable(m: MercenaryData) -> Array:
	return gained(m).filter(is_bad)


static func in_cure(m: MercenaryData) -> bool:
	return m != null and m.has_meta(CURE)


static func cure_block(tree: SceneTree, m: MercenaryData, id: String) -> String:
	var res := tree.root.get_node_or_null("VillageResources")
	var time := tree.root.get_node_or_null("GameTime")
	if m == null or not m.alive or res == null:
		return "없는 용병입니다"
	if in_cure(m):
		return "이미 치료받는 중입니다"
	if not id in curable(m):
		return "고칠 수 없는 특성입니다"
	if time != null and time.get_phase() == time.Phase.NIGHT:
		return "낮에만 맡길 수 있습니다"
	if not MercCare3D.usable(tree, MercCare3D.INFIRMARY):
		return "치료소가 필요합니다"
	var trip := tree.root.get_node_or_null("DungeonExpedition")
	if trip != null and trip.away_ids().has(m.id):
		return "원정 중입니다"
	if MercCare3D.busy_reason(m) != "":
		return MercCare3D.busy_reason(m)
	if WatchTower3D.garrisoned_ids(tree).has(m.id):
		return "먼저 감시탑에서 내리세요"
	var night_roster := tree.get_first_node_in_group("mercenary_roster_3d")
	if night_roster != null and is_instance_valid(night_roster.get_actor(m.id)):
		return "아직 싸우는 중입니다"
	if res.get_amount(TEAR) < 1:
		return "%s 없습니다" % josa(TEAR_NAME, "이", "가")
	return "" if res.get_amount("gold") >= cure_gold(m) else "골드가 모자랍니다"


static func start_cure(tree: SceneTree, m: MercenaryData, id: String) -> String:
	var reason := cure_block(tree, m, id)
	if reason == "":
		if not tree.root.get_node("VillageResources").apply_transaction({TEAR: 1, "gold": cure_gold(m)}, {}).ok:
			return "자원이 모자랍니다"
		m.set_meta(CURE, id)
		m.set_meta(CURE_DAYS, cure_stay(m))
	return reason


## 맡긴 날에만 되돌릴 수 있고, 재료와 금화를 모두 돌려받는다.
static func can_cancel(m: MercenaryData) -> bool:
	return in_cure(m) and int(m.get_meta(CURE_DAYS, 0)) == cure_stay(m)


static func cancel_cure(tree: SceneTree, m: MercenaryData) -> bool:
	if not can_cancel(m) or not tree.root.get_node("VillageResources").apply_transaction({}, {TEAR: 1, "gold": cure_gold(m)}).ok:
		return false
	m.remove_meta(CURE)
	m.remove_meta(CURE_DAYS)
	return true


## 하룻밤이 지났다. 남은 날이 없으면 특성을 지우고, 그 자리는 비워 둔다.
static func _heal_day(tree: SceneTree, m: MercenaryData) -> void:
	if not in_cure(m):
		return
	m.set_meta(CURE_DAYS, int(m.get_meta(CURE_DAYS, 1)) - 1)
	if int(m.get_meta(CURE_DAYS)) > 0:
		return
	var id := str(m.get_meta(CURE))
	m.set_meta(GAINED, ",".join(PackedStringArray(gained(m).filter(func(t): return t != id))))
	m.set_meta(LOST, int(m.get_meta(LOST, 0)) + 1)
	m.remove_meta(CURE)
	m.remove_meta(CURE_DAYS)
	tell(tree, "%s %s 이겨 내고 퇴원했습니다" % [josa(m.display_name, "이", "가"), josa("'%s'" % TRAITS[id][0], "을", "를")], false)


# ── 글자 ─────────────────────────────────────────────────────

static func tell(tree: SceneTree, text: String, urgent: bool) -> void:
	var hud := tree.get_first_node_in_group("command_hud_3d")
	if hud != null and hud.has_method("_event"):
		hud._event(text, urgent)


## 받침에 맞는 토씨를 붙인다. 따옴표는 건너뛰고 본다. 한글로 끝나지 않으면 "이(가)"처럼 둘 다 적는다.
static func josa(word: String, closed: String, opened: String) -> String:
	var bare := word.rstrip("' ")
	var code := bare.unicode_at(bare.length() - 1) if bare != "" else 0
	if code >= 0x30 and code <= 0x39:
		return word + (closed if code in [0x30, 0x31, 0x33, 0x36, 0x37, 0x38] else opened)
	if code < 0xAC00 or code > 0xD7A3:
		return "%s%s(%s)" % [word, closed, opened]
	return word + (opened if (code - 0xAC00) % 28 == 0 else closed)


## 특성 이름들을 한 줄로 놓는다. 마우스를 올리면 한 줄 설명이 나온다. inks = COLORS(어두운 판)나 INK(종이).
static func chips(parent: Node, ids: Array, inks: Dictionary, variation := "") -> HFlowContainer:
	var row := HFlowContainer.new()
	row.name = "Traits"
	row.add_theme_constant_override("h_separation", 12)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	for id in ids:
		var l := Label.new()
		l.name = "Trait_" + id
		l.text = TRAITS[id][0]
		l.theme_type_variation = variation
		l.tooltip_text = hint(id)
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.add_theme_color_override("font_color", Color(inks[TRAITS[id][1]]))
		row.add_child(l)
	return row


## 글상자(BBCode)용. 마우스를 올리면 한 줄 설명.
static func bbcode(ids: Array, inks: Dictionary) -> String:
	return "  ".join(PackedStringArray(ids.map(func(id): return "[hint=\"%s\"][color=#%s]%s[/color][/hint]" % [hint(id), inks[TRAITS[id][1]], TRAITS[id][0]])))


# ── 이름 바꾸기 ──────────────────────────────────────────────

const NAME_MAX := 8


## 1~8자. 비우면 캐릭터의 기본 이름으로 돌아간다. 같은 이름도 된다.
static func rename(tree: SceneTree, m: MercenaryData, text: String) -> void:
	var clean := ""
	for c in text.strip_edges():
		if c.unicode_at(0) >= 32 and not c in "[]":   # 줄바꿈과 글상자 표시 글자는 뺀다
			clean += c
	clean = clean.left(NAME_MAX).strip_edges()
	m.display_name = clean if clean != "" else MercCandidates.name_of_look(MercSprite3D.look_for(m.id))
	for roster in [tree.root.get_node_or_null("MercenaryRoster"), tree.get_first_node_in_group("mercenary_roster_3d")]:
		if roster != null:
			roster.mercenaries_changed.emit()
