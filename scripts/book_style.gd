extends StyleBox

## 지휘관의 장부: 나무판에 붙인 양피지 두 장. 용병 정보·지역 지도·왕국 서신이 같은 책을 쓴다.

const Timber := preload("res://scripts/timber.gd")
const COVER := Color("4a2419")
const COVER_EDGE := Color("23100b")
const COVER_LINE := Color("6d3826")
const PAPER := Color("dccfb4")
const PAPER_EDGE := Color("a8957a")

var k := 1.0


## 표지 안쪽, 종이가 놓이는 자리.
static func pages(rect: Rect2, scale: float) -> Rect2:
	return rect.grow_individual(-16 * scale, -16 * scale, -16 * scale, -16 * scale)


var _held: Array = []


func _draw(item: RID, rect: Rect2) -> void:
	_held.clear()
	var unit := k * 1.25
	Timber.paint(item, rect, "board", unit, Color.WHITE, 12.0 * unit, _held)
	var paper := pages(rect, k)
	var half := paper.size.x / 2
	for side in 2:   # 두 쪽을 따로 붙인 양피지 두 장
		Timber.paint(item, Rect2(paper.position + Vector2(half * side + (3 * k if side else 0.0), 0), Vector2(half - 3 * k, paper.size.y)), "paper", unit, Color.WHITE, 0.0, _held)
