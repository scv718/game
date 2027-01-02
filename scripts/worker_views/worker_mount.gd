extends RefCounted
## Independent body + prop mount. Coordinates use unscaled ArtModel space.
## One hand-held or racked tool. Stone carry is a separate demonstration only.
const Finish = preload("res://scripts/field_finish.gd")
var sockets: Dictionary
var skeleton: Skeleton3D
var player: AnimationPlayer
var root: Node3D
var props := {}
var role := ""
var hip := -1
var spine := -1
var wrist := -1
var support := -1
var thigh := -1
var active_key := ""
var amount_visible := 0
var visible_count := 0
var grip_in_hand := false
var in_rack := false
var hand_L := Vector3.ZERO
var hand_R := Vector3.ZERO
var strike := Vector3.ZERO
var feet: Array[int] = []
var soles := {}
var mount_error := ""
var _fixed := {}
var _rack := Transform3D.IDENTITY
var _palm := Transform3D.IDENTITY
var _other := Transform3D.IDENTITY
var _tray_right := Transform3D.IDENTITY
var _tray_left := Transform3D.IDENTITY
var _cut := Vector3.ZERO
var _edge := Vector3.ZERO
var _pin := Vector3.ZERO
var _offset := Vector3.ZERO
var _hip_rest := Vector3.ZERO
var _store: Array[Transform3D] = []
var _logs: Node3D
var _implement: Node3D
var _pouch: Node3D
var _sprig: Array[Node3D] = []
var _flowers: Array[Node3D] = []
var _test_stones := false

static func vec(a) -> Vector3:
    return Vector3(a[0], a[1], a[2])

static func socket_frame(data) -> Transform3D:
    var b: Array = data.basis
    return Transform3D(Basis(vec(b[0]), vec(b[1]), vec(b[2])), vec(data.origin))

func _reject(reason: String) -> bool:
    mount_error = reason
    return false

func _mount(id: String, read_prop: Callable, name_override := "") -> Node3D:
    var n := read_prop.call(id) as Node3D
    if n == null:
        _reject("Missing worker prop " + id)
        return null
    var label := name_override if not name_override.is_empty() else id
    n.name = label
    root.add_child(n)
    props[label] = n
    return n

func setup(body: Node3D, data: Dictionary, read_prop: Callable, bank: AnimationLibrary = null, stone_preview := false) -> bool:
    sockets = data
    role = sockets.role
    _test_stones = stone_preview and role == "WK02"
    skeleton = body.get_node_or_null(sockets.skeleton) as Skeleton3D
    player = body.get_node_or_null(sockets.player) as AnimationPlayer
    if skeleton == null or skeleton.get_bone_count() != 78:
        return _reject("Worker model needs the VillagePeople 78-bone skeleton")
    if player == null and bank != null:
        player = AnimationPlayer.new()
        player.name = sockets.player
        body.add_child(player)
        player.root_node = ^".."
    if player == null:
        return _reject("Missing animation player and external motion bank")
    player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    if bank != null:
        if player.has_animation_library(&""):
            player.remove_animation_library(&"")
        if player.add_animation_library(&"", bank) != OK:
            return _reject("Cannot add worker motion library")
    for n in sockets.frames:
        if not player.has_animation(n):
            return _reject("Motion not found " + str(n))
    spine = skeleton.find_bone("Spine02")
    hip = skeleton.find_bone("Hip")
    wrist = skeleton.find_bone("R_Hand")
    support = skeleton.find_bone("L_Hand")
    thigh = skeleton.find_bone("L_Thigh")
    for i in [spine, hip, wrist, support, thigh]:
        if i < 0:
            return _reject("Worker mount bone missing")
    for bone in sockets.boot:
        var i := skeleton.find_bone(bone)
        if i < 0:
            return _reject("Worker boot missing")
        feet.append(i)
        var hull := PackedVector3Array()
        for p in sockets.boot[bone]:
            hull.append(vec(p))
        soles[i] = hull
    root = Node3D.new()
    root.name = role
    body.add_child(root)
    for name in sockets.fixed:
        var mounted := _mount(name, read_prop)
        if not mounted: return false
        _fixed[mounted] = socket_frame(sockets.fixed[name])
    if role == "HG01":
        _pouch = _mount(sockets.pouch.name, read_prop)
        if not _pouch: return false
        _hip_rest = vec(sockets.pouch.hip_rest)
        _pin = vec(sockets.pouch.hinge)
        _offset = vec(sockets.pouch.pivot) - _pin
        _palm = socket_frame(sockets.held)
        _cut = vec(sockets.marker.harvest)
        for i in 3:
            var obj := _mount(sockets.held.name, read_prop, "bundle" + str(i))
            if not obj: return false
            _sprig.append(obj)
            _store.append(socket_frame(sockets.storage[i]))
            if i < 2:
                var bud := _mount(sockets.bloom, read_prop, "bloom" + str(i))
                if not bud: return false
                _flowers.append(bud)
    else:
        _implement = _mount(sockets.tool, read_prop)
        if not _implement: return false
        if role == "WK01" or _test_stones:
            _logs = _mount(sockets.load, read_prop)
            if not _logs: return false
        _rack = socket_frame(sockets.rack)
        _palm = socket_frame(sockets.grasp.R_Hand)
        _other = socket_frame(sockets.grasp.L_Hand)
        _tray_right = socket_frame(sockets.support.R_Hand).affine_inverse()
        _tray_left = socket_frame(sockets.support.L_Hand).affine_inverse()
        _edge = vec(sockets.marker.strike_m)
    Finish.dress(body)
    sync("idle", 0, false)
    return true

