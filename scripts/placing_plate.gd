extends PanelContainer

## 짓는 동안 화면 아래에 거는 판: 무엇을 얼마에 짓는지, 돌리기, 그만두기.
const Kit := preload("res://scripts/window_kit.gd")
const TURNS := ["town_wall", "stone_wall", "house", "watchtower", "mage_tower", "move"]

var _hud: Control
var _k: float
var _asset := ""


func _init(hud: Control, unit: float) -> void:
	_hud = hud
	_k = unit
	name = "PlacingPlate"
	theme = Kit.theme(Kit.ROOM, _k)
	theme_type_variation = "Board"
	hide()


func show_asset(asset: String) -> void:
	if asset == _asset:
		return
	_asset = asset
	Kit.clear(self)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(18 * _k))
	add_child(row)
	var path := "res://ui/build/%s.png" % asset
	var frame := Kit.board(row, "Socket")
	var art := Kit.picture(frame, load(path) if ResourceLoader.exists(path) else _hud._icon("dock_move"), Vector2(100, 62) * _k)
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var words := VBoxContainer.new()
	words.custom_minimum_size.x = 130 * _k
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(words)
	Kit.label(words, "옮기기" if asset == "move" else _hud._title_of(asset), "Title")
	var cost := HBoxContainer.new()
	cost.add_theme_constant_override("separation", roundi(12 * _k))
	words.add_child(cost)
	var needs: Dictionary = {} if asset == "move" else _hud._cost_of(asset)
	for id in needs:
		Kit.price(cost, id, int(needs[id]), _k, 16)
	var how := VBoxContainer.new()
	how.custom_minimum_size.x = 190 * _k
	how.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(how)
	Kit.label(how, "건물을 누르고 새 자리를 누릅니다" if asset == "move" else "시작과 끝을 누르면 깔립니다" if asset.begins_with("road_") else "누른 자리에 짓습니다")
	if asset in TURNS:
		Kit.label(how, "R  돌리기", "Small")
	var stop := Button.new()
	stop.name = "StopBuilding"
	stop.text = "그만두기"
	stop.tooltip_text = "건설 목록으로 (Esc)"
	stop.focus_mode = FOCUS_NONE
	stop.size_flags_vertical = SIZE_SHRINK_CENTER
	stop.custom_minimum_size = Vector2(120, 48) * _k
	stop.pressed.connect(_hud.toggle_build)
	row.add_child(stop)


func fit(view: Vector2, left: float, right: float) -> void:
	reset_size()
	position = Vector2(clampf(view.x * 0.515 - size.x * 0.5, left, maxf(left, right - size.x)), view.y - size.y - 14 * _k).round()
