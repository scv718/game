extends RefCounted
## The spare arrows are built into the quiver. The third arrow is the only one transferred.
const Limbs = preload("res://scripts/legend_motion/feather_orbin/limbs.gd")
const Flight = preload("res://scripts/legend_motion/feather_orbin/flight.gd")
const DIR := "res://assets/production/ai_mercs/models/tripo/weapons/"
const TIP := Vector3(.354,0.,0.)

# A turn can be evaluated after the mixer. During the short power stroke only,
# sample that final bow transform too, without advancing the flight or touching physics.
class ReleaseWatch extends Node3D:
	var flight: WeakRef
	func observe(item:Node3D) -> void:
		flight=weakref(item)
		set_notify_transform(true)
	func _notification(what:int) -> void:
		if what==NOTIFICATION_TRANSFORM_CHANGED:
			follow_string()
	func follow_string() -> void:
		if flight==null or not is_inside_tree():
			return
		var target=flight.get_ref()
		if not is_instance_valid(target) or target.exit_distance>=0.:
			set_notify_transform(false)
			flight=null
			return
		target.sync()

var _watch:ReleaseWatch
var m: MercModel3D
var sk: Skeleton3D
var quiver: Node3D
var shaft: Node3D
var arrow_source: PackedScene
var flex := Limbs.new()
var back_flex := Limbs.new()
var upper := -1
var left := -1
var right := -1
var arrow_back: Transform3D
var case_back: Transform3D
var contact: Vector3
var outline: ShaderMaterial
var mode := "stored"
var flight_log := []
var serial := 0
var ref_time := -1.0
var grip_distance := 0.0
var shaft_ref: Transform3D
var _empty := false
var _template: Node3D
var _hint: Dictionary
var _marks: Dictionary
var _held: Array[Transform3D]=[]
var _lift: Array[Transform3D]=[]
var _drawn: Array=[]
var _flying: Flight
var _spent_frame := -1
var _shots: Array=[]
var _carry_basis:=Transform3D.IDENTITY
var _power := -1.0

static func point(a: Array) -> Vector3:
	return Vector3(a[0],a[1],a[2])

static func socket(d: Dictionary) -> Transform3D:
	var b: Array = d.basis
	return Transform3D(Basis(Vector3(b[0],b[1],b[2]),Vector3(b[3],b[4],b[5]),Vector3(b[6],b[7],b[8])),point(d.origin))

static func flat(x: Transform3D) -> Array:
	return [x.basis.x.x,x.basis.x.y,x.basis.x.z,x.basis.y.x,x.basis.y.y,x.basis.y.z,x.basis.z.x,x.basis.z.y,x.basis.z.z,x.origin.x,x.origin.y,x.origin.z]

func decorate(asset: PackedScene,label: String) -> Node3D:
	var node:=asset.instantiate() as Node3D
	node.name=label
	sk.add_child(node)
	for mesh in node.find_children("*","MeshInstance3D",true,false):
		m._shade(mesh,outline)
	return node

func configure(source: MercModel3D) -> bool:
	m=source
	sk=m._skel
	upper=sk.find_bone(&"Spine02")
	left=sk.find_bone(&"L_Hand")
	right=sk.find_bone(&"R_Hand")
	if mini(upper,mini(left,right))<0:
		return false
	var rig:=m._rig
	contact=point(rig.arrow_contact.point_bone_local_m)
	case_back=socket(rig.quiver_back)
	arrow_back=socket(rig.arrow_back)
	outline=MercModel3D._outline_material(MercModel3D.OUTLINE*MercModel3D.HEIGHT/m._model.scale.y)
	if not flex.configure(m.weapon_hand.get_child(0)) or not back_flex.configure(m.weapon_back.get_child(0)):
		push_error("Missing paired bow limbs and string shapes")
		return false
	quiver=decorate(load(DIR+str(rig.quiver)+".glb"),"SpineQuiver")
	arrow_source=load(DIR+str(rig.arrow)+".glb") as PackedScene
	# Keep a single shaded prototype and duplicate only a visible arrow on reload.
	_template=decorate(arrow_source,"SpareArrowVisual")
	_template.visible=false
	reload()
	if not rig.has("archery") or not rig.archery.has("markers"):
		return false
	_hint=rig.archery
	_marks=_hint.markers
	_held=transforms(_hint.in_hand)
	_lift=transforms(_hint.lift)
	_drawn=_hint.pull.u
	_watch=ReleaseWatch.new()
	_watch.name="OrbinReleaseWatch"
	sk.add_child(_watch)
	m.set_meta(&"bow_arrow_visual",on_flight)
	stow()
	return true

