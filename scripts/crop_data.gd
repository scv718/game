extends RefCounted
class_name CropData

## TASK-019-3 Crop definition (data-driven).
## 농작물 한 종류의 정의를 데이터로 분리한다. Farm3D가 배치할 CropNode3D는 이 정의를
## 참조해 growth time / raw ingredient / 시각 성장 단계 수를 결정한다.
##
## - growth_time: READY까지 걸리는 시간(초). `DESIGN_TUNING`.
## - raw_resource_id: harvest 시 VillageResources에 증가시키는 raw edible ingredient id.
## - raw_efficiency: Food raw fallback 소비 효율(가공 음식보다 낮음). `DESIGN_TUNING`.
## - stage_count: 시각 성장 단계 수(최소 표현, SEED 포함). `DESIGN_TUNING`.

var id: String = "wheat"
var display_name: String = "Wheat"
var growth_time: float = 4.0
var raw_resource_id: String = "crop"
var raw_efficiency: float = 0.5
var stage_count: int = 3
var harvest_amount: int = 1
var perennial := false

const PLANTINGS := {
	"wheat": ["밀", "crop", 4.0, 1, false],
	"carrot": ["당근", "carrot", 6.0, 2, false],
	"apple": ["사과나무", "apple", 12.0, 2, true],
	"herb": ["약초", "herb", 8.0, 2, false],
	"runebloom": ["룬꽃", "runebloom", 10.0, 1, false],  # 2026-12-11 룬 재료(Runes3D.MATERIALS), 성장 시간·수확량 임시
}


func _init(p_id: String = "wheat", p_name: String = "Wheat") -> void:
	id = p_id
	display_name = p_name


static func default_crop() -> CropData:
	return for_planting("wheat")


static func for_planting(planting_id: String) -> CropData:
	if not PLANTINGS.has(planting_id):
		return null
	var def: Array = PLANTINGS[planting_id]
	var c := CropData.new(planting_id, def[0])
	c.raw_resource_id = def[1]
	c.growth_time = def[2]
	c.harvest_amount = def[3]
	c.perennial = def[4]
	return c
