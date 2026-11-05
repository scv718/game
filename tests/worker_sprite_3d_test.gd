extends SceneTree

## 벌목꾼·광부 도트 스프라이트(PixelLab)와 작업 모션: 작업 상태면 work_, 이동이면 walk_, 아니면 idle_.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	for entry in [["res://scenes/lumberjack_3d.tscn", "lumberjack", "GATHER"], ["res://scenes/miner_3d.tscn", "miner", "MINE"]]:
		_check(WorkerSprite3D.has_look(entry[1]), "%s sheet exists" % entry[1])
		var actor: Node = load(entry[0]).instantiate()
		world.add_child(actor)
		await process_frame
		var sprite: AnimatedSprite3D = actor._worker_sprite
		_check(sprite != null and sprite.sprite_frames.has_animation(&"work_east"), "%s uses the pixel sprite with work animation" % entry[1])
		if sprite == null:
			continue
		_check(sprite.sprite_frames.get_frame_count(&"work_east") == 6 and sprite.sprite_frames.get_frame_count(&"walk_north") == 6, "%s has 6-frame walk and work" % entry[1])
		actor.state = actor.State[entry[2]]
		actor._physics_process(0.016)
		_check(String(sprite.animation).begins_with("work_") and sprite.is_playing(), "%s plays its work motion while %s" % [entry[1], entry[2]])
		actor.state = actor.State.IDLE
		actor._physics_process(0.016)
		_check(String(sprite.animation).begins_with("idle_"), "%s idles when not working" % entry[1])
	print("WORKER_SPRITE_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("WORKER_SPRITE_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