func reload() -> void:
	if is_instance_valid(shaft):
		return
	shaft=_template.duplicate(0) as Node3D
	shaft.name="OrbinArrow"
	sk.add_child(shaft)
	shaft.visible=true
	serial+=1
	_empty=false

func stow() -> void:
	var body:=sk.get_bone_global_pose(upper)
	quiver.transform=body*case_back
	shaft_ref=body*arrow_back
	grip_distance=0.0
	mode="stored"
	flex.pose(0.0)
	if not _empty:
		shaft.transform=shaft_ref

static func transforms(record:Dictionary) -> Array[Transform3D]:
	var samples:Array[Transform3D]=[]
	for i in record.times.size():
		var q:Array=record.rot[i]
		samples.append(Transform3D(Basis(Quaternion(q[0],q[1],q[2],q[3]).normalized()),point(record.pos[i])))
	return samples

static func sample_track(times:Array,values:Array[Transform3D],at:float) -> Transform3D:
	var end:=times.size()-1
	if at<=times[0]: return values[0]
	if at>=times[end]: return values[end]
	var i:=clampi(times.bsearch(at)-1,0,end-1)
	return values[i].interpolate_with(values[i+1],inverse_lerp(times[i],times[i+1],at))

func draw_fraction(at:float) -> float:
	var times:Array=_hint.pull.times
	var end:=times.size()-1
	if at<=times[0]: return _drawn[0]
	if at>=times[end]: return _drawn[end]
	var i:=clampi(times.bsearch(at)-1,0,end-1)
	return lerpf(_drawn[i],_drawn[i+1],inverse_lerp(times[i],times[i+1],at))

func bow_frame() -> Transform3D:
	return sk.get_bone_global_pose(left)*m.weapon_hand.transform

func on_flight(marker: MeshInstance3D, end: Vector3, seconds: float) -> void:
	# Skill arrows or other casts keep their own projectiles.
	if not m.released_now() or m.current_motion!=&"stance/longbow" or _empty or not is_instance_valid(shaft):
		return
	if absf(ref_time-float(_marks.release))>.0001 or mode!="nocked":
		return
	var start:=shaft.global_transform
	var pressed:=sk.get_bone_global_pose(right)*contact
	var log:={"number":serial,"time":ref_time,"seconds":seconds,"before_id":str(shaft.get_instance_id()),
		"start":flat(start),"bow":flat(sk.global_transform*bow_frame()),"release":Engine.get_physics_frames(),
		"contact_mm":1000.*pressed.distance_to(shaft.position),"weights":flex.weights(),
		"expected_end":[end.x,end.y,end.z],"trigger":[marker.global_position.x,marker.global_position.y,marker.global_position.z]}
	if m.has_meta(&"bow_trace"):
		flight_log.append(log)
	_flying=Flight.new()
	_power=1.
	_flying.power_stroke=serve.bind(log)
	_flying.at_string=release_transform.bind(serial)
	_flying.attach(marker,shaft,TIP,end,log)
	_watch.observe(_flying)
	if m.has_meta(&"bow_trace"):
		_shots.append(weakref(_flying))
	_spent_frame=Engine.get_physics_frames()
	_empty=true
	mode="released"
	shaft=null

func release_transform(expected:int) -> Transform3D:
	if not is_instance_valid(sk) or not sk.is_inside_tree() or expected!=serial:
		return Transform3D.IDENTITY
	return sk.global_transform*bow_frame()*Transform3D(Basis.IDENTITY,Vector3(-.282,.052,0.))

