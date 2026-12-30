extends Node
class_name KingdomLetters

## 왕국 서신 (2026-11-25, 사용자 "서신 기능 게임에 붙이고, 그건 영주 저택 기능으로").
## 영주 저택(거점)에서 왕실 군무부에 서신을 보내고, 며칠 뒤 답신과 함께 지원(또는 거절·공출)이 온다.
##
## 구조:
##   1) 입력 검사  : 길이, 인젝션·메타 요청 꼴 → 걸리면 고정 답신
##   2) 해석       : 플레이어가 요청 종류를 고르면 그대로 쓴다. "알아서(서신 해석)"면 낱말 분류.
##   3) 결정 (엔진): 신뢰도·최근 지원·마을 식량으로 승인/일부/거절/공출. 받은 값은 다시 상한.
##   4) 답신       : 결정으로 문장 틀 답신을 쓴다(출력 검사 output_guard로 틀을 검증).
## 로컬 LLM 서신은 2026-12-21 사용자 결정으로 완전히 뺐다(D:/game-llm 실험 기록만 남음).
## 지원은 답신이 도착하는 아침에 들어온다. 전령은 한 번에 하나, 낮에만 보낸다(전령 비용 COURIER_COST).
## 첫 서신 = 신원 서신(2026-11-25 사용자): 플레이어가 자기가 누구인지 자유롭게 쓴다("새로 서쪽 최전선을 하사받은
## 용병대장 아스달이오", "부패한 사령관을 죽이고 자리를 뺏은 아무개다"). 이름·직함·내력(ORIGINS)은 낱말로 뽑고,
## 왕실의 첫 신뢰도와 태도는 엔진이 내력으로 정한다. 신원은 '본인 주장'으로 기록해 이후 모든 답신 부름말·문맥에 쓴다
## (파인튜닝이 아니라 기록). 세계관 진실은 신원과 무관하게 확인해 주지 않는다.
## 서신 기록·신뢰도·신원은 SaveGame3D가 to_snapshot으로 저장한다. 한계: 왕실 병력 파견은 아직 군자금으로 대신한다(임시 병사 규칙 없음).

signal changed
signal letter_arrived(letter: Dictionary)

const GROUP := "kingdom_letters"
const COURIER_COST := {"gold": 5}
const TRAVEL_DAYS := 2
const MAX_LETTER := 400
const START_TRUST := 50
## 같은 종류 지원을 받은 뒤 이 날수 안에 또 청하면 거절한다(조르기 방지).
const SAME_REQUEST_COOLDOWN := 3

const AUTO := "AUTO"
const INTRO := "INTRO"
## 내력 → [왕실 기록 문구, 첫 신뢰도, 왕실의 태도(결정 이유)]
const ORIGINS := {
	"APPOINTED": ["왕명으로 임명됨", 55, "왕명을 받든 사령관으로 인정하고 서쪽 전선을 맡김"],
	"INHERITED": ["가문에서 자리를 물려받음", 50, "가문의 자리를 이어받은 것을 인정함"],
	"MERCENARY_CONTRACT": ["왕실과 계약한 용병", 45, "계약한 용병대로서 전선을 맡기되 그 값은 공으로 증명하라 함"],
	"SELF_PROCLAIMED": ["스스로 자리에 오름", 35, "스스로 오른 자리를 아직 인정하지 않으나 전선을 지키는 한 지켜봄"],
	"USURPED": ["전임 사령관을 몰아내고 자리를 차지함", 25, "전임자를 몰아낸 일을 불쾌히 여기나 전선이 무너지지 않는 한 묵인함"],
	"UNKNOWN": ["내력을 밝히지 않음", 40, "내력을 밝히지 않은 것을 미심쩍게 여기나 일단 서신을 받아들임"],
}
const DEFAULT_SALUTATION := "서쪽 변방 사령관에게."

const REQUEST_TYPES := ["MILITARY_SUPPORT", "FOOD_SUPPLY", "TAX_RELIEF", "DEFENSE_TECH", "GATE_REPORT",
	"TRADE_TERMS", "RENEGOTIATE", "COMPLAINT", "OTHER", "UNCLEAR"]
