extends Node3D

## The game moves a stretched effect with its origin at the arrowhead.
## Reuse that path and lifetime, but keep the artist's arrow at its actual length.
var arrow: Node3D
var marker: MeshInstance3D
var arrow_tip := Vector3.ZERO
var start := Transform3D.IDENTITY
var initial_tip := Vector3.ZERO
var align_length := 1.0
var record: Dictionary
var changed := 0
var power_stroke: Callable
var at_string: Callable
var launch_range := 0.0
var exit_distance := -1.0

func attach(source: MeshInstance3D, shaft: Node3D, tip: Vector3, end: Vector3, notes: Dictionary) -> void:
	name="ArrowOnFlight"
	marker=source
	arrow=shaft
	arrow_tip=tip
	start=shaft.global_transform
	initial_tip=start*arrow_tip
	launch_range=initial_tip.distance_to(end)
	align_length=clampf(launch_range*.16,.30,3.75)
	record=notes
	record.start_error=initial_tip.distance_to(source.global_position)
	record.handoff_id=str(shaft.get_instance_id())
	record.max_tip_error=0.0
	record.display_offset=0.0
	record.exit_tip_offset=0.0
	record.max_scale_error=0.0
	record.steps=0
	record.finished=false
	# Keep the stock MeshInstance alive to receive its normal transform and cleanup.
	# Zero layers removes only this instance from the cameras, leaving its children visible.
	source.layers=0
	source.add_child(self)
	# The shot can outlive the shooter, even if the model leaves the scene on this tick.
	# Observe the final pose through ReleaseWatch, independently of node ownership.
	shaft.top_level=true
	shaft.reparent(self,true)
	shaft.visible=true
	record.airborne_id=str(shaft.get_instance_id())
	set_notify_transform(true)
	sync()
	# Registered after MercModel3D._upright. Follow the last camera tilt only on the release frame.
	RenderingServer.frame_pre_draw.connect(_first_draw, CONNECT_ONE_SHOT)

func _first_draw() -> void:
	# An idle-mode tween may have advanced once before the first actual draw.
	# The carrier still owns distance and time. Use the new bow axis for that
	# already travelled distance, including the last visual yaw of a reissued order.
	if is_instance_valid(marker) and is_instance_valid(arrow) and at_string.is_valid():
		var elapsed:=Engine.get_physics_frames()-int(record.release)
		var distance:=marker.global_position.distance_to(initial_tip)
		if elapsed<=1 and distance<minf(start.basis.x.length()*.25,launch_range*.38):
			var pose:Transform3D=at_string.call()
			if pose!=Transform3D.IDENTITY:
				start=pose
				record.release_adjustment=(start*arrow_tip).distance_to(initial_tip)
				exit_distance=-1.
				record.erase("depart")
	sync()

func sync() -> void:
	if not is_instance_valid(marker) or not is_instance_valid(arrow) or not marker.is_inside_tree():
		return
	var tip := marker.global_position
	var tangent := marker.global_basis.x.normalized()
	var delta := tip.distance_to(initial_tip)
	# The actor may finish a visual turn after its combat callback in this same tick.
	# Align the visible shaft once while its tip is still at the launch transform.
	if delta<.00005 and exit_distance<0. and at_string.is_valid():
		var current:Transform3D=at_string.call()
		if current!=Transform3D.IDENTITY:
			start=current
			record.release_adjustment=(start*arrow_tip).distance_to(initial_tip)
	var launch := start.basis.x.normalized()
	# The model is tilted towards the game camera. Keep the first shaft-length inside
	# the bow window, then join the unmodified game arc. Zero offset at both ends.
	var follow:=smoothstep(0.0,align_length,delta)
	var serving:=Vector3.ZERO
	if power_stroke.is_valid() and launch_range>.001:
		var length_m:=start.basis.x.length()
		var clear:=minf(length_m*.345,launch_range*.40)
		var on_course:=minf(length_m*.84,launch_range*.85)
		follow=smoothstep(clear,on_course,delta)
		if delta<.00005: follow=0.
		var straight:=start*arrow_tip+launch*delta
		tip=straight.lerp(tip,follow)
		record.display_offset=maxf(record.display_offset,tip.distance_to(marker.global_position))
		record.exit_tip_offset=tip.distance_to(marker.global_position)
		if exit_distance<0.0:
			serving=power_stroke.call(tip,delta)
			if serving.length_squared()<.01:exit_distance=delta
	var rot:=Quaternion.IDENTITY.slerp(Quaternion(launch,tangent),follow)
	if serving.length_squared()>.99:
		rot=Quaternion(launch,serving)
	var axes := Basis(rot)*start.basis
	arrow.global_transform=Transform3D(axes,tip-axes*arrow_tip)
	var xf := arrow.global_transform
	record.max_tip_error=maxf(float(record.max_tip_error),(xf*arrow_tip).distance_to(tip))
	record.max_scale_error=maxf(float(record.max_scale_error),xf.basis.get_scale().distance_to(start.basis.get_scale()))
	record.last_tip=[tip.x,tip.y,tip.z]
	record.same_shaft=str(arrow.get_instance_id())==record.handoff_id
	record.carrier_hidden=marker.layers==0
	record.steps=changed

func _notification(what: int):
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_inside_tree():
		changed+=1
		sync()

func _exit_tree():
	if is_instance_valid(arrow) and arrow.get_parent()!=self:
		arrow.queue_free()
	if record.is_empty():
		return
	if is_instance_valid(marker) and marker.is_inside_tree():
		var tip:=marker.global_position
		record.last_tip=[tip.x,tip.y,tip.z]
		if marker.has_meta(&"last_aim"):
			record.target_error=tip.distance_to(marker.get_meta(&"last_aim"))
	record.finished=true
	record.end_physics=Engine.get_physics_frames()
