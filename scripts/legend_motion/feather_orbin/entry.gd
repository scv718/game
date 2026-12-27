extends RefCounted
## Bind only to the submitted bow user. No roster, skill or world changes.
const KEY := "feather_orbin"
const Flow := preload("res://scripts/legend_motion/feather_orbin/flow.gd")
const Gear := preload("res://scripts/legend_motion/feather_orbin/gear.gd")

static func prepare(_body: Node3D) -> void:
	# Both the original and the ponytail skin already have their own AnimationPlayer.
	pass

static func bind_model(m: MercModel3D) -> bool:
	if m == null or m._rig.get("motion_set") != KEY or m._rig.get("weapon") != "orbin_longbow":
		return false
	if m.has_meta(&"bow_gear"):
		return m._carry is Flow
	if m._carry == null or m._skel == null or m._player == null:
		return false
	if not m._player.has_animation(&"stance/longbow") or not m._player.has_animation(&"stance/carry"):
		return false
	var sk := m._skel
	if sk.find_bone(&"Orbin_Tail") < 0:
		push_error("Orbin needs the 07-tail skin")
		return false
	var gear := Gear.new()
	if not gear.configure(m):
		return false
	m.set_meta(&"bow_gear",gear)
	var prior = m._carry
	m._player.mixer_applied.disconnect(prior._apply)
	var lib := AnimationLibrary.new()
	lib.add_animation(&"draw",prior.draw)
	var controller := Flow.new()
	m._carry = controller
	controller.setup(m,lib)
	controller.gear = gear
	m._player.advance(0.0)
	sk.force_update_all_bone_transforms()
	for node in sk.get_children():
		if node is BoneAttachment3D:
			node.on_skeleton_update()
	m._upright()
	return true