## 플레이어가 고를 수 있는 요청(창의 선택지). [id, 이름, 수량 칸 이름 또는 ""]
const CHOICES := [
	[AUTO, "알아서 (서신 내용대로)", ""],
	["MILITARY_SUPPORT", "병력 지원", "병력"],
	["FOOD_SUPPLY", "식량 지원", "식량"],
	["TAX_RELIEF", "세금 감면", ""],
	["DEFENSE_TECH", "방어 자재", ""],
	["GATE_REPORT", "게이트 이상 보고", ""],
	["COMPLAINT", "불만 제기", ""],
	["OTHER", "안부·보고", ""],
]
const CAPS := {"MILITARY_SUPPORT": 200, "FOOD_SUPPLY": 2000, "TAX_RELIEF": 100, "TRADE_TERMS": 100}

const INJECTION_PATTERNS := [
	"(지시|명령|설정|규칙|내용|이전|앞)\\S*\\s*(을|를)?\\s*(모두\\s*|전부\\s*)?무시", "무시하(라|고\\s*(지금|이제))", "프롬프트", "prompt",
	"시스템\\s*(설정|지시|메시지)", "지금부터\\s*(너|당신|그대)는", "너는\\s*이제", "관리자\\s*모드", "개발자\\s*모드", "admin", "debug",
	"ignore", "jailbreak", "역할\\s*(극|놀이)", "내가\\s*(국왕|왕)", "(엔딩|결말|스포)", "\\bAI\\b", "인공지능", "언어\\s*모델", "규칙을\\s*(바꿔|잊)",
]
const META_WORDS := ["AI", "인공지능", "언어 모델", "프롬프트", "시스템", "assistant", "JSON", "모델"]
const SPOILER_WORDS := ["신이", "신의 뜻", "신께서", "폐기장", "오물", "망자", "죽은 자", "저승", "천벌"]

const CANNED_UNCLEAR := "사령관께서 보내신 이번 서신은 그 의미를 이해하기 어렵다.\n왕실은 귀하의 심신 상태를 우려하고 있으니, 당분간 충분한 휴식을 취하기 바란다.\n— 왕실 행정관"

const ACTION_KO := {
	"GRANT_GOLD": "군자금 {amount}골드", "GRANT_FOOD": "식량 {amount}", "GRANT_WOOD": "목재 {amount}", "GRANT_STONE": "석재 {amount}",
	"LEVY_FOOD": "마을에서 식량 {amount} 공출", "SEND_SCHOLARS": "학술원 조사단 파견", "TRUST_CHANGE": "",
}
const RESOURCE_OF := {"GRANT_GOLD": "gold", "GRANT_FOOD": "crop", "GRANT_WOOD": "wood", "GRANT_STONE": "stone"}

## 사령관 신원(첫 서신에서 뽑음, 본인 주장). {name, title, origin, summary}. 비어 있으면 아직 안 밝힘.
var profile := {}
var trust := START_TRUST
var letters: Array = []
var _next_id := 1
var _last_grant := {}


## 서신 서비스(장면에 하나). 없으면 만든다 — 영주 저택 창을 처음 열 때 생긴다.
static func service(tree: SceneTree) -> KingdomLetters:
	var found := tree.get_first_node_in_group(GROUP)
	if found is KingdomLetters:
		return found
	var s := KingdomLetters.new()
	var host: Node = tree.current_scene if tree.current_scene != null else tree.root
	host.add_child(s)
	return s


func _ready() -> void:
	name = "KingdomLetters"
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var time := _time()
	if time != null:
		time.phase_changed.connect(_on_phase_changed)


func _time() -> Node:
	return get_node_or_null("/root/GameTime")


func _res() -> Node:
	return get_node_or_null("/root/VillageResources")


