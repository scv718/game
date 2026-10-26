extends SceneTree

var _failures: int = 0

func _check(cond: bool, msg: String) -> void:
    if cond:
        print("PASS: " + msg)
    else:
        _failures += 1
        print("FAIL: " + msg)

func _init() -> void:
    call_deferred("_run")

func _run() -> void:
    # 실제 roster API(get_mercenary)로 등록된 용병 데이터를 조회한다. 존재하지 않는
    # get_mercenary_data를 호출하면 스크립트 오류로 quit()에 도달하지 못해 멈췄다.
    # 아래 장비 검사는 조건 없이 모두 실행한다. weapon/armor/accessory는 V3-006 당시의
    # 기대이며 최종 슬롯 설계가 아니다(INTERFACES §4). 장비 시스템이 없으면 FAIL로 끝난다.
    var mercenary_roster = root.get_node_or_null("MercenaryRoster")
    _check(mercenary_roster != null, "autoload available: MercenaryRoster")

    var data: MercenaryData = null
    if mercenary_roster != null:
        mercenary_roster.add_mercenary(MercenaryData.new("v3006_m1", "V3006", MercenaryData.MercClass.SWORDSMAN))
        data = mercenary_roster.get_mercenary("v3006_m1")
    _check(data != null, "registered mercenary data available via get_mercenary")
    if data == null:
        data = MercenaryData.new("v3006_fallback", "V3006", MercenaryData.MercClass.SWORDSMAN)

    for method in ["get_weapon", "get_armor", "get_accessory", "equip_weapon", "unequip_weapon",
            "equip_armor", "unequip_armor", "equip_accessory", "unequip_accessory",
            "get_attack_bonus", "get_defense_bonus"]:
        _check(data.has_method(method), "MercenaryData has " + method)

    print("V3006_EQUIPMENT=" + ("PRESENT" if data.has_method("get_attack_bonus") else "NOT_IMPLEMENTED"))
    print("RESULT=" + ("PASS" if _failures == 0 else "FAIL"))
    quit(0 if _failures == 0 else 1)
