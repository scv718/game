extends StyleBox

## 지휘관의 장부(2026-12-23): 가죽 표지 위에 펼친 두 쪽. 용병 정보·지역 지도·왕국 서신이 같은 책을 쓴다.

const COVER := Color("4a2419")
const COVER_EDGE := Color("23100b")
const COVER_LINE := Color("6d3826")
const PAPER := Color("dccfb4")
const PAPER_EDGE := Color("a8957a")

var k := 1.0


## 표지 안쪽, 종이가 놓이는 자리.
static func pages(rect: Rect2, scale: float) -> Rect2:
	return rect.grow_individual(-22 * scale, -20 * scale, -22 * scale, -20 * scale)


func _draw(item: RID, rect: Rect2) -> void:
	var fill := func(area: Rect2, color: Color): RenderingServer.canvas_item_add_rect(item, area, color)
	fill.call(Rect2(rect.position + Vector2(0, 12 * k), rect.size), Color(0, 0, 0, 0.4))
	fill.call(rect, COVER_EDGE)
	fill.call(rect.grow(-4 * k), COVER_LINE)
	fill.call(rect.grow(-9 * k), COVER)
	var paper := pages(rect, k)
	for i in 3:   # 겹친 종이의 가장자리
		fill.call(paper.grow_individual((6 - i * 2) * k, 0, (6 - i * 2) * k, (6 - i * 2) * k), PAPER_EDGE.lerp(PAPER, i * 0.3))
	fill.call(paper, PAPER)
	var line := maxf(1, roundf(k))
	for i in 46:   # 종이 결
		var at := Vector2(fposmod(i * 0.6180, 1.0) * 0.94, fposmod(i * 0.3247 + 0.03, 1.0)) * paper.size
		fill.call(Rect2(paper.position + at.round(), Vector2((10 + i * 7 % 23) * k, line)), Color(PAPER_EDGE, 0.22))
	var middle := paper.get_center().x
	for i in 14:   # 가운데 접힌 골
		var w := 4.0 * k
		var shade := 0.02 + 0.30 * pow(1.0 - i / 14.0, 2)
		fill.call(Rect2(middle + i * w, paper.position.y, w, paper.size.y), Color(0.17, 0.09, 0.04, shade * 0.7))
		fill.call(Rect2(middle - (i + 1) * w, paper.position.y, w, paper.size.y), Color(0.17, 0.09, 0.04, shade))