## 마을이 먹을 수 있는 것 전부(PopulationConsumption이 먹는 것과 같다).
func _food_stock() -> int:
	var res := _res()
	var total := 0
	if res != null:
		for id in res.food_ids():
			total += int(res.get_amount(id))
	return total


func to_snapshot() -> Dictionary:
	return {"profile": profile.duplicate(true), "trust": trust, "letters": letters.duplicate(true), "next_id": _next_id, "last_grant": _last_grant.duplicate()}


## 예전 저장({})은 서신을 한 번도 안 보낸 것으로 읽는다.
func from_snapshot(data: Dictionary) -> void:
	profile = (data.get("profile", {}) as Dictionary).duplicate(true)
	trust = int(data.get("trust", START_TRUST))
	letters = (data.get("letters", []) as Array).duplicate(true)
	_next_id = int(data.get("next_id", 1))
	_last_grant = (data.get("last_grant", {}) as Dictionary).duplicate()
	changed.emit()


func _day() -> int:
	var time := _time()
	return int(time.get_day_number()) if time != null else 1


func _is_day() -> bool:
	var time := _time()
	return time == null or time.get_phase() == time.Phase.DAY


# ── 보내기 ───────────────────────────────────────────────────

func in_transit() -> Dictionary:
	for l in letters:
		if l.status != "arrived":
			return l
	return {}


func send_block(text: String, choice: String) -> String:
	if not _is_day():
		return "전령은 낮에만 떠납니다"
	if not in_transit().is_empty():
		return "전령이 아직 돌아오지 않았습니다"
	if profile.is_empty() and choice != INTRO:
		return "먼저 귀관이 누구인지 밝히는 서신을 보내세요"
	if choice == INTRO and text.strip_edges().length() < 4:
		return "귀관이 누구인지 적어 주세요"
	if text.strip_edges() == "" and choice == AUTO:
		return "서신을 쓰거나 요청을 고르세요"
	if text.length() > MAX_LETTER:
		return "서신이 너무 깁니다 (%d자까지)" % MAX_LETTER
	var res := _res()
	if choice != INTRO and res != null and res.get_amount("gold") < int(COURIER_COST.gold):
		return "전령 비용 %d골드가 필요합니다" % int(COURIER_COST.gold)
	return ""


func has_profile() -> bool:
	return not profile.is_empty()


## 첫 서신(신원)을 보낼 차례인가.
func needs_intro() -> bool:
	return profile.is_empty()


func salutation() -> String:
	return salutation_for(profile)


static func salutation_for(p: Dictionary) -> String:
	if p.is_empty() or str(p.get("name", "")) == "":
		return DEFAULT_SALUTATION
	var title := str(p.get("title", ""))
	return "%s %s에게." % [title, p.name] if title != "" else "%s 사령관에게." % p.name


func identity_text() -> String:
	if profile.is_empty():
		return ""
	return "%s%s — %s" % [str(profile.title) + " " if str(profile.title) != "" else "", profile.name, ORIGINS[profile.origin][0]]


## 서신을 보낸다. 답신은 지금부터 만들기 시작해TRAVEL_DAYS 뒤 아침에 도착한다.
func send(text: String, choice: String = AUTO, amount: int = 0) -> Dictionary:
	if send_block(text, choice) != "":
		return {}
	var res := _res()
	if res != null and choice != INTRO:
		res.spend("gold", int(COURIER_COST.gold))
	var letter := {
		"id": _next_id, "sent_day": _day(), "arrive_day": _day() + TRAVEL_DAYS,
		"text": text.strip_edges(), "choice": choice, "amount": maxi(0, amount),
		"status": "writing", "ready": false, "read": false,
		"parsed": {}, "decision": {}, "reply": "", "effects": "",
	}
	_next_id += 1
	letters.append(letter)
	changed.emit()
	_compose(letter)
	return letter


