extends RefCounted
## Day-one compact layout only. Segments are used for the art mask, planters
## and the route checks. Never register these display strips as player roads.
enum { MARKET, HOME, DEFENCE, CIVIC }
const RASTER := 1024
const SAMPLES := 4.0
const LIMIT := 3.2
var routes: Array[Dictionary] = []
var courts: Array[Dictionary] = []

func _street(district: int, width: float, waypoints: Array) -> void:
	for i in range(1, waypoints.size()):
		routes.append({"a": Vector2(waypoints[i-1][0],waypoints[i-1][1]),
				"b": Vector2(waypoints[i][0],waypoints[i][1]), "r": width*.5, "id":district})

func _court(district: int, p: Vector2, size: Vector2, radius: float) -> void:
	courts.append({"at":p,"half":size*.5,"corner":radius,"id":district})

func _init() -> void:
	# The open centre belongs to the sun compass fountain. Keep its spokes clear.
	_street(CIVIC, 7.0, [[-67,0],[59.8,0]])
	_street(CIVIC, 5.5, [[58.5,0],[69,0]])
	_street(CIVIC, 4.7, [[89.4,0],[113.7,0]])
	_street(CIVIC, 5.8, [[0,-14],[0,108.75]])
	for x in [-79,-53.5,-30,33.7]:
		_street(CIVIC, 3.5, [[x,2.8],[x,8.9]])
	for x in [-67.6,-33.52,38.64]:
		_street(CIVIC, 3.5, [[x,-2.8],[x,-6.8]])
	_street(CIVIC, 3.2, [[0,55.0],[-39,55.0],[-48.24,56.5],[-48.24,61.2]])
	_street(CIVIC, 3.1, [[-47,56.5],[-55.5,55.0],[-57.6,49.5],[-64,45.6],[-64,48.25]])
	_street(CIVIC, 2.9, [[-39,55.0],[-39,41],[-39,30],[-30,24.25],[-30,20.8]])
	_street(CIVIC, 3.0, [[-39,55.0],[-34,58.75],[-34,65.45]])
	_street(CIVIC, 3.0, [[0,55.0],[27,55.0],[34,60],[34,65.25]])

	# Courtyard galleries remain in their original scale beside the manor.
	_street(CIVIC, 3.1, [[34,60],[56,61.5],[70,55.2],[78.5,52]])
	_street(CIVIC, 3.0, [[-64,45.6],[-73.4,53],[-81,58],[-81,67]])
	_street(CIVIC, 3.2, [[-39,31.5],[-51.4,31.5]])
	_street(CIVIC, 2.65, [[-81,67],[-81,73.45],[-68,77.6],[-28,79.95],[0,79.95]])
	# Trade. A double-width delivery street opens onto a cut-corner market.
	_street(MARKET, 6.2, [[0,-12.0],[0,-94]])
	_street(CIVIC, 5.0, [[0,-93.5],[0,-103.88]])
	_street(MARKET, 5.8, [[0,-31.5],[-12,-31.5],[-28,-45.5],[-38,-45.5]])
	_court(MARKET, Vector2(-29.75,-45.5), Vector2(21,24.5), 4.75)
	_court(MARKET, Vector2(-31.62,-34.7), Vector2(5.1,6.4), .92)
	_court(MARKET, Vector2(-30.68,-54.42), Vector2(5.1,6.8), .92)
	_court(MARKET, Vector2(11.05,-45.38), Vector2(11.6,6.26), 1.36)
	_court(DEFENCE, Vector2(-92.5,51.85), Vector2(3.8,8.5), .9)
	_street(MARKET, 4.8, [[-29.5,-55.5],[-29.5,-68.0],[-29.5,-74.5],[-21,-81.5],[0,-81.5]])
	_street(MARKET, 3.6, [[-31,-58.5],[-58,-58.5],[-64,-50.0],[-64,-39],[-74,-39]])
	_street(CIVIC, 3.2, [[-64,-39],[-64,-22],[-67.6,-18]])
	_street(MARKET, 3.2, [[-29.5,-68],[-37,-68]])
	_street(CIVIC, 3.4, [[41,-38.5],[52,-38.5],[56.5,-46.5],[65,-46.5],[78.5,-44.8]])
	_street(CIVIC, 3.0, [[56.5,-46.5],[52,-56.5]])
	_street(CIVIC, 3.0, [[65,-46.5],[70,-59.5]])
	_street(MARKET, 3.8, [[0,-39.2],[23,-39.2],[33,-38.5],[41,-38.5]])
	_street(MARKET, 4.1, [[0,-69.2],[22.25,-69.2],[26.25,-69.36]])
	_street(MARKET, 3.7, [[21.3,-39.2],[21.3,-69.2]])
	_court(MARKET, Vector2(0,-56.48), Vector2(12.4,17.1), 2.8)
	_court(MARKET, Vector2(0,-79.3), Vector2(12.2,13.25), 2.8)
	_street(MARKET, 3.5, [[32.7,-39.0],[32.7,-28.1],[38.64,-24.3]])
	# The brick lane unwinds across the front gardens, keeping two continuous exits.
	_street(HOME, 3.2, [[0,25],[-6.4,25.5]])
	_street(HOME, 3.2, [[0,24],[6,24]])
	_street(HOME, 3.2, [[0,43.25],[5.25,43.25]])
	_street(HOME, 3.2, [[0,34.7],[10.6,34.7],[18.45,36.1],[29.5,36.1],[37.45,36.25],[41.7,36.25]])
	_street(HOME, 3.2, [[18.45,36.1],[18.95,46],[18,55.0]])
	_street(HOME, 3.2, [[18.45,36.1],[18.45,28.65],[23.55,28.65]])
	_street(HOME, 3.1, [[18.95,46],[22.5,46]])
	_street(HOME, 3.0, [[37.45,36.25],[38.5,48.2],[34,60]])
	# Paved drill approach. Keep the gate opening and the line of the gate guards free.
	_street(DEFENCE, 7.6, [[-108.72,0],[-65.5,0]])
	_street(DEFENCE, 6.8, [[-91.1,0],[-91.1,18.75],[-86.75,24.8],[-86.75,28.8]])
	_street(DEFENCE, 4.8, [[-86.75,0],[-86.75,-6.5]])
	_street(DEFENCE, 4.2, [[-86.75,24.9],[-72,24.9],[-69,29.1],[-69,40.0],[-64,45.6]])
	_street(DEFENCE, 4.1, [[-69,38],[-73.5,38]])
	_court(DEFENCE, Vector2(-86.75,25.95), Vector2(17.5,7.8), 2.8)

