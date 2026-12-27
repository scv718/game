extends SpringBoneSimulator3D
## Append to the actual model's Skeleton3D after the GLB scene has been instanced.
## The three chains are placed after the game's original joint set.
const GROUPS := ["Braid_L", "Fall", "Braid_R"]
func configure(skel: Skeleton3D, gain: float = 0.76, stiffness: float = 12.0, resistance: float = 0.42) -> void:
    if get_parent() == null:
        skel.add_child(self)
    set_setting_count(3)
    for k in range(3):
        var prefix: String = GROUPS[k]
        set_root_bone(k, skel.find_bone(prefix+"_01"))
        set_end_bone(k, skel.find_bone(prefix+"_04"))
        set_center_from(k, SpringBoneSimulator3D.CENTER_FROM_BONE)
        set_center_bone(k, skel.find_bone("BoneRoot"))
        set_extend_end_bone(k, true)
        set_end_bone_direction(k, SkeletonModifier3D.BONE_DIRECTION_FROM_PARENT)
        set_end_bone_length(k, 0.045)
        set_radius(k, 0.005)
        set_stiffness(k, stiffness)
        set_drag(k, resistance)
        set_gravity(k, 0.0)
        set_enable_all_child_collisions(k, false)
    influence=gain
    reset()
