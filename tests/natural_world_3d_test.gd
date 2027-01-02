extends SceneTree

var failures:=0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# 2026-12-10: 월드 2304m(WORLD_HALF_UNITS 1152)·가운데 마을·성벽에 맞춰 고침. 예전 판은 마을 없는 1536m 빈 분지 기준이라
	# 크기·공터 House 자리·건물 수 검사가 깨져 있었다. 길찾기는 재굽기가 끝날 때까지 실제 시간으로 기다린다.
	root.get_node("GameTime").set_auto_advance(false)
	var main:=load("res://scenes/main_3d.tscn").instantiate() as Node3D
	root.add_child(main)
	current_scene=main
	await physics_frame
	await physics_frame
	var nature:=get_first_node_in_group("natural_world_3d")
	_check(nature!=null,"fixed natural environment exists in main")
	var placement:=main.get_node("BuildingPlacement3D")
	placement._building_type="cuteskull/House_1_1"
	var half:=WorldCoords3D.WORLD_HALF_UNITS
	_check(half==1152.0,"playable bounds are 2304 by 2304 metres")
	var ground:=main.get_node("World3D/Ground/GroundShape") as CollisionShape3D
	_check(ground.shape.size==Vector3(half*2.0,1,half*2.0),"physical ground matches world bounds")
	# 성벽 밖 빈 땅(서문 앞 들판·남쪽·동쪽 강 건너·북동·남서)
	_check(FortressLayout3D.in_stream(Vector2(-240,-120)) and not placement._is_valid_position(Vector3(-240,0,-120)),"northern creek rejects construction")
	for p in [Vector2(-240,-100),Vector2(300,120),Vector2(0,360),Vector2(360,-300),Vector2(-480,480)]:
		_check(placement._is_valid_position(Vector3(p.x,0,p.y)),"open land accepts House at %s"%p)
	_check(not placement._is_valid_position(Vector3(-16,0,40)),"town square rejects a House")
	var river_pos:=Vector3(nature.river_x(180.0),0,180)
	_check(not placement._is_valid_position(river_pos),"deep river rejects construction through existing overlap flow")
	var tree:Node3D
	for child in nature.get_children():
		if String(child.name).begins_with("ForestTrunk"):
			tree=child;break
	_check(tree!=null and not placement._is_valid_position(tree.global_position),"forest trunks reject building overlap")
	var nav:=main.get_node("World3D/NavigationManager3D")
	var map:RID=nav.get_navigation_map()
	# The map sync is asynchronous; wait for the baked region rather than assuming
	# two physics frames are sufficient on every machine.
	for attempt in range(600):
		if NavigationServer3D.map_get_closest_point(map,Vector3(135,0,-6)).distance_to(Vector3(135,0,-6))<1 				and not nav._async_bake_active and not nav._rebuild_pending:break
		await create_timer(.1).timeout
	for i in 150:await physics_frame   # 굽기 뒤 길찾기 맵 반영
	var square:=Vector3(0,0,20)   # 광장 한가운데(0,0)는 광장 구조물이라 길찾기 면 밖
	_check(NavigationServer3D.map_get_closest_point(map,square).distance_to(square)<1,"town square road is walkable")
	var path:=NavigationServer3D.map_get_path(map,square,Vector3(135,0,-6),true)
	_check(not path.is_empty() and path[-1].distance_to(Vector3(135,0,-6))<1,"central clearing remains navigable")
	var crossing:=NavigationServer3D.map_get_path(map,Vector3(280,0,0),Vector3(430,0,0),true)
	_check(not crossing.is_empty() and crossing[-1].distance_to(Vector3(430,0,0))<1,"ford connects both river banks")
	var expanded:=NavigationServer3D.map_get_path(map,square,Vector3(0,0,600),true)
	_check(not expanded.is_empty() and expanded[-1].distance_to(Vector3(0,0,600))<1,"navigation reaches southern land")
	var far_south:=NavigationServer3D.map_get_path(map,square,Vector3(0,0,900),true)
	_check(not far_south.is_empty() and far_south[-1].distance_to(Vector3(0,0,900))<1,"navigation reaches the far southern meadow")
	var west_pass:=NavigationServer3D.map_get_path(map,square,Vector3(-550,0,0),true)
	_check(not west_pass.is_empty() and west_pass[-1].distance_to(Vector3(-550,0,0))<1,"western mountain pass remains traversable")
	_check(placement._is_valid_position(Vector3(0,0,600)),"catalog can build beyond old 256m boundary")
	_check(placement._is_valid_position(Vector3(770,0,0)),"catalog can build beyond the old 768m boundary")
	_check(not placement._is_valid_position(Vector3(half+8.0,0,0)),"catalog rejects positions outside the boundary")
	_check(NavigationServer3D.map_get_closest_point(map,river_pos).distance_to(river_pos)>3,"deep river excluded from walkable ground")
	var spot:=Vector3(360,0,-300)
	var before:=get_nodes_in_group("buildings_3d").size()
	placement._try_place_at(spot)
	await physics_frame
	_check(get_nodes_in_group("buildings_3d").size()==before+1,"House actually places in main through existing catalog flow")
	placement._building_type="cuteskull/House_1_1"
	_check(not placement._is_valid_position(spot),"placed House still rejects a second overlapping House")
	placement._toggle_catalog()
	_check(placement.is_catalog_open(),"B-key catalog flow opens")
	placement._toggle_catalog()
	_check(not placement.is_catalog_open(),"catalog closes")
	var portal:=main.get_node_or_null("World3D/WorldContent3D/DistantPortal/AbyssCore") as MeshInstance3D
	_check(portal!=null and portal.material_override is ShaderMaterial,"main uses animated abyss surface")
	_check(main.get_node_or_null("World3D/VillageComposition3D")==null,"no automatic village restored")
	print("NATURAL_WORLD_3D_RESULT=", "PASS" if failures==0 else "FAIL")
	# Let a requested placement nav bake finish before releasing the scene.
	for attempt in range(600):
		await create_timer(.1).timeout
		if not nav._async_bake_active and not nav._rebuild_pending:break
	main.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)

func _check(ok:bool,label:String)->void:
	print("PASS: " if ok else "FAIL: ",label)
	if not ok:failures+=1
