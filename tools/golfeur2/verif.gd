extends SceneTree
## Vérifie que la tête du bâton frappe la balle à l'impact, pour chaque bâton.
## godot --headless --path golfpro --script res://tools/golfeur2/verif.gd

func _initialize() -> void:
	var g := GolferBody.new()
	root.add_child(g)
	await process_frame
	var anim: AnimationPlayer = g._anim
	var worst := 0.0
	for i in range(1, Clubs.LIST.size()):
		g.set_club(i)
		anim.play("Elan")
		anim.seek(GolferBody.T_IMPACT, true)
		anim.pause()
		await process_frame
		var att: Node3D = g._club_root.get_parent()
		var head: Vector3 = att.global_transform * Vector3(0, GolferBody.LENGTH, 0)
		var err := head - g.ball_local
		worst = maxf(worst, err.length())
		print("%s tête %s balle %s écart %.3f m" % [Clubs.LIST[i].short, head, g.ball_local, err.length()])
	anim.seek(0.0, true)
	await process_frame
	var att0: Node3D = g._club_root.get_parent()
	print("adresse : tête ", att0.global_transform * Vector3(0, GolferBody.LENGTH, 0))
	print("pire écart : %.3f m" % worst)
	quit(0 if worst < 0.05 else 1)
