extends RefCounted
## Site actors own the artwork. WorkerData.job can refer to a previous job after reassignment.
const ROLE := {
    "herb_gatherer_3d.gd": "res://scripts/hg01/herbalist_view.gd",
    "lumberjack_3d.gd": "res://scripts/wk01/lumber_view.gd",
    "miner_3d.gd": "res://scripts/wk02/miner_view.gd"
}

static func attach(actor) -> bool:
    var script: Script = actor.get_script()
    while script != null:
        var id := script.resource_path.get_file()
        if ROLE.has(id):
            var path: String = ROLE[id]
            if not ResourceLoader.exists(path):return false
            var installer = load(path)
            return installer != null and installer.attach(actor) != null
        script = script.get_base_script()
    return false
