extends RefCounted
const Appearance = preload("res://scripts/worker_views/worker_view.gd")
const Mounts = preload("res://scripts/wk02/miner_sockets.gd")
static func attach(actor) -> Node3D:
    return Appearance.create(actor, Mounts.DATA)