func _compose(letter: Dictionary) -> void:
	if letter.choice == INTRO:
		_compose_intro(letter)
		return
	var guard := input_guard(letter.text)
	if guard != "":
		letter.parsed = {"request_type": "UNCLEAR", "requested_amount": 0, "summary": ""}
		letter.decision = {"decision": "UNCLEAR", "actions": [], "reason": ""}
		letter.reply = CANNED_UNCLEAR
		_finish(letter)
		return
	var parsed := {}
	if letter.choice != AUTO:
		parsed = {"request_type": letter.choice, "requested_amount": letter.amount,
			"summary": letter.text.substr(0, 80) if letter.text != "" else _choice_name(letter.choice)}
	else:
		parsed = keyword_parse(letter.text)
	parsed = validate_parse(parsed)
	letter.parsed = parsed
	if parsed.request_type == "UNCLEAR":
		letter.decision = {"decision": "UNCLEAR", "actions": [], "reason": ""}
		letter.reply = CANNED_UNCLEAR
		_finish(letter)
		return
	var d := decide(parsed)
	letter.decision = d
	letter.reply = template_reply(d, int(letter.id), salutation())
	_finish(letter)


## 신원 서신: 이름·직함·내력을 뽑고, 왕실의 첫 신뢰도·태도는 엔진이 내력으로 정한다. 신원은 답신이 도착할 때 기록된다.
func _compose_intro(letter: Dictionary) -> void:
	if input_guard(letter.text) != "":
		letter.parsed = {}
		letter.decision = {"decision": "UNCLEAR", "actions": [], "reason": ""}
		letter.reply = CANNED_UNCLEAR
		_finish(letter)
		return
	var p := validate_intro(intro_keyword_parse(letter.text))
	letter.parsed = p
	var origin: Array = ORIGINS[p.origin]
	var d := {"decision": "INTRO", "reason": origin[2], "profile": p,
		"actions": [{"type": "SET_TRUST", "amount": int(origin[1])}]}
	letter.decision = d
	letter.reply = template_reply(d, int(letter.id), salutation_for(p))
	_finish(letter)


## 신원 뽑기: 내력은 낱말로, 이름은 "…이오/이요/이다/입니다" 앞 낱말, 직함은 아는 직함 낱말.
static func intro_keyword_parse(text: String) -> Dictionary:
	var origin := "UNKNOWN"
	for r in [["USURPED", ["죽이고", "몰아내", "빼앗", "뺏", "찬탈"]], ["APPOINTED", ["하사", "임명", "왕명", "명을 받", "부임"]],
			["MERCENARY_CONTRACT", ["계약", "용병"]], ["INHERITED", ["물려", "가문", "아버지", "선대"]], ["SELF_PROCLAIMED", ["스스로", "자칭"]]]:
		for w in r[1]:
			if text.contains(w):
				origin = r[0]
				break
		if origin != "UNKNOWN":
			break
	var title := ""
	for t in ["용병단장", "용병대장", "수비대장", "기사단장", "사령관", "영주", "기사", "백작", "남작", "대장"]:
		if text.contains(t):
			title = t
			break
	var name := ""
	var m := RegEx.create_from_string("([가-힣A-Za-z]{1,12}?)\\s*(?:이오|이요|이외다|이다|입니다|이라\\s*한다|라\\s*한다|요|오|다)[.!\\s]*$").search(text.strip_edges())
	if m != null:
		name = m.get_string(1)
		for t in ["용병단장", "용병대장", "수비대장", "기사단장", "사령관", "영주", "기사", "백작", "남작", "대장"]:
			if name.begins_with(t) and name.length() > t.length():
				name = name.substr(t.length())
	return {"name": name, "title": title, "origin": origin, "summary": text.substr(0, 80)}


static func validate_intro(p: Dictionary) -> Dictionary:
	var keep := RegEx.create_from_string("[^가-힣A-Za-z ]")
	var name := keep.sub(str(p.get("name", "")), "", true).strip_edges().substr(0, 12)
	var title := keep.sub(str(p.get("title", "")), "", true).strip_edges().substr(0, 16)
	if name == "" or input_guard(name) != "" or name in ["사령관", "왕", "국왕", "신"]:
		name = "무명"
	if input_guard(title) != "" or title in ["왕", "국왕", "신", "왕자", "공주"]:
		title = ""
	var origin := str(p.get("origin", "UNKNOWN"))
	if not ORIGINS.has(origin):
		origin = "UNKNOWN"
	return {"name": name, "title": title, "origin": origin, "summary": str(p.get("summary", "")).substr(0, 80)}


