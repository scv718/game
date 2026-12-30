extends Node3D
## Optional presentation child only. Reads workplace state, never owns movement or stock.
const Mount = preload("res://scripts/worker_views/worker_mount.gd")
const GAIT := .4
const STRIDE := 11.25 * GAIT
const MARGIN := .46
var sockets: Dictionary
var mount = Mount.new()
var actor
var _visual: Node3D
var _ball: Node3D
var _model: Node3D
var _s: Skeleton3D
var _old_rot: Array[Quaternion] = []
var _old_pos := Vector3.ZERO
var _legs: Array[int] = []
var _clock := 0.
var _step := 0.
var _moving := 0.
var _work_time := 0.
var _return_time := 0.
var _returning := false
var _pressed := false
var _release_left := 0.
var _blend_length := 0.
var _blend_clock := 0.
var _work_event := false
var _linked := false
var _was_at_work := false
var _work_target: Vector3
var _work_axis := 0.
var _tool := 0.
var _phase := .5
var _wants_load := false
var _aim := 0.
var _initialized := false
var segment: StringName = &""
var play_time := 0.
var displaying := false
var model_yaw := 0.
var ground_error := 0.
var visual_pitch := 0.
var role := ""
var _snap := 0.
var _hg := false
var _logger := false
var _height := 4.50
var _original_prop := false
var _hit_window := false
var _last_hit := 0.
var _last_position := Vector3.ZERO

static func create(person, config: Dictionary) -> Node3D:
    if not is_instance_valid(person) or not person.is_inside_tree():
        return null
    var visual = person.get_visual()
    if not is_instance_valid(visual) or visual.has_node("ArtModel"):
        return null
    if not ResourceLoader.exists(config.model): return null
    var view = new()
    view.name = "ArtModel"
    view.actor = person
    view._visual = visual
    view.sockets = config
    visual.add_child(view)
    if not view._install():
        view.visible = false
        visual.remove_child(view)
        view.queue_free()
        return null
    return view

func _model_of(file: String) -> Node3D:
    if not ResourceLoader.exists(file): return null
    var source = load(file) as PackedScene
    return source.instantiate() if source != null else null

func _read_prop(id: String) -> Node3D:
    return _model_of(sockets.parts + id + ".glb")

func _install() -> bool:
    visible = false
    _model = _model_of(sockets.model)
    if not _model: return false
    _model.name = "Worker"
    add_child(_model)
    var bank = load(sockets.library) as AnimationLibrary if ResourceLoader.exists(sockets.library) else null
    if not mount.setup(_model, sockets, _read_prop, bank):
        return false
    _s = mount.skeleton
    role = sockets.role
    _hg = role == "HG01"
    _logger = role == "WK01"
    _height = float(sockets.world_height)
    if actor.has_signal("carry_prop_changed"):
        actor.carry_prop_changed.connect(_on_carry)
    actor.work_anim_started.connect(_on_start)
    actor.work_anim_stopped.connect(_on_stop)
    _linked = true
    for side in ["R_", "L_"]:
        for joint in ["Thigh", "Calf", "Foot"]:
            _legs.append(_s.find_bone(side + joint))
    for i in 78:
        _old_rot.append(Quaternion.IDENTITY)
    _hide_carry()
    process_physics_priority = actor.process_physics_priority + 1
    displaying = true
    visible = true
    _last_position = actor.global_position
    mount.pose(sockets.work, 0., 0, false)
    _work_axis = atan2(-mount.strike.z, mount.strike.x)
    _update(0.)
    return true

func _exit_tree() -> void:
    if _linked and is_instance_valid(actor):
        if actor.has_signal("carry_prop_changed"):
            actor.carry_prop_changed.disconnect(_on_carry)
        actor.work_anim_started.disconnect(_on_start)
        actor.work_anim_stopped.disconnect(_on_stop)
        if is_instance_valid(_ball): _ball.visible = actor.carried_amount > 0
    _linked = false

func _on_start(action: StringName) -> void:
    if String(action) != sockets.work: return
    _pressed = true
    _work_time = 0.

func _on_stop(action: StringName) -> void:
    if String(action) == sockets.work: _pressed = false

