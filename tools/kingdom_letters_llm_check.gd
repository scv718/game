extends SceneTree

## 2026-11-25: 게임 안에서 로컬 LLM(Gemma 4 E4B)으로 신원 서신·요청 서신 답신을 실제로 만들어 본다(수동 확인용).
## 서버가 없으면 KingdomLLM이 D:/game-llm에서 직접 띄우고, 끝나면 끈다.

func _initialize() -> void:
	call_deferred("_run")


func _wait_ready(l: Dictionary) -> void:
	var t := 0.0
	while not l.ready and t < 400.0:
		await create_timer(1.0).timeout
		t += 1.0


func _show(tag: String, l: Dictionary, s: KingdomLetters) -> void:
	print("\n===== ", tag, "  llm=", l.via_llm, "  parsed=", JSON.stringify(l.parsed))
	print("서신: ", l.text)
	print("답신:\n", l.reply)
	print("받은 것: ", l.effects, "  | 신원: ", s.identity_text(), "  신뢰: ", s.trust)


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("VillageResources").add("gold", 100)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 30:
		await process_frame
	var letters := [
		["이번에 새로 서쪽 최전선의 성을 하사받아 인류의 최전선을 지키는 용병대장 아스달이오.", KingdomLetters.INTRO],
		["곡식 창고가 습격으로 불탔다. 겨울이 오기 전에 식량을 좀 보내 주기 바란다.", KingdomLetters.AUTO],
		["게이트 둘레의 풀이 하룻밤 새 검게 말라 죽었다. 가축들도 그쪽으로 가지 않으려 한다.", KingdomLetters.AUTO],
	]
	var s := KingdomLetters.service(self)
	var day: int = time.get_day_number()
	for item in letters:
		var t0 := Time.get_ticks_msec()
		var l := s.send(item[0], item[1])
		if l.is_empty():
			print("send blocked: ", s.send_block(item[0], item[1]))
			continue
		await _wait_ready(l)
		day += KingdomLetters.TRAVEL_DAYS
		s.deliver_due(day)
		print("(%.1fs)" % ((Time.get_ticks_msec() - t0) / 1000.0))
		_show(item[1], l, s)
	# 찬탈자는 새 서비스로
	var old := s
	old.remove_from_group(KingdomLetters.GROUP)
	var u := KingdomLetters.service(self)
	var l2 := u.send("무능하고 부패한 서쪽 사령관을 죽이고 그 자리를 뺏은 카렌이다. 앞으로 이 땅은 내가 지킨다.", KingdomLetters.INTRO)
	await _wait_ready(l2)
	u.deliver_due(day + 2)
	_show("USURPER", l2, u)
	old.llm().stop()
	u.llm().stop()
	quit()