func sole_minimum() -> float:
    var floor_y := INF
    for j in feet:
        var g := skeleton.get_bone_global_pose(j)
        var a := Vector3(g.basis.x.y, g.basis.y.y, g.basis.z.y)
        var sample := INF
        for p in soles[j]:
            sample = minf(sample, a.dot(p))
        floor_y = minf(floor_y, g.origin.y + sample)
    return floor_y

func sync(segment: String, amount: int, held: bool) -> void:
    active_key = segment
    var right := skeleton.get_bone_global_pose(wrist)
    var chest := skeleton.get_bone_global_pose(spine)
    hand_R = right.origin
    hand_L = skeleton.get_bone_global_pose(support).origin
    for o in _fixed:
        o.transform = chest * _fixed[o]
    if role == "HG01":
        _show_herbs(chest, right, amount, held)
    else:
        _show_tool(chest, right, amount, held)

func _show_herbs(chest: Transform3D, right: Transform3D, amount: int, held: bool) -> void:
    # The bag stays hinged to the belt. Only the rising left thigh tips it forward.
    var k := skeleton.get_bone_global_pose(thigh).basis * Vector3.DOWN
    var pitch := rad_to_deg(atan2(k.x, -k.y))
    var turn := atan2(-chest.basis.x.z, chest.basis.x.x)
    var f := smoothstep(0., 35., pitch)
    var b := Basis(Vector3.UP, turn * 0.65) * Basis(Vector3.BACK, deg_to_rad(clampf(pitch * .90, 0., 48.)))
    var q := _pin + skeleton.get_bone_global_pose(hip).origin - _hip_rest
    q += Vector3(9., 5., 0.) * (f/645.)
    _pouch.transform = Transform3D(b, q + b * _offset)
    var sprig := right * _palm
    hand_R = sprig * _cut
    strike = hand_R
    amount_visible = clampi(amount, 0, 3)
    grip_in_hand = held and amount_visible > 0
    visible_count = 0
    for i in 3:
        var grasped := grip_in_hand and i == amount_visible - 1
        _sprig[i].visible = i < amount_visible
        if i < amount_visible: visible_count += 1
        _sprig[i].transform = sprig if grasped else chest * _store[i]
        if i < 2:
            _flowers[i].visible = _sprig[i].visible and not grasped
            _flowers[i].transform = _sprig[i].transform

func _show_tool(chest: Transform3D, right: Transform3D, amount: int, rack: bool) -> void:
    var left := skeleton.get_bone_global_pose(support)
    var x := right * _palm
    var y := left * _other
    in_rack = rack and (role == "WK01" or _test_stones)
    _implement.transform = chest * _rack if in_rack else x
    strike = _implement.transform * _edge
    hand_R = x.origin
    hand_L = y * vec(sockets.marker.left)
    grip_in_hand = not in_rack
    amount_visible = amount if in_rack else 0
    if _logs != null:
        _logs.visible = amount_visible > 0
        visible_count = int(_logs.visible)
        if _logs.visible:
            var a := right * _tray_right
            var b := left * _tray_left
            _logs.transform = a.interpolate_with(b, .5)
            hand_R = right.origin
            hand_L = left.origin

func pose(segment: String, at_sec: float, amount: int, held: bool) -> void:
    if player.current_animation != segment:
        player.play(segment)
    player.seek(clampf(at_sec, 0., player.get_animation(segment).length), true)
    sync(segment, amount, held)