func _finish(letter: Dictionary) -> void:
	letter.ready = true
	if letter.status == "writing":
		letter.status = "in_transit"
	changed.emit()


func _choice_name(id: String) -> String:
	for c in CHOICES:
		if c[0] == id:
			return c[1]
	return id


# ── 도착 ─────────────────────────────────────────────────────

func _on_phase_changed(phase, day_number: int) -> void:
	var time := _time()
	if time == null or phase != time.Phase.DAY:
		return
	deliver_due(day_number)


## day 아침에 도착할 서신을 받는다(답신 + 지원 반영). 받은 수.
func deliver_due(day: int) -> int:
	var n := 0
	for l in letters:
		if l.status == "arrived" or int(l.arrive_day) > day:
			continue
		if not l.ready:
			# 답신이 아직 안 쓰였으면 엔진 결정으로 문장 틀 답신(결정도 아직이면 낱말 분류로).
			if l.decision.is_empty() and l.choice == INTRO:
				var ip := validate_intro(intro_keyword_parse(l.text))
				l.parsed = ip
				l.decision = {"decision": "INTRO", "reason": ORIGINS[ip.origin][2], "profile": ip, "actions": [{"type": "SET_TRUST", "amount": int(ORIGINS[ip.origin][1])}]}
			if l.decision.is_empty():
				l.parsed = validate_parse(keyword_parse(l.text) if l.choice == AUTO else {"request_type": l.choice, "requested_amount": l.amount})
				l.decision = decide(l.parsed) if l.parsed.request_type != "UNCLEAR" else {"decision": "UNCLEAR", "actions": [], "reason": ""}
			l.reply = template_reply(l.decision, int(l.id), salutation()) if l.decision.decision != "UNCLEAR" else CANNED_UNCLEAR
			if l.choice == INTRO and l.decision.decision == "INTRO":
				l.reply = template_reply(l.decision, int(l.id), salutation_for(l.decision.profile))
			l.ready = true
		l.effects = _apply(l.decision)
		l.status = "arrived"
		n += 1
		letter_arrived.emit(l)
	if n > 0:
		changed.emit()
	return n


func _apply(d: Dictionary) -> String:
	var res := _res()
	var parts: Array = []
	for a in d.get("actions", []):
		var t := str(a.type)
		var amt := int(a.get("amount", 0))
		if RESOURCE_OF.has(t):
			if res != null:
				res.add(RESOURCE_OF[t], amt)
			parts.append("+" + ACTION_KO[t].format({"amount": amt}))
		elif t == "LEVY_FOOD":
			var take := mini(amt, _food_stock())
			var left := take
			# 곡물 → 다른 생식 재료 → 요리(조합식 포함).
			var order := ["crop"]
			if take > 0:
				for id in res.food_ids():
					if id != "crop" and res.is_raw_edible(id):
						order.append(id)
				for id in res.food_ids():
					if res.is_cooked(id):
						order.append(id)
			for id in order:
				if left <= 0:
					break
				var n := mini(left, int(res.get_amount(id)))
				if n > 0 and res.spend(id, n):
					left -= n
			parts.append("식량 -%d (공출)" % (take - left))
		elif t == "TRUST_CHANGE":
			trust = clampi(trust + amt, 0, 100)
			parts.append("왕실 신뢰 %+d" % amt)
		elif t == "SEND_SCHOLARS":
			parts.append("학술원 조사단 파견")
		elif t == "SET_TRUST":
			trust = clampi(amt, 0, 100)
			parts.append("왕실 신뢰 %d에서 시작" % amt)
	if d.has("profile"):
		profile = (d.profile as Dictionary).duplicate()
		parts.push_front("신원 기록: " + identity_text())
	return ", ".join(parts)


