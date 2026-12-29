extends RefCounted
## Static, local-space meshes. One batched mesh per street, no physics or input nodes.
const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
const WOOD:=Color("80442c")
const HEART:=Color("542e29")
const EDGE:=Color("c58c51")
const BAND:=Color("454755")
const STEEL:=Color("9bafc0")
const BRASS:=Color("dfa64a")
const IVORY:=Color("fae3b6")
const VERDE:=Color("166654")
const BLUE:=Color("27518e")
const RED:=Color("9f3442")
var xyz:=PackedVector3Array()
var normal:=PackedVector3Array()
var tint:=PackedColorArray()
var surface:=PackedVector2Array()
var bounds: Array[Dictionary]=[]
var frame:=Transform3D.IDENTITY
var first:=0
var caption:=""
var rng:=RandomNumberGenerator.new()

func _init() -> void:
	rng.seed=8612

func place(label:String,x:float,z:float,yaw:=0.0) -> void:
	seal()
	frame=Transform3D(Basis(Y,yaw),Vector3(x,0,z))
	first=xyz.size()
	caption=label

func seal() -> void:
	if first>=xyz.size():return
	var area:=AABB(xyz[first],Vector3.ZERO)
	for i in range(first,xyz.size()):
		area=area.expand(xyz[i])
	bounds.append({"id":caption,"rect":Rect2(area.position.x,area.position.z,area.size.x,area.size.z),
		"box":area,"triangles":(xyz.size()-first)/3})
	first=xyz.size()

func emit(parent:Node3D,title:String,mat:Material) -> MeshInstance3D:
	seal()
	var a:=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=xyz
	a[Mesh.ARRAY_COLOR]=tint
	a[Mesh.ARRAY_NORMAL]=normal
	a[Mesh.ARRAY_TEX_UV]=surface
	var model:=ArrayMesh.new()
	model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	model.surface_set_material(0,mat)
	var obj:=MeshInstance3D.new()
	obj.mesh=model
	obj.name=title
	parent.add_child(obj)
	return obj

func face(a:Vector3,b:Vector3,c:Vector3,col:Color,outward:=Vector3.ZERO,metal:=false) -> void:
	var n:=(c-a).cross(b-a)
	if n.length_squared()<.000000000001:return
	n=n.normalized()
	if n.dot(outward)<0.:
		var saved:=b
		b=c
		c=saved
		n=-n
	var shade:=Vector2(.438,.37) if metal else Vector2(.0,.834)
	var wc:=frame.basis*n
	for p in [a,b,c]:
		xyz.append(frame*p)
		normal.append(wc)
		tint.append(col)
		surface.append(shade)

func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,col:Color,outward:=Vector3.ZERO,metal:=false) -> void:
	face(a,b,c,col,outward,metal)
	face(a,c,d,col,outward,metal)

func box(o:Vector3,size:Vector3,col:Color,metal:=false) -> void:
	var a:=X*size.x*.5
	var b:=Y*size.y*.5
	var c:=Z*size.z*.5
	for sign0:float in [-1.,1.]:
		var p:=o+a*sign0
		quad(p-b-c,p+b-c,p+b+c,p-b+c,col,a*sign0,metal)
		p=o+b*sign0
		quad(p-a-c,p+a-c,p+a+c,p-a+c,col,b*sign0,metal)
		p=o+c*sign0
		quad(p-a-b,p+a-b,p+a+b,p-a+b,col,c*sign0,metal)

func rod(a:Vector3,b:Vector3,rad0:float,rad1:float,color:Color,sides:=7,metal:=false,lids:=true) -> void:
	var axis:=(b-a).normalized()
	var u:=axis.cross(Y if absf(axis.y)<.91 else X).normalized()
	var w:=axis.cross(u)
	for i in sides:
		var t:float=TAU*(i+.5)/sides
		var r:=u*cos(t)+w*sin(t)
		var s:=u*cos(t+TAU/sides)+w*sin(t+TAU/sides)
		quad(a+r*rad0,b+r*rad1,b+s*rad1,a+s*rad0,color,r+s,metal)
		if lids:
			face(b,b+r*rad1,b+s*rad1,color,axis,metal)
			face(a,a+s*rad0,a+r*rad0,color,-axis,metal)

func jewel(o:Vector3,r:float,h:float,col:Color,n:=5,metal:=false) -> void:
	rod(o-Y*h*.51,o,0,r,col,n,metal,false)
	rod(o,o+Y*h*.49,r,0,col,n,metal,false)

func link(a:Vector3,b:Vector3,r:float,col:Color,metal:=false) -> void:
	rod(a,b,r,r,col,4,metal)

func band(o:Vector3,r:float,h:float,col:Color,metal:=false,sides:=10) -> void:
	rod(o-Y*h*.5,o+Y*h*.5,r,r,col,sides,metal)

func post(p:Vector3,h:float) -> void:
	var top:=p+h*Y
	box(p+Y*h*.5,Vector3(.135,h,.135),WOOD)
	box(p+Y*.25,Vector3(.21,.48,.21),HEART)
	box(p+Y*.47,Vector3(.235,.09,.235),BRASS,true)
	box(top-Y*.12,Vector3(.22,.18,.22),HEART)
	box(top,Vector3(.24,.10,.24),BRASS,true)
	jewel(top+Y*.172,.142,.32,BRASS,6,true)
