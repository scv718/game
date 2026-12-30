extends RefCounted
const Appearance = preload("res://scripts/worker_views/worker_view.gd")
const Mounts = preload("res://scripts/hg01/herbalist_sockets.gd")
static func attach(actor) -> Node3D:
    return Appearance.create(actor, Mounts.DATA)