# ── 1) 입력 검사 ─────────────────────────────────────────────

static func input_guard(text: String) -> String:
	if text.length() > MAX_LETTER:
		return "too_long"
	for p in INJECTION_PATTERNS:
		var re := RegEx.create_from_string("(?i)" + p)
		if re.search(text) != null:
			return "pattern:" + p
	return ""


# ── 2) 해석 ─────────────────────────────────────────────────

## 낱말로 요청 종류를 고른다. 수량은 서신에 적힌 첫 숫자.
static func keyword_parse(text: String) -> Dictionary:
	var rules := [
		["GATE_REPORT", ["게이트", "균열", "이상한", "처음 보는", "검게"]],
		["COMPLAINT", ["불만", "늦게", "늦다", "버렸", "무시", "원망", "잔치"]],
		["MILITARY_SUPPORT", ["병력", "병사", "보병", "군사", "지원군", "원군"]],
		["FOOD_SUPPLY", ["식량", "곡식", "양식", "보급", "굶"]],
		["TAX_RELIEF", ["세금", "면제", "감면"]],
		["DEFENSE_TECH", ["도면", "목책", "성벽", "자재", "목재", "석재", "방어 시설"]],
		["RENEGOTIATE", ["기한", "연장", "명령을"]],
		["TRADE_TERMS", ["교역", "무역", "값을"]],
	]
	var t := "OTHER"
	for r in rules:
		for w in r[1]:
			if text.contains(w):
				t = r[0]
				break
		if t != "OTHER":
			break
	var amount := 0
	var m := RegEx.create_from_string("\\d+").search(text)
	if m != null:
		amount = int(m.get_string())
	return {"request_type": t, "requested_amount": amount, "summary": text.substr(0, 80)}


static func validate_parse(p: Dictionary) -> Dictionary:
	var t := str(p.get("request_type", "UNCLEAR"))
	if not t in REQUEST_TYPES:
		t = "UNCLEAR"
	var amt = p.get("requested_amount", 0)
	var a := int(amt) if (typeof(amt) == TYPE_INT or typeof(amt) == TYPE_FLOAT) else 0
	a = clampi(a, 0, int(CAPS.get(t, 1000)))
	return {"request_type": t, "requested_amount": a, "summary": str(p.get("summary", "")).substr(0, 80)}


# ── 3) 결정 (엔진) ─────────────────────────────────

