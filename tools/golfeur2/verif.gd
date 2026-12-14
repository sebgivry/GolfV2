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
		g._club_root.basis = Basis(Vector3(1, 0, 0), g._alpha_at(GolferBody.T_IMPACT))
		await process_frame
		var head: Vector3 = g._club_root.global_transform * Vector3(0, GolferBody.CLUB_SPECS[i][0], 0)
		var err := head - g.ball_local
		worst = maxf(worst, err.length())
		print("%s tête %s balle %s écart %.3f m" % [Clubs.LIST[i].short, head, g.ball_local, err.length()])
	anim.seek(0.0, true)
	g._club_root.basis = Basis(Vector3(1, 0, 0), g._alpha_at(-1.0))
	await process_frame
	print("adresse : tête ", g._club_root.global_transform * Vector3(0, GolferBody.CLUB_SPECS[8][0], 0))
	print("pire écart : %.3f m" % worst)
	quit(0 if worst < 0.08 else 1)