func _hide_carry() -> void:
    if not is_instance_valid(_ball) and (_hg or _logger):
        _ball = _visual.get_node_or_null("CarryProp")
    if _ball: _ball.hide()

func _on_carry(loaded: bool, _resource_id: String) -> void:
    _original_prop = is_instance_valid(_ball) and _ball.visible
    _hide_carry()
    if loaded:
        _work_time = 0.
        _work_event = true
    else:
        mount.sync(String(segment), 0, mount.in_rack)
        _work_event = false
        _release_left = .082

func _remaining(point: Vector3, margin: float = MARGIN) -> float:
    var diff: Vector3 = point - actor.global_position
    diff.y = 0.
    return maxf(0., diff.length() - margin) / maxf(.01, actor.move_speed)

func _physics_process(delta: float) -> void:
    if displaying and is_instance_valid(actor) and actor.home_mode != 2:
        _update(delta)

func _update(delta: float) -> void:
    _clock += delta
    _hide_carry()
    _release_left = maxf(0., _release_left-delta)
    var amt := int(actor.carried_amount) if _hg or _logger else 0
    var home := int(actor.home_mode)
    var job: String = actor.get_state_name() if home == 0 else "HOME"
    var walking: float = Vector2(actor.velocity.x, actor.velocity.z).length() if actor.is_moving() else 0.
    var distance: float = actor.global_position.distance_to(_last_position)
    _last_position = actor.global_position
    _step = fposmod(_step + minf(distance, delta*actor.move_speed*1.06)/STRIDE, 1.)
    if delta>0. and distance<.0001:walking=0.
    _moving = move_toward(_moving, 1. if walking>.05 else 0., delta*13.)
    var busy := _pressed and job in ["GATHER","MINE"] and bool(actor.is_working())
    _wants_load = amt>0 and job in ["RETURN","DEPOSIT"]
    var waypoint: Node3D = actor.get_workplace()
    var eta := INF
    var towards := 0.
    if _wants_load:
        if not _returning: _return_time = 0.
        var marker = waypoint.get_node_or_null("DepositPoint") if is_instance_valid(waypoint) else null
        if is_instance_valid(marker): eta = _remaining(marker.global_position)
    if job in ["MOVE","GATHER","MINE"]:
        var dest: Node3D = null
        if _hg: dest = actor.target_herb
        elif _logger: dest = actor.target_tree
        elif is_instance_valid(waypoint): dest = waypoint.get_node_or_null("MiningPoint")
        if is_instance_valid(dest):
            _work_target = dest.global_position
            var diff: Vector3 = _work_target - actor.global_position
            if diff.length_squared()>.00001:
                _aim = atan2(-diff.z, diff.x) - _work_axis
            if job == "MOVE":
                eta = _remaining(actor.move_target)
                if _logger and actor.is_moving():
                    var nav = actor.get_nav_agent()
                    if is_instance_valid(nav):
                        var route: PackedVector3Array = nav.get_current_navigation_path()
                        if route.size() > 0:
                            eta = minf(eta, _remaining(route[route.size()-1]))
                towards = smoothstep(.0, .39, .55 - eta)
            elif busy: towards = 1.
    # The last yield may change the actor state to RETURN in the same tick.
    # Keep the original strike on that tick, before beginning the reversal.
    if _work_event and job=="RETURN":
        busy=true
        towards=1.
    if _hg: _herbalist(delta, job, walking, busy, eta, amt)
    else: _woodsman(delta, job, walking, busy, eta, amt)
    _on_work_pose(busy)
    _returning = _wants_load
    _return_time += delta
    _work_time += delta
    _work_event = false
    _was_at_work = busy
    _project(delta, towards)

func _on_work_pose(busy: bool) -> void:
    if _hg:return
    var at_hit: bool = busy and String(segment)==sockets.work and play_time < .069
    if at_hit and not _hit_window and _clock-_last_hit>.30 and actor.is_visible_in_tree():
        # Match WorkerSprite3D's existing work_chop and work_mine cues.
        var cue: String = "work_chop" if _logger else "work_mine"
        var audio := get_node_or_null("/root/AudioManager")
        if audio != null and cue!="":audio.play_id(cue, actor.global_position)
        _last_hit=_clock
    _hit_window=at_hit