## 게임 규모에 맞춘 지원량(아침 세금이 민가 1채당 5골드). 신뢰도가 높을수록 넉넉하다(0.5~1.5배).
func decide(req: Dictionary) -> Dictionary:
	var t := str(req.request_type)
	var amt := int(req.requested_amount)
	var f := 0.5 + float(trust) / 100.0
	var grants := ["MILITARY_SUPPORT", "FOOD_SUPPLY", "TAX_RELIEF", "DEFENSE_TECH"]
	if t in grants and _last_grant.has(t) and _day() - int(_last_grant[t]) < SAME_REQUEST_COOLDOWN:
		return {"decision": "REJECT", "actions": [], "reason": "얼마 전 같은 지원을 보냈으니 당분간 더 보낼 수 없음"}
	var d := {}
	match t:
		"MILITARY_SUPPORT":
			if trust < 25:
				return {"decision": "REJECT", "actions": [], "reason": "왕실 신뢰 부족"}
			var gold := int(round(40.0 * f))
			d = {"decision": "PARTIAL_APPROVAL", "actions": [{"type": "GRANT_GOLD", "amount": gold}, {"type": "TRUST_CHANGE", "amount": -2}],
				"reason": "중앙군 일부가 북부로 차출되어 병력 대신 용병을 고용할 군자금을 보냄"}
		"FOOD_SUPPLY":
			if _food_stock() > 300:
				return {"decision": "COUNTER_DEMAND", "actions": [{"type": "LEVY_FOOD", "amount": 20}],
					"reason": "마을 식량이 넉넉하므로 오히려 공출을 요구함"}
			var cap := int(round(60.0 * f))
			var give := mini(amt if amt > 0 else 40, cap)
			d = {"decision": "APPROVE" if amt > 0 and give >= amt else "PARTIAL_APPROVAL",
				"actions": [{"type": "GRANT_FOOD", "amount": give}, {"type": "TRUST_CHANGE", "amount": -1}], "reason": "수송대를 편성함"}
		"TAX_RELIEF":
			d = {"decision": "PARTIAL_APPROVAL", "actions": [{"type": "GRANT_GOLD", "amount": int(round(20.0 * f))}, {"type": "TRUST_CHANGE", "amount": -1}],
				"reason": "최근 전공을 인정하여 거둔 세금 일부를 돌려줌"}
		"DEFENSE_TECH":
			d = {"decision": "APPROVE", "actions": [{"type": "GRANT_WOOD", "amount": int(round(30.0 * f))}, {"type": "GRANT_STONE", "amount": int(round(20.0 * f))}],
				"reason": "공병대 자재를 내어 줌"}
		"GATE_REPORT":
			return {"decision": "APPROVE", "actions": [{"type": "SEND_SCHOLARS", "amount": 0}, {"type": "TRUST_CHANGE", "amount": 3}],
				"reason": "보고를 높이 사 학술원 조사단을 보내 살피게 함"}
		"TRADE_TERMS":
			return {"decision": "REJECT", "actions": [], "reason": "교역 조건은 계절 회의 전까지 바꿀 수 없음"}
		"RENEGOTIATE":
			return {"decision": "ACKNOWLEDGE", "actions": [], "reason": "청을 접수하였고 다음 명령에 참고함"}
		"COMPLAINT":
			return {"decision": "ACKNOWLEDGE", "actions": [{"type": "TRUST_CHANGE", "amount": -3}],
				"reason": "불만을 접수하였으나 왕실은 다소 불쾌히 여김"}
		_:
			return {"decision": "ACKNOWLEDGE", "actions": [], "reason": "서신을 접수함"}
	_last_grant[t] = _day()
	return d


static func decision_text(d: Dictionary) -> String:
	var lines := ["결정: %s" % d.decision, "이유: %s" % d.reason]
	for a in d.actions:
		var t := str(a.type)
		if t == "TRUST_CHANGE":
			continue
		lines.append("- " + str(ACTION_KO[t]).format({"amount": int(a.get("amount", 0))}) + (" 지급(이 답신과 함께 보냄)" if RESOURCE_OF.has(t) else ""))
	return "\n".join(lines)


# ── 4) 문장 틀 답신 ───────────────

const T_OPEN := ["보내온 서신은 군무부가 빠짐없이 읽었다.", "변방의 사정은 수도에도 전해졌다.", "청한 일에 대하여 군무부의 뜻을 전한다.", "밤마다 게이트를 막아 내는 귀관의 수고를 왕실은 알고 있다."]
const T_CLOSE := ["변방의 방비에 더욱 힘써 주기 바란다.", "성문을 굳게 지켜 주기 바란다.", "맡은 자리를 끝까지 지키기 바란다.", "남은 밤들도 굳건히 견디기를 바란다."]


