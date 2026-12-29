extends "res://scripts/district_art/joinery.gd"
## All furniture dimensions refer to real lots in the compact day-one study.
const CLOTH = preload("res://scripts/district_art/street_goods.gdshader")
const OCHRE := Color("d38c33")
const MID_GREEN := Color("52803a")
const SPRING := Color("8eae4b")
const DARK_GREEN := Color("24502f")
const BRICK := Color("ab5739")
const WINE := Color("a8333c")

func lantern(o:Vector3) -> void:
	rod(o-Y*.39,o+Y*.17,.208,.229,Color("ffbc52"),6)
	rod(o+Y*.16,o+Y*.34,.302,.07,BAND,6,true)
	band(o+Y*.16,.284,.062,BRASS,true,6)
	band(o-Y*.38,.239,.077,BRASS,true,6)
	for i in 6:
		var p:=o+Vector3(.219*cos(TAU*i/6.),0,.219*sin(TAU*i/6.))
		link(p+.15*Y,p-.36*Y,.024,HEART)
	jewel(o-Y*.49,.114,.174,BRASS,6,true)

func pennants(a:Vector3,b:Vector3,dip:float,n:int,tone:Color) -> void:
	for i in n:
		var f:=i/float(n)
		var g:=(i+1)/float(n)
		var left:=a.lerp(b,f)-Y*(4*f*(1-f)*dip)
		var right:=a.lerp(b,g)-Y*(4*g*(1-g)*dip)
		var mid:=left.lerp(right,.5)
		var hang:=Y*(.39+.25*float(i%2))+.083*X
		link(left,right,.019,HEART)
		var p:=left.lerp(right,.123)
		var q:=left.lerp(right,.877)
		var col:Color=[tone,IVORY,RED,BRASS][i%4]
		face(p,q,mid-hang,col,X)

func grapes(o:Vector3,col:Color) -> void:
	rod(o-Y*.19,o,.225,.35,Color("a16839"),7)
	band(o,.38,.06,EDGE,false,7)
	for i in 5:
		var t:=TAU*i/5.
		var p:=o+Vector3(.201*cos(t),.115,.201*sin(t))
		jewel(p,.144,.241,col.lightened(.044*(i%3)))
	jewel(o+Y*.192,.156,.294,col)
	face(o+Y*.33,o+Vector3(.05,.39,.235),o+Vector3(.117,.29,.151),SPRING,Y)

func awning_point(f:float,g:float) -> Vector3:
	return Vector3(-1.035+2.28*g,3.28-.69*g-.27*sin(PI*g)-.106*(1.-f*f),2.44*f)

