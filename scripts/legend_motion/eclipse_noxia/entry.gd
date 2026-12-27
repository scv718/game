extends RefCounted

## Called only for the named look. No changes to the roster, attack clock or combat logic.
const KEY := "eclipse_noxia"
const Flow = preload("res://scripts/legend_motion/eclipse_noxia/carry.gd")
const Trim = preload("res://scripts/legend_motion/eclipse_noxia/needle_after.gd")
const Hair = preload("res://scripts/legend_motion/eclipse_noxia/hair.gd")

static func prepare(body: Node3D) -> void:
	# Some externally animated GLBs have no AnimationPlayer. Leave any existing player and clips intact.
	if not body.find_children("*","AnimationPlayer",true,false).is_empty():
		return
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	body.add_child(player)
	player.owner = body
	var lib := AnimationLibrary.new()
	for action in [&"idle", &"run", &"attack"]:
		var clip := Animation.new()
		clip.length = 1.0
		lib.add_animation(action,clip)
	player.add_animation_library(&"",lib)

static func bind_model(model: MercModel3D) -> bool:
	if model == null or str(model._rig.get("motion_set","")) != KEY:
		return false
	if model._carry is Flow:
		return true
	if model._carry == null or model._skel == null or model._player == null:
		return false
	var sk := model._skel
	for label in ["R_Hand","Spine02","Braid_R_01","Fall_01","Braid_L_01"]:
		if sk.find_bone(label) < 0:
			return false
	Flow.attach(model, Flow)
	var hair := Hair.new()
	hair.name = "LegendHair"
	hair.configure(sk,float(model._rig.get("hair_gain",0.76)))
	hair.active = true
	var trim := Trim.new()
	trim.configure(sk,model._carry)
	model._player.advance(0.)
	sk.force_update_all_bone_transforms()
	for node in sk.get_children():
		if node is BoneAttachment3D:
			node.on_skeleton_update()
	model._upright()
	hair.reset()
	return model._carry is Flow
