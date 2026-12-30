extends RefCounted

## 월드맵 채집을 위한 자원 ID와 꾸러미. 광물·물약까지 담는 창고와 ID를 공유한다.
const NAMES := {
	"herb": "기본 약초",
	"herb_water_mugwort": "물쑥",
	"herb_honeywort": "꿀풀",
	"herb_windroot": "바람뿌리",
	"herb_red_nettle": "붉은쐐기풀",
	"herb_stonemoss": "돌이끼",
	"herb_mistleaf": "물안개잎",
	"herb_silver_bellflower": "은방울꽃",
	"herb_frost_mugwort": "서리쑥",
	"herb_shadeleaf": "그늘잎",
	"herb_mooneye_flower": "달눈꽃",
	"herb_juniper_shoot": "향나무순",
	"herb_snowlight_flower": "설광꽃",
	"herb_lilyroot": "백합뿌리",
	"herb_crystalgrass": "수정초",
	"herb_sandroot": "모래뿌리",
	"herb_ash_aloe": "잿빛알로에",
	"herb_golden_thistle": "황금엉겅퀴"
}

const USES := {
	"herb": [
	  "치유",
	  "상급 치유",
	  "해빙",
	  "진화",
	  "해독",
	  "지혈",
	  "둔화 해제",
	  "공포 완화",
	  "실명 해제",
	  "석화 완화",
	  "침묵 해제",
	  "회복 저해 해제",
	  "힘",
	  "광폭",
	  "집중",
	  "사냥꾼의 정수",
	  "철갑",
	  "수호막",
	  "돌가죽",
	  "청동 수액",
	  "흑유리 물약",
	  "물안개 물약",
	  "모래뿌리 물약",
	  "원기",
	  "그늘잎 물약"
	],
	"herb_water_mugwort": [
	  "해독",
	  "둔화 해제"
	],
	"herb_honeywort": [
	  "지혈",
	  "공포 완화",
	  "청동 수액",
	  "원기"
	],
	"herb_windroot": [
	  "힘"
	],
	"herb_red_nettle": [
	  "광폭",
	  "사냥꾼의 정수"
	],
	"herb_stonemoss": [
	  "석화 완화",
	  "돌가죽",
	  "모래뿌리 물약"
	],
	"herb_mistleaf": [
	  "철갑",
	  "수호막",
	  "물안개 물약"
	],
	"herb_silver_bellflower": [
	  "침묵 해제",
	  "회복 저해 해제"
	],
	"herb_frost_mugwort": [
	  "해빙"
	],
	"herb_shadeleaf": [
	  "그늘잎 물약"
	],
	"herb_mooneye_flower": [
	  "집중",
	  "사냥꾼의 정수"
	],
	"herb_juniper_shoot": [
	  "공포 완화"
	],
	"herb_snowlight_flower": [
	  "실명 해제"
	],
	"herb_lilyroot": [
	  "회복 저해 해제"
	],
	"herb_crystalgrass": [
	  "석화 완화",
	  "흑유리 물약"
	],
	"herb_sandroot": [
	  "모래뿌리 물약"
	],
	"herb_ash_aloe": [
	  "진화"
	],
	"herb_golden_thistle": [
	  "청동 수액"
	]
}