func _herbalist(dt: float, job: String, speed: float, busy: bool, eta: float, amt: int) -> void:
    var active := &"walk" if speed>.05 else &"idle"
    var sec := _step*GAIT if speed>.05 else fposmod(_clock, 2.)
    var blend := .10
    var held := false
    if _wants_load:
        held = true
        if _return_time<14./60. and eta>.21:
            active = &"lift"
            sec = _return_time
            blend = 0. if _work_event else .10
        elif eta<=.25:
            active = &"deposit"
            sec = .25-eta
            blend = .083
        else:
            active = &"carry"
            sec = _step*GAIT
            blend = .067
    elif busy:
        active = &"gather"
        var u := clampf(_work_time/maxf(.001,actor.gather_interval),0.,1.)
        sec = u*.6
        held = amt>0 and u<.45
        blend = 0. if segment==&"approach" else .093
    elif job=="MOVE" and eta<16./60.:
        active = &"approach"
        sec = 16./60.-eta
        blend = .1
    if _release_left>0. and not _wants_load and job!="HOME" and segment==&"deposit":
        active = &"deposit"
        sec = .25
    _sample(active, sec, blend, dt, amt, held)

func _woodsman(dt: float, job: String, speed: float, busy: bool, eta: float, amt: int) -> void:
    # The signed path goes from a two-hand working pose through a single-hand guard
    # to the back clips and the two-hand load. Walk and work legs are handled separately.
    var entry := float(sockets.frames.approach)/60.
    var stow := float(sockets.frames.stow)/60.
    var lift := float(sockets.frames.lift)/60.
    var period := float(sockets.frames[sockets.work])/60.
    var prepare := job=="MOVE" and eta < entry+.32
    var goal := entry if busy or prepare else (-stow-lift if _wants_load else 0.)
    if goal<0. and not _logger: goal=0.
    var active := &"walk" if speed>.05 else &"idle"
    var sec := _step*GAIT if speed>.05 else fposmod(_clock, 2.)
    var blend := .081
    var rack := false
    var show := 0
    var limit := dt*(1.06 if goal>0. else 1.44)
    var work_out := false
    if _tool>=entry-.00001 and goal<entry and absf(_phase-.5)>.0001:
        _phase=move_toward(_phase,.5,dt*3.7)
        work_out = true
    if not work_out: _tool=move_toward(_tool,goal,limit)
    if _tool>=entry-.00001:
        active = StringName(sockets.work)
        if busy:
            var px := fposmod(_work_time/period,1.)
            if not _logger and "_produce_timer" in actor:
                px=fposmod((float(actor.production_interval)-float(actor._produce_timer))/period,1.)
            if _logger:
                px = clampf(_work_time/maxf(.001,actor.gather_interval),0.,1.)
                if _work_event: px = 0.
            if _logger and _work_event:
                _phase = 0.
            if not _was_at_work and _phase>.75:
                _phase = 1.
            var offset := fposmod(px-_phase+.5,1.)-.5
            if px<.12 and _phase>=.48: offset = 1.+px-_phase
            _phase = fposmod(_phase + clampf(offset, -dt*2.6, dt/period*1.5),1.)
        elif prepare and not work_out:
            _phase = move_toward(_phase,.5+.46*smoothstep(0.,.31,.31-eta),dt/period*1.42)
        if absf(_phase-.5)<.001: _phase=.5
        blend = 0.
        sec = _phase * period
    elif _tool>.00001:
        _phase=.5
        active=&"approach"
        sec=_tool
        blend=.077 if segment==&"walk" else 0.
    elif _tool<=-stow-lift+.00001:
        rack=true
        show=amt
        if eta<=.25:
            active=&"deposit"
            sec=.25-eta
        else:
            active=&"carry"
            sec=_step*GAIT
        blend=0.
    elif _tool<=-stow:
        active=&"lift"
        rack=true
        sec=-_tool-stow
        blend=0.
    elif _tool<-.00001:
        active=&"stow"
        sec=-_tool
        blend=0.
    _sample(active,sec,blend,dt,show,rack)