func stall(silk:bool) -> void:
	var colour:=Color("1c7776") if silk else RED
	# Canopy bows along and across the frame. A separate scalloped fly edge.
	for sign0:float in [-1.,1.]:
		post(Vector3(-1.036,.0,sign0*2.36),3.23)
		post(Vector3(.904,.0,sign0*2.36),2.49)
		link(Vector3(-1.09,3.23,sign0*2.36),Vector3(1.21,2.51,sign0*2.36),.091,EDGE)
		link(Vector3(.909,1.759,sign0*2.36),Vector3(.146,2.67,sign0*2.36),.083,WOOD)
		link(Vector3(-.973,.25,sign0*2.36),Vector3(-.973,1.28,0),.09,WOOD)
		lantern(Vector3(1.05,1.93,sign0*2.31))
	for i in 9:
		var f:=i/4.5-1.
		var k:=(i+1)/4.5-1.
		var stripe:=colour if i%2==0 else IVORY
		for j in 5:
			var a:=j*.2
			var b:=(j+1)*.2
			quad(awning_point(f,a),awning_point(k,a),awning_point(k,b),awning_point(f,b),stripe,Y)
		var left:=awning_point(f,1.)
		var right:=awning_point(k,1.)
		var flap:=Vector3(.019,-.27,0.)
		var mid:=(left+right)*.5+flap-.15*Y
		quad(left,right,right+flap,left+flap,stripe,X)
		face(left+flap,right+flap,mid,stripe,X)
		link(left+flap,mid,.025,BRASS)
		link(right+flap,mid,.025,BRASS)
		if i%2==0:jewel(mid-Y*.063,.054,.127,BRASS,5,true)
	box(Vector3(.525,.576,0),Vector3(.89,1.081,4.47),HEART)
	for i in 9:
		box(Vector3(.985,.598,(i-4)*.488),Vector3(.073,.994,.459),WOOD.lightened(.081*(i%3)))
	for y in [.146,.975]:
		box(Vector3(1.033,y,0),Vector3(.09,.123,4.51),HEART)
	box(Vector3(.565,1.146,0),Vector3(1.196,.146,4.72),EDGE)
	if silk:
		for i in 5:
			var col:Color=[RED,BLUE,IVORY,OCHRE,VERDE][i]
			var mid:=Vector3(.764,1.239,(i-2)*.823)
			box(mid,Vector3(.823,.075,.729),col)
			box(mid+Vector3(.412,-.279,0),Vector3(.047,.612,.728),col)
			box(mid+Vector3(.441,-.485,0),Vector3(.029,.059,.745),BRASS)
			rod(mid+Vector3(-.359,.156,0),mid+Vector3(.436,.156,0),.17,.17,col.lightened(.147),8)
			rod(mid+Vector3(.442,.156,0),mid+Vector3(.467,.156,0),.087,.087,HEART,8)
		pennants(Vector3(-1.016,2.78,-2.36),Vector3(-1.016,2.78,2.36),.407,7,VERDE)
	else:
		for i in 5:
			var fruit:Color=[Color("bf3546"),BRASS,SPRING,Color("995489"),WINE][i]
			grapes(Vector3(.595,1.392,(i-2)*.836),fruit)

func shield(p:Vector3,clan:Color) -> void:
	var rim:=PackedVector3Array()
	rim.append(p+Z*.51+Y*.53)
	rim.append(p+Y*.64)
	rim.append(p-Z*.51+Y*.53)
	rim.append(p-Z*.48-Y*.14)
	rim.append(p-Y*.79)
	rim.append(p+Z*.48-Y*.14)
	for i in 6:
		var a:=rim[i]
		var b:=rim[(i+1)%6]
		var c:=p.lerp(a,.82)+X*.04
		var d:=p.lerp(b,.82)+X*.04
		quad(a,b,d,c,BRASS,X,true)
		face(c,d,p+X*.115,clan if i<3 else clan.darkened(.15),X)
	var front:=p+X*.13
	quad(front+Y*.44,front+Z*.28,front-Y*.5,front-Z*.28,IVORY,X)
	rod(front,front+X*.14,.163,.078,BAND,8,true)
	rod(front+X*.14,front+X*.19,.079,.035,BRASS,8,true)

func armoury() -> void:
	for v:float in [-1.,1.]:
		var base:=Z*(v*2.97)
		box(base+Y*.103,Vector3(1.25,.205,.235),HEART)
		link(base+.51*X+.166*Y,base+2.12*Y,.145,WOOD)
		link(base-.51*X+.166*Y,base+2.12*Y,.145,WOOD)
		box(base+Y*2.05,Vector3(.235,.23,.235),BRASS,true)
	for h in [.37,1.39,1.94]:
		box(Vector3(.027,h,0),Vector3(.221,.19,6.125),WOOD)
		box(Vector3(.119,h+.058,0),Vector3(.054,.043,6.1),EDGE)
	for i in 8:
		var start:=.122*Y+Z*((i-3.5)*.678)-X*.24
		var end:=start+Y*(3.56+.183*(i%2))-Z*.225
		rod(start,end,.068,.059,EDGE,6)
		band(end,.121,.31,BAND,true,6)
		band(end+Y*.115,.135,.066,BRASS,true,6)
		var tip:=end+Y*.91-.039*Z
		var centre:=end+Y*.40+.101*X
		for side:float in [-1.,1.]:
			var barb:=end+Y*.373+Z*side*.233
			face(tip,barb,centre,STEEL if side>0 else Color("7a8799"),X,true)
			face(barb,end+.112*Y,centre,Color("5c6978"),X,true)
	for i in 4:
		shield(Vector3(.287,1.08,(i-1.5)*1.462),BLUE if i%2==0 else Color("8a3436"))