const SITES := {
	"home": {
	  "fee": 0,
	  "regrow": 1,
	  "stock": {
	    "herb": 6
	  },
	  "location": "벌목장 옆 야생 초지 · 일꾼 현장 반납"
	},
	"old_beacon": {
	  "fee": 2,
	  "regrow": 2,
	  "stock": {
	    "herb_frost_mugwort": 2,
	    "herb_ash_aloe": 1
	  },
	  "location": "봉화대 평지의 그늘·돌담 주변 · 북부 진입 전 첫 보급"
	},
	"river_store": {
	  "fee": 2,
	  "regrow": 2,
	  "stock": {
	    "herb_water_mugwort": 3,
	    "herb_honeywort": 3,
	    "herb_sandroot": 1
	  },
	  "location": "강가 둑길의 물쑥·꿀풀과 나루 자갈밭에 소량 모래뿌리"
	},
	"herb_pass": {
	  "fee": 4,
	  "regrow": 2,
	  "stock": {
	    "herb_windroot": 3,
	    "herb_red_nettle": 2,
	    "herb_stonemoss": 2
	  },
	  "location": "산길 양지와 바위 틈 · 붉은쐐기풀 두 개로 광폭 1병"
	},
	"pine_pass": {
	  "fee": 4,
	  "regrow": 2,
	  "stock": {
	    "herb_ash_aloe": 3,
	    "herb_juniper_shoot": 2,
	    "herb_shadeleaf": 2,
	    "herb_mooneye_flower": 1
	  },
	  "location": "남행 산길의 마른 사면과 숲 경계 · 달눈꽃은 선행 1개"
	},
	"mirse": {
	  "fee": 6,
	  "regrow": 3,
	  "stock": {
	    "herb_mistleaf": 4,
	    "herb_frost_mugwort": 3,
	    "herb_silver_bellflower": 2,
	    "herb_snowlight_flower": 1
	  },
	  "location": "호숫가의 물안개잎과 그늘진 북행 길목의 설광꽃"
	},
	"frost_fort": {
	  "fee": 8,
	  "regrow": 3,
	  "stock": {
	    "herb_frost_mugwort": 6,
	    "herb_snowlight_flower": 4
	  },
	  "location": "눈 덮인 성채 바깥 비탈과 바람막이"
	},
	"pinewind": {
	  "fee": 8,
	  "regrow": 3,
	  "stock": {
	    "herb_mooneye_flower": 4,
	    "herb_shadeleaf": 4,
	    "herb_juniper_shoot": 3
	  },
	  "location": "숲의 수관 아래와 숲 가장자리"
	},
	"willow": {
	  "fee": 6,
	  "regrow": 3,
	  "stock": {
	    "herb_water_mugwort": 3,
	    "herb_lilyroot": 2
	  },
	  "location": "버들 둔치 · 갈대 요새·침수 신전 진입 전"
	},
	"mist_ferry": {
	  "fee": 8,
	  "regrow": 4,
	  "stock": {
	    "herb_water_mugwort": 4,
	    "herb_lilyroot": 4,
	    "herb_mistleaf": 4
	  },
	  "location": "나루 둔치와 습지 가장자리"
	},
	"dunkel": {
	  "fee": 6,
	  "regrow": 3,
	  "stock": {
	    "herb_crystalgrass": 2,
	    "herb_stonemoss": 3
	  },
	  "location": "산악 채석 흔적 주변 · 쇠문 진입 전"
	},
	"iron_fort": {
	  "fee": 8,
	  "regrow": 3,
	  "stock": {
	    "herb_crystalgrass": 6,
	    "herb_stonemoss": 5
	  },
	  "location": "산성 기슭의 광맥 노두와 돌무더기"
	},
	"three_wells": {
	  "fee": 6,
	  "regrow": 3,
	  "stock": {
	    "herb_golden_thistle": 2,
	    "herb_ash_aloe": 3,
	    "herb_sandroot": 2
	  },
	  "location": "솔고개 지나 첫 사막 경계 · 우물 사이 건조 지대"
	},
	"sand_fort": {
	  "fee": 8,
	  "regrow": 3,
	  "stock": {
	    "herb_sandroot": 4,
	    "herb_ash_aloe": 5,
	    "herb_golden_thistle": 3
	  },
	  "location": "건조한 사면과 성채 바깥 배수로"
	}
}

static func describe(stock: Dictionary) -> String:
	var lines := PackedStringArray()
	for id in stock:
		lines.append("%s %d" % [NAMES.get(id, id), stock[id]])
	return " · ".join(lines)