func _sample(active: StringName, sec: float, blend: float, delta: float, amount: int, held: bool) -> void:
    if active!=segment:
        _blend_length = blend if segment!=&"" else 0.
        _blend_clock = 0.
        if _blend_length>0.:
            for i in 78: _old_rot[i] = _s.get_bone_pose_rotation(i)
            _old_pos = _s.get_bone_pose_position(mount.hip)
        segment = active
        mount.player.play(active)
    play_time = clampf(sec, 0., mount.player.get_animation(active).length)
    mount.player.seek(play_time,true)
    _blend_clock+=delta
    if _blend_clock<_blend_length:
        var k := smoothstep(0.,_blend_length,_blend_clock)
        for i in 78:
            _s.set_bone_pose_rotation(i,_old_rot[i].slerp(_s.get_bone_pose_rotation(i),k))
        _s.set_bone_pose_position(mount.hip,_old_pos.lerp(_s.get_bone_pose_position(mount.hip),k))
    if _moving>.0001 and active not in [&"walk",&"carry"]:
        _travel_legs(active)
    var ground: float = mount.sole_minimum()
    var in_flight := _moving>.92 and _blend_clock>=_blend_length
    _snap = minf(ground,0.) if in_flight else ground
    ground_error = ground-_snap
    if absf(_snap)>.0000001:
        _s.set_bone_pose_position(mount.hip,_s.get_bone_pose_position(mount.hip)-Vector3.UP*_snap)
    mount.sync(String(active),amount,held)

func _travel_legs(active: StringName) -> void:
    # Arm reach is authored in chest space. Sample only the six lower-leg tracks for
    # the part of an equipment handoff in which the original actor is still moving.
    var walk: Animation = mount.player.get_animation("walk")
    var f := _moving
    if active==&"gather" or (not _hg and active==StringName(sockets.work) and _pressed):return
    if _hg and active==&"approach": f*=1.-smoothstep(.055,.245,play_time)
    if _hg and active==&"lift": f*=smoothstep(0.,.18,play_time)
    if active==&"deposit": f*=1.-smoothstep(.08,.25,play_time)*.62
    if f<.0001:return
    for j in _legs:
        var id := walk.find_track(NodePath("Armature/Skeleton3D:"+String(_s.get_bone_name(j))),Animation.TYPE_ROTATION_3D)
        if id<0: continue
        var rotation_at := walk.rotation_track_interpolate(id,_step*GAIT)
        _s.set_bone_pose_rotation(j,_s.get_bone_pose_rotation(j).slerp(rotation_at,f))
    var track := walk.find_track(^"Armature/Skeleton3D:Hip",Animation.TYPE_POSITION_3D)
    if track>=0:
        var hip_pos := walk.position_track_interpolate(track,_step*GAIT)
        _s.set_bone_pose_position(mount.hip,_s.get_bone_pose_position(mount.hip).lerp(hip_pos,f))

func _project(delta: float, towards: float) -> void:
    var cam := get_viewport().get_camera_3d()
    var face := -_visual.global_basis.z
    var heading := atan2(-face.z,face.x)
    var goal := lerp_angle(heading,_aim,towards)
    if not _initialized:
        model_yaw = goal
        _initialized = true
    else:
        model_yaw = rotate_toward(model_yaw,goal,delta*12.)
    var yaw := Basis(Vector3.UP,model_yaw)
    var tilt := Basis.IDENTITY
    var depth := Vector3.ZERO
    if cam and cam.projection==Camera3D.PROJECTION_ORTHOGONAL:
        var pitch := asin(clampf(cam.global_basis.z.y,-1.,1.))
        visual_pitch = maxf(0.,pitch-deg_to_rad(float(sockets.camera_pitch)))
        tilt = Basis(cam.global_basis.x.normalized(),-visual_pitch)
        depth = cam.global_basis.z*(.32*_height*sin(visual_pitch)/maxf(.01,sin(pitch)))
    global_transform = Transform3D((tilt*yaw).scaled(Vector3.ONE*_height),_visual.global_position+depth)
