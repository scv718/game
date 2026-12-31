extends RefCounted

## 1단계는 읽기 전용이다. 발동 요청과 키 입력, 자동 사용 여부를 변경하지 않는다.
const P := preload("res://ui/field_hud/ink.gd")
const Hit := preload("res://ui/field_hud/hud_button.gd")
const Kit := preload("res://scripts/window_kit.gd")
const LEGENDS := ["Z", "X", "C"]
const GLYPHS := {
	"sword_pommel": ["pommel", "pommel"],
	"sword_pierce": ["pierce", "pierce"],
	"sword_heavy_cut": ["heavy_cut", "heavy_cut"],
	"e_bolt": ["stone", "stone_bolt"],
	"e_rockfall": ["stone", "rockfall"],
	"e_spikes": ["spikes", "earth_spikes"],
}


static func read(actor: Node) -> Array:
	var merc: MercenaryData = actor.merc_data
	var slots := []
	for slot in ElementSkills3D.slots_for(merc):
		var desc: Dictionary = slot.def
		if desc.get("kind", "") in ["passive", "trigger"]:
			continue
		var id := String(slot.id)
		var key: int = slot.unlock
		var cd := float(actor._skill_cds.get(id, 0.0))
		var time := float(desc.get("cooldown", 0.0)) * ElementSkills3D.passive_mod(merc, "cooldown")
		time = actor.meal_spell_cooldown(time)
		var locked := key > merc.level
		var no_target: bool = not locked and cd <= 0 and actor._target_invalid() and desc.get("kind") in ["single", "line", "cone", "fixed_shot"]
		var status := "대상 없음" if no_target else "자동 사용"
		if locked:
			status = "레벨 %d에 해제" % key
		elif cd > 0:
			status = "재사용까지 %d초" % ceili(cd)
		slots.append({"id": id, "kind": str(desc.get("kind", "")), "name": str(desc.get("name", id)), "locked": locked, "level": key,
			"cooldown": cd, "duration": time, "no_target": no_target, "status": status})
		if slots.size() == 3:
			break
	return slots


static func fill(b: Hit, d: Dictionary) -> void:
	b.data = d
	b.disabled = d.is_empty() or d.locked or d.no_target
	if not d.is_empty():
		b.describe(d.name, d.name + " · " + d.status)
	else:
		b.describe("빈 칸", "등록된 기술 없음")
	b.queue_redraw()


static func paint(b: Hit, i: int) -> void:
	var d := b.data
	if d.is_empty():
		P.stamp(b, "slot_disabled")
		return
	var title: String = d.name
	var glyph: Array = GLYPHS.get(d.id, [])
	var art: Texture2D = Kit.skill_icon(d.id, d.kind)
	var tile := "slot" if glyph.is_empty() or art != null else "slot_" + String(glyph[0])
	if d.locked and tile == "slot_heavy_cut":
		P.stamp(b, "slot_heavy_cut_locked")
	else:
		P.stamp(b, tile + b.suffix())
		var col := Color("a9998ba0") if b.disabled else Color.WHITE
		if art != null:
			b.draw_texture_rect(art, Rect2(7, 7, 58, 58), false, col)
		elif glyph.is_empty():
			# 전용 그림이 납품되지 않은 기술은 다른 기술의 그림과 섞지 않는다.
			P.label(b, Vector2(36, 35), title.replace(" ", "").left(2), 20, Color("f1d6a9") * col, 800, 0, 1)
		else:
			P.center(b, "skill_" + glyph[1], Vector2(36, 34.5), col)
		if d.locked:
			b.draw_rect(Rect2(7.5, 7.5, 57, 57), Color("0d0e1875"))
			P.center(b, "icon_lock", Vector2(36, 36))
	if not d.locked:
		if d.cooldown > 0:
			_countdown(b, d.cooldown, d.duration)
		elif not d.no_target:
			P.stamp(b, "slot_edge_ready", Vector2(-1.5, -1.5))
		P.stamp(b, "key_badge", Vector2(1, 1))
		P.label(b, Vector2(11, 11), LEGENDS[i], 14, P.INK, 800)
	var label := "레벨 %d" % int(d.level) if d.locked else title
	P.label(b, Vector2(36, 85), label, 14, P.DIM if b.disabled else P.CREAM, 0, 0, 2, 84)


static func _countdown(b: Hit, remaining: float, total: float) -> void:
	# 12시부터 시계 방향으로 걷히는 어둠. 빗변과 사각형이 만나는 점만 갱신한다.
	var a := TAU * clampf(1.0 - remaining / maxf(total, 0.01), 0.0, 1.0)
	var ray := Vector2.UP.rotated(a)
	var center := Vector2(36, 36)
	var first := center + ray * (28.5 / maxf(absf(ray.x), absf(ray.y)))
	var poly := PackedVector2Array([center, first])
	for j in 4:
		if a < PI * 0.25 + j * PI * 0.5:
			poly.append(center + Vector2(28.5, -28.5).rotated(j * PI * 0.5))
	poly.append(Vector2(36, 7.5))
	if a < TAU - 0.0001:
		b.draw_colored_polygon(poly, Color("0d0e18b8"))
	P.label(b, center, str(ceili(remaining)), 34, P.CREAM, 800, 0, 3)