func banner() -> void:
	# Broad swallowtail and a gilt stitched diamond, recognisable at the village zoom.
	box(.12*Y,Vector3(.77,.24,.77),Color("726971"))
	box(.325*Y,Vector3(.548,.21,.548),Color("a39783"))
	rod(.44*Y,5.09*Y,.113,.077,HEART,7)
	for y in [.63,2.5,4.69,5.08]:band(Y*y,.156,.119,BRASS,true,8)
	jewel(5.39*Y,.196,.62,BRASS,6,true)
	link(4.65*Y+1.079*Z,4.65*Y-1.079*Z,.085,BRASS,true)
	for side:float in [-1.,1.]:
		jewel(4.65*Y+1.095*Z*side,.105,.249,BRASS,6,true)
		var a:=.113*X+4.6*Y
		var b:=.281*X+2.81*Y
		quad(a,a+.853*Z*side,b+.802*Z*side,b,BLUE.lightened(.067*(1.-side)),X)
		face(b,b+.802*Z*side,b+.77*Z*side-.96*Y,BLUE,X)
		link(a+.857*Z*side,b+.813*Z*side,.063,BRASS)
		link(b,b+.77*Z*side-.96*Y,.057,BRASS)
	var mid:=.298*X+3.694*Y
	quad(mid+.642*Y,mid+.389*Z,mid-.641*Y,mid-.389*Z,IVORY,X)
	quad(mid+.345*Y+.02*X,mid+.205*Z+.02*X,mid-.345*Y+.02*X,mid-.205*Z+.02*X,BRASS,X,true)

func garden(white:bool) -> void:
	# Close-set palings behind rosemary and small clusters of hollyhocks.
	var stain:=Color("b27446") if not white else Color("cfb683")
	for h in [.277,.867]:
		box(Vector3(-.376,h,0),Vector3(.128,.168,6.6),HEART)
	for i in 13:
		var p:=Vector3(-.287,0,(i-6)*.511)
		var height:=1.032+.092*sin(i*1.67)
		if i%6==0:
			box(p+Y*.64,Vector3(.25,1.28,.27),HEART)
			box(p+Y*1.27,Vector3(.34,.114,.34),stain)
			jewel(p+1.435*Y,.21,.296,stain,4)
		else:
			box(p+.5*height*Y,Vector3(.132,height,.337),stain)
			rod(p+height*Y,p+(height+.24)*Y,.185,.02,stain,4)
		for row in 2:
			var stem:=p+X*(.27+row*.332)+Z*rng.randf_range(-.117,.117)
			var top:=stem+Y*rng.randf_range(.35,.91)+X*rng.randf_range(-.072,.096)
			jewel(stem+.247*Y,.363,.581,DARK_GREEN if row==0 else MID_GREEN,6)
			jewel(top-.127*Y,.259,.437,SPRING if i%3==1 else MID_GREEN,5)
			if (i+row)%3==0:continue
			var flower:Color=[Color("ef9867"),Color("f2d28c"),Color("de5664"),Color("b99ed5")][(i+row*2)%4]
			jewel(top+Y*.07,.207,.28,flower)
			jewel(top+Y*.216,.081,.09,IVORY)