func blocks(plot: Rect2, pad: float) -> bool:
	for c in courts:
		if Rect2(c.at - c.half,c.half*2.0).grow(pad).intersects(plot):
			return true
	for line in routes:
		if not Rect2(line.a, line.b - line.a).abs().grow(line.r+pad).intersects(plot):
			continue
		var box := plot.grow(line.r+pad)
		var cut := AABB(Vector3(box.position.x,-1,box.position.y),Vector3(box.size.x,2,box.size.y))
		if cut.intersects_segment(Vector3(line.a.x,0,line.a.y),Vector3(line.b.x,0,line.b.y)) != null:
			return true
	return false

# Store four signed distances, not display colours. The CPU visits only the cells
# within each stamp's support. The ground fragment uses one filtered texture read.
func bake() -> Texture2D:
	var pixels := PackedByteArray()
	pixels.resize(RASTER*RASTER*4)
	for r in routes:
		_stamp(pixels,r.id,r.a,r.b,Vector2.ZERO,r.r)
	for r in courts:
		_stamp(pixels,r.id,r.at,r.at,r.half - Vector2.ONE*r.corner,r.corner)
	return ImageTexture.create_from_image(Image.create_from_data(RASTER,RASTER,false,Image.FORMAT_RGBA8,pixels))

func _stamp(pixels: PackedByteArray, channel:int, a:Vector2, b:Vector2, half:Vector2, radius:float) -> void:
	var shift := Vector2.ONE * (RASTER*.5 - .5)
	var from := a*SAMPLES + shift
	var to := b*SAMPLES + shift
	var reach := (half+Vector2.ONE*(radius+LIMIT))*SAMPLES
	var start := Vector2i((from.min(to)-reach).floor().max(Vector2.ZERO))
	var stop := Vector2i((from.max(to)+reach).ceil().min(Vector2.ONE*(RASTER-1)))
	var delta := to-from
	var inv := delta/maxf(0.0001,delta.length_squared())
	var inner := half*SAMPLES
	var curve := radius*SAMPLES
	var slope := 127.5/(SAMPLES*LIMIT)
	for v in range(start.y,stop.y+1):
		var index := (v*RASTER+start.x)*4+channel
		for u in range(start.x,stop.x+1):
			var p := Vector2(u,v)-from
			var q := (p-delta*clampf(p.dot(inv),0,1)).abs()-inner
			var signed_d := q.max(Vector2.ZERO).length()+minf(maxf(q.x,q.y),0.0)-curve
			pixels[index]=maxi(pixels[index],mini(roundi(127.5-signed_d*slope),255))
			index += 4