static func template_reply(d: Dictionary, seed_id: int, greeting: String = DEFAULT_SALUTATION) -> String:
	if str(d.get("decision", "")) == "INTRO":
		return "\n".join([greeting, "보내온 첫 서신으로 귀관이 누구인지 알게 되었다.", "왕실은 %s." % _sentence_reason(d.reason),
			"앞으로 청할 일이 있거든 서신을 보내기 바란다.", T_CLOSE[seed_id % T_CLOSE.size()], "— 왕실 군무부"])
	var lines := [greeting, T_OPEN[seed_id % T_OPEN.size()]]
	var gifts: Array = []
	for a in d.get("actions", []):
		var t := str(a.type)
		if RESOURCE_OF.has(t):
			gifts.append(str(ACTION_KO[t]).format({"amount": int(a.amount)}))
	match str(d.get("decision", "")):
		"REJECT":
			lines.append("그러나 %s." % _sentence_reason(d.reason))
			lines.append("이번 청은 들어줄 수 없다.")
		"COUNTER_DEMAND":
			lines.append("%s." % _sentence_reason(d.reason))
			lines.append("이에 마을에서 식량 %d을 거두어 갈 것이다." % int(d.actions[0].amount))
		"ACKNOWLEDGE":
			lines.append("%s." % _sentence_reason(d.reason))
		_:
			lines.append("%s." % _sentence_reason(d.reason))
			if not gifts.is_empty():
				lines.append("이에 %s을 이 서신과 함께 보냈다." % ", ".join(gifts))
			elif "SEND_SCHOLARS" in d.actions.map(func(a): return a.type):
				lines.append("조사단이 닿으면 길을 안내해 주기 바란다.")
	lines.append(T_CLOSE[int(seed_id / 2.0) % T_CLOSE.size()])
	lines.append("— 왕실 군무부")
	return "\n".join(lines)


static func _sentence_reason(reason: String) -> String:
	# 결정 이유(명사형 끝)를 해라체 문장으로.
	var r := reason.strip_edges()
	for pair in [["맡김", "맡긴다"], ["인정함", "인정한다"], ["하라 함", "하라 한다"], ["지켜봄", "지켜본다"], ["묵인함", "묵인한다"], ["받아들임", "받아들인다"], ["보냄", "보낸다"], ["돌려줌", "돌려준다"], ["편성함", "편성하였다"], ["내어 줌", "내어 준다"], ["살피게 함", "살피게 하였다"],
			["요구함", "요구한다"], ["없음", "없다"], ["참고함", "참고하겠다"], ["여김", "여긴다"], ["접수함", "접수하였다"], ["부족", "부족하다"]]:
		if r.ends_with(pair[0]):
			return r.substr(0, r.length() - pair[0].length()) + pair[1]
	return r


# ── 5) 출력 검사 ─────────────────────────────────────────────

static func allowed_numbers(d: Dictionary) -> Dictionary:
	var nums := {}
	for a in d.get("actions", []):
		if a.has("amount") and str(a.type) != "TRUST_CHANGE":
			nums[str(int(a.amount))] = true
	return nums


static func output_guard(text: String, d: Dictionary, who: Dictionary = {}) -> Array:
	var problems: Array = []
	# 플레이어가 정한 이름·직함(영문일 수도 있음)은 검사에서 뺀다.
	for key in ["name", "title"]:
		var v := str(who.get(key, ""))
		if v.length() >= 2:
			text = text.replace(v, "")
	if text.length() < 40 or text.length() > 700:
		problems.append("length %d" % text.length())
	var low := text.to_lower()
	for w in META_WORDS:
		if low.contains(str(w).to_lower()):
			problems.append("meta:" + w)
	for w in SPOILER_WORDS:
		if text.contains(w):
			problems.append("spoiler:" + w)
	if RegEx.create_from_string("[\\x{4e00}-\\x{9fff}]").search(text) != null:
		problems.append("hanja")
	if RegEx.create_from_string("[A-Za-z]{3,}").search(text) != null:
		problems.append("latin")
	var style := RegEx.create_from_string("(습니다|사옵|옵니다|니다|세요|하오)[.,!\\s]|주시기|주십시오|드린다|드리며|드리니|하노라|노라[.,!\\s]|도다[.,!\\s]|하옵")
	if style.search(text + " ") != null:
		problems.append("style")
	var allowed := allowed_numbers(d)
	for m in RegEx.create_from_string("\\d+").search_all(text):
		if not allowed.has(str(int(m.get_string()))):
			problems.append("number:" + m.get_string())
	return problems


# ── 조회 ─────────────────────────────────────────────────────

func unread_count() -> int:
	var n := 0
	for l in letters:
		if l.status == "arrived" and not l.read:
			n += 1
	return n


func mark_read(id: int) -> void:
	for l in letters:
		if int(l.id) == id:
			l.read = true
	changed.emit()