func serve(tip:Vector3, travelled:float, log:Dictionary) -> Vector3:
	# Intersect the string's straight travel line with the sphere centred on the real flight tip.
	# The nock rides that intersection until the string reaches its rest position.
	if not is_instance_valid(m) or not is_instance_valid(sk) or not sk.is_inside_tree() or int(log.number)!=serial:
		return Vector3.ZERO
	var bow:=sk.global_transform*bow_frame()
	var head:=bow.affine_inverse()*tip
	var f2:=TIP.x*TIP.x - (head.y-.052)*(head.y-.052) - head.z*head.z
	var sx:=head.x-sqrt(maxf(f2,0.))
	var off_shelf:=Vector2(head.y-.052,head.z).length()>.009 and travelled>.01
	if off_shelf or f2<=.0 or sx>-.096 or travelled>bow.basis.x.length()*.25 or (sx<-.284 and travelled>.01):
		_power=0.
		flex.pose(0.)
		log.depart=Engine.get_physics_frames()-int(log.release)
		return Vector3.ZERO
	_power=clampf((-.096-sx)/.186,0.,1.)
	flex.pose(_power)
	var resting:Vector3=bow*Vector3(-.096-.186*_power,.052,0.)
	log.max_shaft_delta=maxf(float(log.get("max_shaft_delta",0.)),absf(tip.distance_to(resting)-bow.basis.x.length()*TIP.x))
	return (tip-resting).normalized()

func pose(clock: float, rewinding: bool) -> void:
	ref_time=clock
	if _marks.is_empty():
		stow()
		return
	var back:=sk.get_bone_global_pose(upper)
	quiver.transform=back*case_back
	var release:=float(_marks.release)
	if _empty:
		# The spent shaft belongs to the scene projectile. Only the next draw takes a new arrow.
		if not rewinding and clock>=0. and clock<=release+.00001 and Engine.get_physics_frames()>_spent_frame and (clock<release-.0001 or m.released_now()):
			reload()
		else:
			mode="released" if Engine.get_physics_frames()==_spent_frame else "spent"
			if is_instance_valid(_flying) and _flying.exit_distance<0.:
				_flying.sync()
			flex.pose(maxf(0.,_power) if clock>=release-.0001 else 0.)
			grip_distance=0.
			return
	if clock<0. or clock<float(_marks.touch_arrow):
		stow()
		return
	if clock<float(_marks.nock):
		flex.pose(0.)
		mode="carried"
		var hand:=sk.get_bone_global_pose(right)
		_carry_basis=sample_track(_hint.in_hand.times,_held,clock)
		# Until the head clears the lip, the case constrains the shaft, not the wrist.
		if clock<float(_marks.clear_lip):
			shaft_ref=back*sample_track(_hint.lift.times,_lift,clock)
		else:
			shaft_ref=hand*_carry_basis
		grip_distance=(_carry_basis.affine_inverse()*contact).x
	else:
		# A release-clock crossing in the mixer is not authority to fire.
		# Keep a drawn arrow on the serving until the existing projectile is created.
		var bend:=draw_fraction(minf(release,clock))
		var hand_point:=bow_frame().affine_inverse()*(sk.get_bone_global_pose(right)*contact)
		var projected:=clampf((-.096-hand_point.x)/.186,0.,1.)
		# Bounded interpolation correction for independently sampled 48 Hz bones and 60 Hz shapes.
		if absf(projected-bend)<.003 and clock<release-.001:
			bend=projected
		flex.pose(bend)
		mode="nocked"
		grip_distance=0.
		shaft_ref=bow_frame()*Transform3D(Basis.IDENTITY,Vector3(-.096-.186*bend,.052,0.))
	shaft.transform=shaft_ref

func data() -> Dictionary:
	var present := is_instance_valid(shaft) and shaft.is_visible_in_tree()
	var rec := {"owner":mode,"shaft":flat(shaft.transform if present else shaft_ref),"case":flat(quiver.transform),"visible":present,
		"arrow_id":str(shaft.get_instance_id()) if present else "","number":serial,"sample":ref_time,"active":grip_distance,
		"u":flex.tension,"shapes":flex.weights(),"stored_u":back_flex.tension,"launches":flight_log.size()}
	if not _shots.is_empty():
		var visible_flights: Array=[]
		for i in range(_shots.size()-1,-1,-1):
			var flight: Flight=_shots[i].get_ref()
			if not is_instance_valid(flight):
				_shots.remove_at(i)
				continue
			# Observation does not advance the projectile.
			if is_instance_valid(flight.arrow) and flight.arrow.is_visible_in_tree():
				visible_flights.append({"id":str(flight.arrow.get_instance_id()),"number":flight.record.number,
					"world":flat(flight.arrow.global_transform),"carrier":flat(flight.marker.global_transform),"hidden":flight.marker.layers==0})
		rec.flying=visible_flights
	return rec
