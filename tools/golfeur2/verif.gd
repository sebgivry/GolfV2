extends SceneTree
## Vérifie que la tête du bâton frappe la balle à l'impact, pour chaque bâton.
## godot --headless --path golfpro --script res://tools/golfeur2/verif.gd

func _initialize() -> void:
	var g := GolferBody.new()
	root.add_child(g)
	await process_frame
	var anim: AnimationPlayer = g._anim
	var worst := 0.0
	for i in range(1, Clubs.LIST.size()): # le fer droit frappe dans la pose de l'adresse
		g.set_club(i)
		anim.play("Elan")
		g.pose_at(GolferBody.T_IMPACT)
		anim.pause()
		await process_frame
		var head: Vector3 = g.global_transform.affine_inverse() * (g._club_root.global_transform * Vector3(0, GolferBody.CLUB_SPECS[i][0], 0))
		var err := head - g.ball_local
		worst = maxf(worst, err.length())
		var sole := head.y
		print("%s charnière %+.1f° lie %+.1f°/%+.1f° buste %+.1f°/%+.1f° semelle %.3f m" % [Clubs.LIST[i].short, rad_to_deg(g._hinge), rad_to_deg(g._lie), rad_to_deg(g._lie_imp), rad_to_deg(g._bend_addr), rad_to_deg(g._bend_imp), sole])
		print("%s tête %s balle %s écart %.3f m, décalage à l'adresse %s" % [Clubs.LIST[i].short, head, g.ball_local, err.length(), g._addr_shift])
	g.pose_at(-1.0)
	await process_frame
	print("adresse : tête ", g._club_root.global_transform * Vector3(0, GolferBody.CLUB_SPECS[8][0], 0))
	print("pire écart : %.3f m" % worst)
	quit(0 if worst < 0.08 else 1)