func washing() -> void:
	for v:float in [-1.,1.]:
		post(Z*(v*3.27),2.74)
		link(Z*(v*3.26)+Y*.206+.54*X,Z*(v*3.26)+Y*1.19,.099,HEART)
	for i in 8:
		var f:=i*.125
		var g:=(i+1)*.125
		var a:=Z*(6.54*f-3.27)+Y*(2.51-1.14*f*(1.-f))
		var b:=Z*(6.54*g-3.27)+Y*(2.51-1.14*g*(1.-g))
		link(a,b,.028,HEART)
		if i==0 or i==7:continue
		var left:=a.lerp(b,.071)
		var right:=a.lerp(b,.929)
		var hang:=-Y*(1.16+.336*cos(4.*i))+X*(.21+.064*sin(float(i)))
		var col:Color=[Color("93b2be"),IVORY,Color("b35a4e"),Color("e7c387")][i%4]
		var c:=(a+b)*.5+.053*X
		var d:=c+hang+.126*X
		quad(left,c,d,left+hang,col,X)
		quad(c,right,right+hang,d,col.darkened(.094),X)
		link(left+hang+.06*Y,d+.06*Y,.029,IVORY)
		link(right+hang+.06*Y,d+.06*Y,.029,IVORY)
		for p in [left,right]:box(p+.054*X,Vector3(.076,.189,.049),EDGE)

func grindstone() -> void:
	for side:float in [-1.,1.]:
		var p:=X*(.389*side)
		for z:float in [-1.,1.]:
			link(p+Z*(z*.673)+.061*Y,p+1.46*Y,.142,HEART)
			box(p+Z*(z*.683)+.14*Y,Vector3(.231,.173,.202),BAND,true)
		box(p+Y*.721,Vector3(.16,.159,1.06),WOOD)
	var mid:=1.424*Y
	rod(mid-.267*X,mid+.267*X,.959,.959,Color("9c8c77"),16)
	rod(mid+.283*X,mid+.292*X,.799,.799,Color("bdaa8a"),16)
	rod(mid-.64*X,mid+.641*X,.148,.148,STEEL,8,true)
	rod(mid+.53*X,mid+.69*X,.19,.19,BAND,7,true)
	link(mid+.65*X,mid+.65*X+.45*Y+.24*Z,.083,BAND,true)
	rod(mid+.65*X+.45*Y+.24*Z,mid+X+.45*Y+.24*Z,.066,.086,EDGE,6)

func forge_tools() -> void:
	box(Vector3(0,.217,0),Vector3(.951,.424,3.82),HEART)
	for i in 5:
		var p:=Vector3(0,.392,(i-2)*.749)
		var tip:=p+Vector3(-.05,1.927+.171*(i%2),.056)
		var grip:=tip+.4*Y
		quad(p+.069*X,tip+.177*Z,tip-.165*Z,p+.069*X-.076*Z,STEEL,X,true)
		link(tip,grip,.091,WOOD)
		link(tip-.309*Z,tip+.302*Z,.084,BRASS,true)
		jewel(grip+.082*Y,.129,.179,BRASS,6,true)
	for z:float in [-1.9,1.9]:
		box(Vector3(-.18,1.153,z),Vector3(.196,1.643,.214),WOOD)
		box(Vector3(-.18,1.95,z),Vector3(.228,.14,.228),BRASS,true)
	box(Vector3(-.091,1.436,0),Vector3(.136,.234,3.861),EDGE)
	box(Vector3(.116,1.235,0),Vector3(.128,.186,3.861),WOOD)

func furnish(parent:Node3D,zone:String,mat:ShaderMaterial) -> void:
	match zone:
		"Market":
			place("Textiles",-31.62,-34.46)
			stall(true)
			place("Produce",-30.68,-54.06)
			stall(false)
		"Homes":
			place("RoseFence",-18.6,25.12)
			garden(false)
			place("Laundry",34.34,46.45)
			washing()
			place("KitchenGarden",42.89,26.01)
			garden(true)
			place("FlowerBorder",43.51,48.65)
			garden(false)
		"Watch":
			place("Pikes",-92.5,52.98,.065)
			armoury()
			place("LeftStandard",-94.81,26.15)
			banner()
			place("RightStandard",-76.58,26.15)
			banner()
		"Smith":
			place("Whetstone",7.21,-45.04)
			grindstone()
			place("Blades",13.07,-44.69,.145)
			forge_tools()
	emit(parent,zone,mat)
