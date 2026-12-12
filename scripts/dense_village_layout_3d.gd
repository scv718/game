extends RefCounted

## Existing production models. Scale is in world units per model unit.
const OUTBUILDING := "res://assets/production/lowpoly_town/town_shack.glb"
## [kind, x, z, door direction in degrees (0 = south), scale]
const LOTS := [
	# Tavern block: broad fronts above the tavern, a service yard behind it.
	["house", -19.0, -6.5, 0, 0.84],
	["stonehouse", -18.8, -40.0, -23, 1.10],
	["shack", -8.5, -42.9, 92, 0.93],
	["house", -33.4, -28.7, 13, 1.07],
	["shack", -45.2, -28.7, 180, 1.00],
	["stonehouse", -36.5, -43.6, -6, 1.05],
	["house", -48.8, -44.1, -2, 1.12],
	["house", -60.0, -18.8, 150, 0.99],
	["shack", -59.0, -31.4, 112, 0.96],
	["shed", -41.7, -34.4, 0, 0.81],
	["oak", -51.3, -32.9, 6, 1.62],
	["hedge", -51.8, -36.1, -7, 1.10],
	# Grocer's block: a narrow row backing onto the older houses, then a rear court.
	["shed", 10.5, -40.1, 176, 1.18],
	["house", 20.4, -42.8, 95, 0.98],
	["stonehouse", 34.8, -40.0, -74, 1.07],
	["stonehouse", 35.4, -18.5, -91, 1.04],
	["house", 46.6, -37.1, 176, 1.11],
	["shack", 59.9, -39.9, -13, 1.10],
	["house", 62.0, -12.2, 8, 1.05],
	["shed", 61.7, -22.1, -160, 1.18],
	["oak", 53.7, -26.6, 6, 1.88],
	["hedge", 41.2, -26.4, 8, 1.20],
	["hedge", 45.8, -25.7, 7, 1.22],
	# Inn block: staggered roofline along an S-shaped walk and a gated-looking garden.
	["house", -26.4, 7.8, 178, 0.97],
	["stonehouse", -53.0, 8.8, 165, 0.97],
	["shed", -16.1, 15.8, -92, 1.04],
	["stonehouse", -18.8, 27.9, -97, 1.00],
	["shed", -33.5, 30.1, 8, 1.10],
	["house", -43.2, 33.6, -20, 1.04],
	["shack", -55.5, 36.1, 2, 1.15],
	["stonehouse", -41.4, 48.4, 167, 1.05],
	["house", -25.4, 48.7, -176, 1.04],
	["shack", -16.7, 47.4, -173, 0.95],
	["stonehouse", -7.3, 48.6, -172, 0.93],
	["oak", -51.2, 46.1, 8, 2.10],
	["hedge", -50.6, 51.3, 3, 1.56],
	["hedge", -56.1, 51.0, -4, 1.51],
	["oak", -54.0, 21.8, 4, 1.74],
	["hedge", -54.4, 27.2, -5, 1.44],
	# Armourer's block: plaza-side fronts, a dogleg passage and a planted rear court.
	["house", 22.2, 10.2, 174, 0.95],
	["stonehouse", 10.0, 21.0, -92, 0.98],
	["shack", 19.1, 23.1, 100, 0.96],
	["shed", 33.0, 28.8, -3, 1.02],
	["house", 48.5, 31.4, 3, 1.06],
	["stonehouse", 61.9, 10.5, -164, 1.02],
	["shack", 62.4, 25.5, -113, 1.07],
	["shed", 54.2, 15.3, 155, 1.10],
	["house", 23.3, 45.9, -9, 1.11],
	["stonehouse", 33.3, 48.8, 91, 1.03],
	["house", 52.3, 47.6, -101, 1.02],
	["oak", 60.7, 43.9, 5, 2.24],
	["oak", 65.0, 37.3, 8, 1.60],
	["hedge", 61.3, 49.0, -7, 1.48],
	["hedge", 66.0, 47.9, -11, 1.23],
]

## Connected visual footways. Half-widths are kept separate from the buildable road network.
const LANES := [
	[Vector2(-24, 0), Vector2(-24, -17), 1.55],
	[Vector2(-24, -17), Vector2(-22, -29), 1.50],
	[Vector2(-22, -29), Vector2(-27, -37), 1.38],
	[Vector2(-27, -37), Vector2(-30, -42), 1.34],
	[Vector2(-30, -42), Vector2(-29, -50), 1.34],
	[Vector2(-27, -37), Vector2(-42, -37), 1.25],
	[Vector2(-42, -37), Vector2(-55, -39), 1.25],
	[Vector2(-55, -39), Vector2(-57, -49.8), 1.30],
	[Vector2(28.3, -30), Vector2(38, -30.5), 1.30],
	[Vector2(38, -30.5), Vector2(51.5, -31.5), 1.30],
	[Vector2(51.5, -31.5), Vector2(58, -30.2), 1.40],
	[Vector2(58, -30.2), Vector2(64, -31), 1.20],
	[Vector2(-20.0, 0), Vector2(-19.6, 9.5), 1.30],
	[Vector2(-19.6, 9.5), Vector2(-24.2, 17), 1.30],
	[Vector2(-24.2, 17), Vector2(-25, 29), 1.50],
	[Vector2(-25, 29), Vector2(-32, 37.5), 1.50],
	[Vector2(-32, 37.5), Vector2(-35, 55.9), 1.40],
	[Vector2(-32, 37.5), Vector2(-20, 38.1), 1.30],
	[Vector2(-20, 38.1), Vector2(-10, 38.6), 1.23],
	[Vector2(-10, 38.6), Vector2(0, 37.8), 1.23],
	[Vector2(28.5, 0), Vector2(27.5, 22.6), 1.40],
	[Vector2(27.5, 22.6), Vector2(26, 30.5), 1.35],
	[Vector2(26, 30.5), Vector2(36, 37), 1.55],
	[Vector2(36, 37), Vector2(41, 44), 1.45],
	[Vector2(41, 44), Vector2(43, 55.9), 1.45],
	[Vector2(26, 30.5), Vector2(17, 33.3), 1.40],
	[Vector2(17, 33.3), Vector2(9, 31), 1.25],
	[Vector2(9, 31), Vector2(0, 31), 1.25],
	[Vector2(36, 37), Vector2(45, 38.5), 1.35],
	[Vector2(45, 38.5), Vector2(56, 39.6), 1.28],
]


static func lane_distance(point: Vector2) -> float:
	var distance := INF
	for lane in LANES:
		var nearest := Geometry2D.get_closest_point_to_segment(point, lane[0], lane[1])
		distance = minf(distance, point.distance_to(nearest) - float(lane[2]))
	return distance
