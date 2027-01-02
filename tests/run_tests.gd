extends SceneTree
## Tests de la physique, sans affichage. Lancer avec :
##   godot --headless --path . --script res://tests/run_tests.gd

var _fails := 0
var _count := 0


func _initialize() -> void:
	Course.layout = "" # trous générés (les tests du vrai parcours le remettent)
	test_rng_matches_web_prototype()
	test_same_seed_same_green()
	test_stimp_distance_on_flat_green()
	test_straight_putt_drops()
	test_too_fast_does_not_drop()
	test_determinism()
	test_live_play_equals_replay()
	test_invalid_shots_rejected()
	test_timing_error_direction()
	print("— Trou complet")
	test_club_carries()
	test_wind()
	test_lie()
	test_slice()
	test_boost()
	test_lies_penalty()
	test_miss_costs_distance()
	test_shot_styles()
	test_spin_and_side()
	test_swing_trace()
	test_trace_detection()
	test_contact()
	test_short_game_spin()
	test_spin_by_surface()
	test_shot_report()
	test_difficulty()
	test_water()
	test_relief()
	test_trees()
	test_meter_edges()
	test_miss_face()
	test_golfer_fairness()
	test_courses_valid()
	test_bot_plays_full_hole()
	print("— Parcours Longchamp")
	test_longchamp()
	test_longchamp_greens()
	print("— Parcours Val-Pinède")
	test_val_pinede()
	print("— Trou, poteau et pentes pour tous les coups")
	test_pin_and_cup()
	test_fairway_first_bounce()
	test_edge_of_hole()
	test_capture_width()
	test_putt_skid()
	test_slopes_everywhere()
	test_rolls_back_down()
	print("— Sons")
	test_sounds()
	print("— Aides : bâton conseillé, arrivée prévue, analyse du putt")
	test_carry_by_level()
	test_short_reach()
	test_partner_putt()
	test_landing_preview()
	test_putt_report()
	print("— Ronde : sauvegarde, statistiques, records")
	test_round_stats()
	test_round_resume()
	print("")
	print("%d vérifications, %d échec(s)" % [_count, _fails])
	quit(1 if _fails > 0 else 0)


class _AllGreen extends Course:
	func surface_at(_x: float, _y: float) -> int:
		return Course.Surface.GREEN


## Coup sur un grand green plat : distance de vol et roulement (m).
func _green_shot(club: int, power: float, style: int, ctl: int) -> Vector2:
	var c := _AllGreen.new()
	var f0 := Course.flat()
	c.par = 4
	c.length = 600.0
	c.hw0 = 60.0
	c.fw_start = -50.0
	c.green = f0.green
	c.green_cx = 0.0
	c.green_cy = 2000.0
	c.hole_x = 0.0
	c.hole_y = 2000.0
	var s := Shot.make_full(PI / 2.0, club, roundi((Shot.UP_US - 1) * power), Shot.DOWN_US, false, style as Shot.Style, ctl, 0)
	var fs := FlightSim.new(c, 0.0, 0.0)
	fs.start(s, Golfer.new())
	fs.run_to_end()
	return Vector2(fs.carry, fs.y - fs.carry)


func test_short_game_spin() -> void:
	print("— Jeu court : effet rétro et roulement")
	var sw := Clubs.count() - 1
	var full_back := _green_shot(sw, 1.0, Shot.Style.FULL, Shot.CTL_MAX)
	check(full_back.y < -0.5, "cocheur plein, rétro maximal : la balle revient sur le green (%.1f m)" % full_back.y)
	var full := _green_shot(sw, 1.0, Shot.Style.FULL, 0)
	check(full.y < 0.0 and full.y > -3.0 and full.y > full_back.y + 1.0,
		"cocheur plein, effet normal : la balle mord et recule un peu (%+.1f m), moins qu'avec le rétro maximal" % full.y)
	var chip := _green_shot(sw, 0.15, Shot.Style.FULL, 0)
	check(chip.y > chip.x * 0.35, "petit chip au cocheur : la balle roule (vol %.1f m, roule %.1f m)" % [chip.x, chip.y])
	var ch := _green_shot(sw, 1.0, Shot.Style.CHIP, 0)
	check(ch.x > 15.0 and ch.x < 40.0 and ch.y > 1.0, "chip au cocheur, jauge pleine : petit vol puis roule (vol %.1f m, roule %.1f m)" % [ch.x, ch.y])
	var rl := _green_shot(9, 1.0, Shot.Style.BUMP, 0)
	check(rl.y > rl.x * 2.5 and rl.x + rl.y < 70.0, "roulé au fer 8 : surtout du roulement (vol %.1f m, roule %.1f m)" % [rl.x, rl.y])
	check(Shot.styles_for(20.0, Course.Surface.FAIRWAY)[0] == Shot.Style.CHIP
		and not Shot.Style.BUMP in Shot.styles_for(150.0, Course.Surface.FAIRWAY)
		and not Shot.Style.PUNCH in Shot.styles_for(30.0, Course.Surface.SAND), "coups proposés selon la distance et le lie")
	check(not Shot.style_allowed(Shot.Style.BUMP, 13) and not Shot.style_allowed(Shot.Style.CHIP, 1), "roulé sans cocheur de sable, pas de chip au bois")
	var bump := _green_shot(9, 0.2, Shot.Style.PUNCH, 0)
	check(bump.y > bump.x * 2.0, "roulé au fer 8 (punch) : roule bien plus qu'il ne vole (vol %.1f m, roule %.1f m)" % [bump.x, bump.y])


class _OneSurf extends Course:
	var s := Course.Surface.FAIRWAY
	func surface_at(_x: float, _y: float) -> int:
		return s


## Coup complet qui atterrit sur une surface donnée (terrain plat) : la simulation entière.
func _land_on(surf: int, club: int, ctl := 0) -> FlightSim:
	var c := _OneSurf.new()
	c.s = surf as Course.Surface
	var f0 := Course.flat()
	c.par = 4
	c.length = 600.0
	c.hw0 = 60.0
	c.fw_start = -50.0
	c.green = f0.green
	c.green_cx = 0.0
	c.green_cy = 2000.0
	c.hole_x = 0.0
	c.hole_y = 2000.0
	var t := Shot.make_full(PI / 2.0, club, Shot.UP_US - 1, 0, false, Shot.Style.FULL, ctl, 0)
	var fs := FlightSim.new(c, 0.0, 0.0)
	fs.lie = Course.Surface.FAIRWAY
	fs.start(Shot.make_full(PI / 2.0, club, Shot.UP_US - 1, t.down_time_us(), false, Shot.Style.FULL, ctl, 0), Golfer.new())
	fs.run_to_end()
	return fs


func test_spin_by_surface() -> void:
	print("— Effet au sol : rebonds, recul et roulé selon la surface")
	var sw := Clubs.count() - 1
	var g := _land_on(Course.Surface.GREEN, sw, 2)
	var fw := _land_on(Course.Surface.FAIRWAY, sw, 2)
	var ro := _land_on(Course.Surface.ROUGH, sw, 2)
	check(g.back_m > 2.5 and g.back_m < 8.0, "cocheur, rétro maximal sur le green : recul visible de quelques mètres (%.1f m)" % g.back_m)
	check(fw.back_m < g.back_m * 0.5, "dans l'allée, le recul est bien plus court (%.1f m)" % fw.back_m)
	check(ro.back_m < 0.2, "dans le rough, l'herbe coupe l'effet : pas de recul (%.1f m)" % ro.back_m)
	var dr := _land_on(Course.Surface.FAIRWAY, 1)
	var dr_ro := _land_on(Course.Surface.ROUGH, 1)
	var roll: float = dr.spin_summary().total - dr.carry
	var roll_ro: float = dr_ro.spin_summary().total - dr_ro.carry
	check(dr.bounces >= 3 and roll > 15.0 and roll < 35.0,
		"bois 1 dans l'allée : plusieurs rebonds (%d) puis roule %.0f m, sans exagérer" % [dr.bounces, roll])
	check(roll_ro < 8.0, "bois 1 dans le rough : la balle meurt vite (%.1f m)" % roll_ro)
	var f8 := _land_on(Course.Surface.GREEN, 9)
	var f8_roll: float = f8.spin_summary().total - f8.carry
	check(absf(f8_roll) < 3.0, "fer 8 sur le green : la balle s'arrête près de son point de chute (%+.1f m)" % f8_roll)
	# Point d'impact sur la face : beaucoup d'effet en plus ou en moins sur un bois, peu sur un cocheur
	var hi := FlightSim.impact_spin(1, 0.0, 0.8)
	var lo := FlightSim.impact_spin(1, 0.0, -0.8)
	var whi := FlightSim.impact_spin(sw, 0.0, 0.8)
	check(hi.spin < 0.8 and lo.spin > 1.2 and whi.spin > 0.88 and hi.launch > 2.0,
		"impact haut sur le bois 1 : %d %% d'effet, bas : %d %%; haut sur le cocheur : %d %%" % [roundi(hi.spin * 100), roundi(lo.spin * 100), roundi(whi.spin * 100)])
	var info := g.spin_summary()
	check(info.has("back_rpm") and info.land_surf == Course.Surface.GREEN and info.land_rpm > 5000.0,
		"l'analyse reçoit l'effet au départ et à l'atterrissage (%.0f tr/min sur le green)" % info.land_rpm)
	# Types de coups selon le lie et le bâton
	check(Shot.styles_for(30.0, Course.Surface.SAND)[0] == Shot.Style.SPLASH
		and not Shot.Style.STINGER in Shot.styles_for(180.0, Course.Surface.ROUGH)
		and Shot.Style.STINGER in Shot.styles_for(180.0, Course.Surface.FAIRWAY)
		and not Shot.Style.BUMP in Shot.styles_for(20.0, Course.Surface.DEEP_ROUGH)
		and Shot.Style.PITCH in Shot.styles_for(60.0, Course.Surface.FAIRWAY),
		"types de coups selon le lie : explosion dans le sable, pas de rasant dans le rough, pitch en approche")
	check(Shot.style_allowed(Shot.Style.STINGER, 2) and not Shot.style_allowed(Shot.Style.STINGER, 9)
		and Shot.style_allowed(Shot.Style.SPLASH, 13) and not Shot.style_allowed(Shot.Style.SPLASH, 7)
		and not Shot.style_allowed(Shot.Style.PITCH, 5), "types de coups selon le bâton")


func test_shot_report() -> void:
	print("— Bilan du coup")
	var g := Golfer.new()
	var s := Shot.make_full(PI / 2.0, 7, roundi(Shot.UP_US * 0.9), Shot.DOWN_US)
	s.down_us = s.down_time_us()
	var f := FlightSim.new(Course.flat(), 0.0, 0.0)
	f.start(s, g, SwingTrace.neutral())
	while f.phase == FlightSim.Phase.AIR:
		f.step()
	var r := ShotReport.breakdown(s, g, SwingTrace.neutral(), Course.Surface.FAIRWAY, f.carry)
	check(absf(r.lie) < 0.01 and absf(r.precision) < 0.01 and absf(r.terrain) < 0.01 and absf(r.base - f.carry) < 0.01,
		"coup parfait de l'allée, terrain plat : vol réel = vol prévu (%.1f m)" % r.base)
	var rr := ShotReport.breakdown(s, g, SwingTrace.neutral(), Course.Surface.ROUGH, f.carry)
	check(rr.lie < -3.0, "depuis le rough : le lie coûte de la distance (%.1f m)" % rr.lie)
	var bad := SwingTrace.neutral()
	bad.strike = 1.0
	var rb := ShotReport.breakdown(s, g, bad, Course.Surface.FAIRWAY, f.carry)
	check(rb.precision < -2.0, "frappe sur la pointe : la précision coûte de la distance (%.1f m)" % rb.precision)
	# Explosion dans le sable : la distance annoncée est celle du sable (capture du 2 janv. : « lie +6 v »)
	var ex := Shot.make_full(PI / 2.0, 13, roundi(Shot.UP_US * 0.45), 0, false, Shot.Style.SPLASH)
	ex.down_us = ex.down_time_us()
	var rs := ShotReport.breakdown(ex, g, SwingTrace.neutral(), Course.Surface.SAND, 14.6)
	check(absf(rs.lie) < 0.01 and rs.base > 13.0, "explosion dans le sable : prévu %.1f m, le lie n'ajoute rien" % rs.base)
	var rf := ShotReport.breakdown(ex, g, SwingTrace.neutral(), Course.Surface.FAIRWAY, 14.6)
	check(rf.base < rs.base * 0.8, "explosion hors du sable : coup gras, bien plus court (%.1f m)" % rf.base)
	check(absf(r.base + r.lie + r.precision + r.terrain - r.carry) < 0.01, "les écarts s'additionnent jusqu'au vol réel")


func test_contact() -> void:
	print("— Contact (point d'impact + tracé)")
	var c := SwingTrace.neutral()
	check(is_equal_approx(FlightSim.contact(c), 1.0), "centre de la face, tracé parfait : contact 100 %")
	var toe := c.duplicate()
	toe.strike = 1.0
	check(FlightSim.contact(toe) < 0.9, "pointe franche : contact sous 90 %% (%.2f)" % FlightSim.contact(toe))
	var half := c.duplicate()
	half.strike = 0.5
	check(FlightSim.contact(half) < FlightSim.contact(c) and FlightSim.contact(half) > FlightSim.contact(toe),
		"le contact baisse à mesure qu'on s'éloigne du centre")
	# Un tracé propre qui finit loin du centre du cercle : conseil « finis au centre »
	var line := PackedInt32Array([500, 800, 500, 200])
	var tr := PackedInt32Array()
	for i in 21:
		tr.append_array([500, 800 - i * 34, i * 40]) # droit, mais finit 80 unités après le bout
	var sw := SwingTrace.evaluate(line, tr, 2000, false, 1.0)
	check(sw.fault == "centre" and FlightSim.contact(sw) < 1.0, "fin du tracé à côté du cercle : contact réduit, conseil centre (%s, %.2f)" % [sw.fault, FlightSim.contact(sw)])


func check(cond: bool, label: String) -> void:
	_count += 1
	if cond:
		print("  ok  ", label)
	else:
		_fails += 1
		print("  ÉCHEC  ", label)


func test_rng_matches_web_prototype() -> void:
	# Valeurs calculées avec le prototype JavaScript (même algorithme)
	var r := Mulberry32.new(202612071)
	var expected := [0.521584080066532, 0.540774672525004, 0.146856697974727, 0.227393894921988, 0.209409617353231]
	var same := true
	for e: float in expected:
		same = same and absf(r.next() - e) < 1e-12
	check(same, "le hasard donne les mêmes nombres que le prototype web")
	var r2 := Mulberry32.new(4294967295)
	check(absf(r2.next() - 0.8964226141106337) < 1e-12, "le hasard fonctionne aussi avec un très grand numéro")


func test_same_seed_same_green() -> void:
	var a := Green.from_seed(202612071)
	var b := Green.from_seed(202612071)
	var c := Green.from_seed(202612072)
	check(a.hole_x == b.hole_x and a.start_y == b.start_y and a.height(5.0, 7.0) == b.height(5.0, 7.0), "même numéro = même green")
	check(a.hole_x != c.hole_x, "numéro différent = green différent")
	check(a.stimp >= 9.5 and a.stimp <= 12.5, "Stimp entre 9,5 et 12,5 pi")
	var d := sqrt(pow(a.hole_x - a.start_x, 2) + pow(a.hole_y - a.start_y, 2))
	check(d >= 2.5 and d <= 14.0, "balle entre 2,5 et 14 m du trou")


func test_stimp_distance_on_flat_green() -> void:
	# Sur un green plat, une force de 10 pi doit faire rouler la balle 10 pi.
	var g := Green.flat(10.0)
	var sim := PuttSim.new(g, 10.0, 22.0)
	var shot := Shot.make(-PI / 2.0, 10, Shot.UP_US - 1, Shot.DOWN_US)
	sim.start(shot)
	sim.run_to_end()
	var rolled := 22.0 - sim.y
	check(absf(rolled - shot.power_m()) < 0.02, "force 10 pi sur plat = 10 pi de roulement (%.3f m)" % rolled)


func _flat_putt(extra_m: float, aim_off_rad: float) -> PuttSim:
	var g := Green.flat(11.0)
	var dist := g.start_y - g.hole_y
	var level := (dist + extra_m) / (50.0 * Shot.FT)
	var shot := Shot.make(-PI / 2.0 + aim_off_rad, 50, roundi(level * Shot.UP_US), Shot.DOWN_US)
	var sim := PuttSim.new(g, g.start_x, g.start_y)
	sim.start(shot)
	sim.run_to_end()
	return sim


func test_straight_putt_drops() -> void:
	check(_flat_putt(0.4, 0.0).holed, "putt droit, 40 cm de trop : dans le trou")


func test_too_fast_does_not_drop() -> void:
	var sim := _flat_putt(6.0, 0.0)
	check(not sim.holed, "putt beaucoup trop fort : la balle passe par-dessus")
	var lipped := _flat_putt(3.0, 0.0025)
	check(not lipped.holed and lipped.lip, "trop fort en frôlant le bord : lèvre")
	var shoe := _flat_putt_off(2.0, 0.035)
	check(not shoe.holed and shoe.horseshoe, "assez vite, à 3,5 cm du centre : la balle fait le tour du trou (horseshoe)")
	check(_flat_putt_off(0.3, 0.040).holed, "lentement, en accrochant le bord : la balle tombe")
	check(_flat_putt_off(1.0, 0.0).holed and not _flat_putt_off(4.5, 0.0).holed, "plein centre : tombe à vitesse normale, ressort si beaucoup trop fort")


## Putt droit sur un green plat, départ décalé de côté de « off » mètres.
func _flat_putt_off(extra_m: float, off: float) -> PuttSim:
	var g := Green.flat(11.0)
	var dist := g.start_y - g.hole_y
	var shot := Shot.make(-PI / 2.0, 50, roundi((dist + extra_m) / (50.0 * Shot.FT) * Shot.UP_US), Shot.DOWN_US)
	var sim := PuttSim.new(g, g.start_x + off, g.start_y)
	sim.start(shot)
	sim.run_to_end()
	return sim


func test_determinism() -> void:
	var g := Green.from_seed(202612073)
	var shot := Shot.make(atan2(g.hole_y - g.start_y, g.hole_x - g.start_x), 50, 900_000, 812_345)
	var a := PuttSim.new(g, g.start_x, g.start_y)
	a.start(shot)
	a.run_to_end()
	var b := PuttSim.new(Green.from_seed(202612073), g.start_x, g.start_y)
	b.start(Shot.from_dict(shot.to_dict()))
	b.run_to_end()
	check(a.x == b.x and a.y == b.y and a.steps == b.steps, "même coup = exactement le même résultat (%d pas)" % a.steps)


func test_live_play_equals_replay() -> void:
	# Le jeu avance la balle quelques pas par image; le serveur, d'un coup. Même résultat attendu.
	var s := 202612074
	var g := Green.from_seed(s)
	var x := g.start_x
	var y := g.start_y
	var shots: Array[Shot] = []
	for i in 3:
		var shot := Shot.make(atan2(g.hole_y - y, g.hole_x - x) + 0.01 * i, 50, 500_000 + 37_000 * i, 790_000 + 4_000 * i)
		var sim := PuttSim.new(g, x, y)
		sim.start(shot)
		var frame := 0
		while sim.rolling:
			for k in (7 + frame % 5): # nombre de pas variable par image, comme en vrai
				sim.step()
			frame += 1
		shots.append(shot)
		x = sim.x
		y = sim.y
		if sim.holed:
			break
	var r := HoleReplay.replay(s, shots)
	check(r.ok and r.x == x and r.y == y and r.putts == shots.size(), "partie jouée image par image = rejeu « serveur »")


func test_invalid_shots_rejected() -> void:
	var bad_power := Shot.make(0.0, 50, Shot.UP_US + 5, Shot.DOWN_US)
	var bad_mode := Shot.make(0.0, 70, 500_000, Shot.DOWN_US)
	var too_late := Shot.make(0.0, 50, 500_000, Shot.DOWN_US + Shot.OVER_US + 1)
	check(not bad_power.is_valid() and not bad_mode.is_valid() and not too_late.is_valid(), "coups impossibles refusés")
	var g := Green.flat(11.0)
	var dist := g.start_y - g.hole_y
	var good := Shot.make(-PI / 2.0, 120, roundi((dist + 0.4) / (120.0 * Shot.FT) * Shot.UP_US), Shot.DOWN_US)
	var r := HoleReplay.replay_on(g, [good, good])
	check(not r.ok, "coup joué après le trou refusé")


func test_timing_error_direction() -> void:
	var early := Shot.make(0.0, 50, 500_000, Shot.DOWN_US - 50_000)
	var late := Shot.make(0.0, 50, 500_000, Shot.DOWN_US + 50_000)
	check(absf(rad_to_deg(late.face_error()) - 1.0027) < 0.01, "50 ms de retard = environ 1°")
	check(early.face_error() < 0.0 and late.face_error() > 0.0, "trop tôt = à gauche, trop tard = à droite")


# ---------------------------------------------------------------- trou complet

func test_club_carries() -> void:
	# Moyennes des pros (Trackman) : bois 1 ≈ 275 v, fer 7 ≈ 172 v, cocheur d'allée ≈ 136 v
	var d := FlightSim.full_carry(1) / 0.9144
	var i7 := FlightSim.full_carry(8) / 0.9144
	var pw := FlightSim.full_carry(11) / 0.9144
	check(d > 250.0 and d < 285.0, "bois 1 : %d verges de vol" % roundi(d))
	check(i7 > 160.0 and i7 < 182.0, "fer 7 : %d verges de vol" % roundi(i7))
	check(pw > 125.0 and pw < 145.0, "cocheur d'allée : %d verges de vol" % roundi(pw))
	var prev := 1e9
	var ordered := true
	for c in range(1, Clubs.count()):
		var cy := FlightSim.full_carry(c)
		ordered = ordered and cy < prev
		prev = cy
	check(ordered, "chaque bâton porte moins loin que le précédent")


func _fly(c: Course, club: int, late_us := 0, boost := false, style := Shot.Style.FULL, spin := 0, side := 0) -> FlightSim:
	var f := FlightSim.new(c, 0.0, 0.0)
	var t := Shot.make_full(0.0, club, 1, 0, boost, style, spin, side)
	f.start(Shot.make_full(PI / 2.0, club, Shot.UP_US - 1, t.down_time_us() + late_us, boost, style, spin, side), Golfer.new())
	f.run_to_end()
	return f


func test_wind() -> void:
	var calm := _fly(Course.flat(), 8)
	var head := Course.flat()
	head.wind_y = -6.0 # vent de face (le coup va vers +y)
	var tail := Course.flat()
	tail.wind_y = 6.0
	var cross := Course.flat()
	cross.wind_x = 6.0
	var fh := _fly(head, 8)
	var ft := _fly(tail, 8)
	var fc := _fly(cross, 8)
	check(fh.carry < calm.carry - 8.0 and ft.carry > calm.carry + 5.0, "vent de face : plus court, de dos : plus long (%d / %d / %d m)" % [roundi(fh.carry), roundi(calm.carry), roundi(ft.carry)])
	check(fc.x > 3.0, "vent de côté : la balle dérive (%.1f m)" % fc.x)


func test_lie() -> void:
	var c := Course.flat()
	var fw := _fly(c, 8)
	var rough := FlightSim.new(c, 0.0, 0.0)
	rough.lie = Course.Surface.ROUGH
	rough.start(Shot.make_full(PI / 2.0, 8, Shot.UP_US - 1, Shot.DOWN_US), Golfer.new())
	rough.run_to_end()
	check(rough.carry < fw.carry, "du rough, la balle porte moins loin")


func test_slice() -> void:
	var c := Course.flat()
	var late := _fly(c, 1, 40_000)
	var early := _fly(c, 1, -40_000)
	# Le coup va vers +y; la droite du golfeur est vers -x
	check(late.x < -5.0 and early.x > 5.0, "trop tard = à droite, trop tôt = à gauche (%.0f m / %.0f m)" % [late.x, early.x])


func test_boost() -> void:
	var c := Course.flat()
	var normal := _fly(c, 8)
	var strong := _fly(c, 8, 0, true)
	check(strong.carry > normal.carry + 8.0, "coup puissant : plus loin (%d v de plus)" % roundi((strong.carry - normal.carry) / 0.9144))
	var s1 := Shot.make_full(0.0, 8, 500_000, 0)
	var s2 := Shot.make_full(0.0, 8, 500_000, 0, true)
	check(s2.down_time_us() < s1.down_time_us() / 2, "coup puissant : la jauge revient plus de deux fois plus vite")


func test_lies_penalty() -> void:
	var c := Course.flat()
	var carries := []
	for lie in [Course.Surface.FAIRWAY, Course.Surface.ROUGH, Course.Surface.DEEP_ROUGH]:
		var f := FlightSim.new(c, 0.0, 0.0)
		f.lie = lie
		f.start(Shot.make_full(PI / 2.0, 8, Shot.UP_US - 1, Shot.DOWN_US), Golfer.new())
		f.run_to_end()
		carries.append(roundi(f.carry / 0.9144))
	check(carries[0] > carries[1] + 8 and carries[1] > carries[2] + 25, "fer 7 : allée %d v, rough %d v, gros rough %d v" % carries)


func test_miss_costs_distance() -> void:
	var c := Course.flat()
	var good := _fly(c, 8)
	var late := _fly(c, 8, 80_000)
	check(late.carry < good.carry - 4.0, "frappe en retard : moins loin (%d v de moins)" % roundi((good.carry - late.carry) / 0.9144))
	var g := Green.flat(10.0)
	var a := PuttSim.new(g, 10.0, 22.0)
	a.start(Shot.make(-PI / 2.0, 10, Shot.UP_US - 1, Shot.DOWN_US))
	a.run_to_end()
	var b := PuttSim.new(g, 10.0, 22.0)
	b.start(Shot.make(-PI / 2.0, 10, Shot.UP_US - 1, Shot.DOWN_US - 100_000))
	b.run_to_end()
	check(b.y > a.y + 0.05, "putt frappé trop tôt : un peu plus court")


func test_shot_styles() -> void:
	var c := Course.flat()
	var full := _fly(c, 8)
	var punch := _fly(c, 8, 0, false, Shot.Style.PUNCH)
	check(punch.launch_angle_deg < full.launch_angle_deg - 4.0 and punch.carry < full.carry, "punch : balle plus basse, moins de vol")
	var lob_ok := Shot.style_allowed(Shot.Style.LOB, 13) and not Shot.style_allowed(Shot.Style.LOB, 8)
	check(lob_ok, "lob : seulement avec un cocheur")
	var lw := _fly(c, 13)
	var lob := _fly(c, 13, 0, false, Shot.Style.LOB)
	check(lob.launch_angle_deg > lw.launch_angle_deg + 8.0 and lob.carry < lw.carry, "lob : balle haute et courte")
	check(Shot.make_full(0.0, 13, 1, 0, false, Shot.Style.LOB).down_time_us() < Shot.make_full(0.0, 13, 1, 0).down_time_us(), "lob : jauge plus rapide")


func test_spin_and_side() -> void:
	var c := Course.flat()
	var more := _fly(c, 11, 0, false, Shot.Style.FULL, 2)
	var less := _fly(c, 11, 0, false, Shot.Style.FULL, -2)
	var roll_more := more.y - (more.start_y + more.carry)
	var roll_less := less.y - (less.start_y + less.carry)
	check(roll_more < roll_less, "plus de rétro-effet : la balle roule moins (%.1f m contre %.1f m)" % [roll_more, roll_less])
	var fade := _fly(c, 8, 0, false, Shot.Style.FULL, 0, 2)
	var draw := _fly(c, 8, 0, false, Shot.Style.FULL, 0, -2)
	# Le coup va vers +y; la droite du golfeur est vers -x
	check(fade.x < -3.0 and draw.x > 3.0, "fade courbe à droite, draw à gauche (%.0f m / %.0f m)" % [fade.x, draw.x])


func test_golfer_fairness() -> void:
	var g := Golfer.new()
	check(g.is_valid(), "golfeur neutre valide")
	g.distance = 2
	check(not g.is_valid(), "talent gratuit refusé (la somme doit être 0)")
	g.spin = -2
	check(g.is_valid(), "talent payé ailleurs accepté")


func test_courses_valid() -> void:
	var ok := true
	for s in range(1, 40):
		var c := Course.from_seed(s)
		ok = ok and c.surface_at(c.tee_x, c.tee_y) == Course.Surface.TEE
		ok = ok and c.surface_at(c.hole_x, c.hole_y) == Course.Surface.GREEN
		ok = ok and not c.out_of_bounds(c.hole_x, c.hole_y)
	check(ok, "39 trous : départ sur le tertre, trou sur le green")
	var margin_ok := true
	for s2 in range(1, 200):
		var g := Green.from_seed(s2)
		for i in 36:
			var a := TAU * i / 36.0
			margin_ok = margin_ok and g.on_green(g.hole_x + cos(a) * 1.8, g.hole_y + sin(a) * 1.8)
	check(margin_ok, "règle : le drapeau toujours à au moins 6 pi du bord du green (200 greens)")
	# Drapeau d'une ronde
	var base := HolePlay.full_hole(202612073)
	var p1 := HolePlay.full_hole(202612073, 555)
	var p1b := HolePlay.full_hole(202612073, 555)
	var p2 := HolePlay.full_hole(202612073, 556)
	check(p1.course.hole_x == p1b.course.hole_x and p1.course.hole_y == p1b.course.hole_y, "même numéro de ronde = même drapeau (tournoi : pareil pour tous)")
	check(Vector2(p1.course.hole_x, p1.course.hole_y).distance_to(Vector2(p2.course.hole_x, p2.course.hole_y)) > 0.5
		and Vector2(p1.course.hole_x, p1.course.hole_y).distance_to(Vector2(base.course.hole_x, base.course.hole_y)) > 0.5,
		"autre ronde = autre position du drapeau")
	var pins_ok := true
	for ps in range(1, 120):
		var hp := HolePlay.full_hole(202612073 + ps % 7, ps * 977)
		var gg := hp.course.green
		for i in 36:
			var a := TAU * i / 36.0
			pins_ok = pins_ok and gg.on_green(gg.hole_x + cos(a) * 1.8, gg.hole_y + sin(a) * 1.8)
		pins_ok = pins_ok and hp.course.surface_at(hp.course.hole_x, hp.course.hole_y) == Course.Surface.GREEN
	check(pins_ok, "drapeaux tirés au hasard : toujours sur le green, à 6 pi ou plus du bord")
	var cat := CourseCatalog.list(20261208, 77)
	var defi: Dictionary = cat[1]
	check(CourseCatalog.round_pin_seed(defi, 1) == CourseCatalog.round_pin_seed(defi, 999) and CourseCatalog.round_pin_seed(cat[0], 1) != CourseCatalog.round_pin_seed(cat[0], 999),
		"Défi du jour : mêmes drapeaux pour tous; parcours du jour : drapeaux de la ronde")
	var hh := CourseCatalog.make_hole(cat[0], 3, 4242)
	var hole3 := hh.hole_world()
	var shot3 := Shot.make_full(atan2(hole3.y - hh.y, hole3.x - hh.x), 1, 1_500_000, Shot.DOWN_US)
	hh.play(shot3)
	var r3 := HoleReplay.replay_full(20261208 + 2, [shot3], null, 4242)
	check(r3.ok and r3.x == hh.x and r3.y == hh.y, "rejeu serveur avec le drapeau de la ronde : même résultat")
	# Chipper depuis le collet
	var cs := 202612073
	var h := HolePlay.full_hole(cs)
	var c2 := h.course
	var gx := c2.green_cx
	var gy := c2.green_cy - c2.green_half.y + 0.3
	while c2.surface_at(gx, gy) != Course.Surface.FRINGE and gy < c2.green_cy:
		gy += 0.1
	h.x = gx
	h.y = gy
	check(h.can_chip(), "balle sur le collet : on peut chipper")
	var aim := atan2(c2.hole_y - gy, c2.hole_x - gx)
	var chip := Shot.make_full(aim, Clubs.count() - 1, roundi(Shot.UP_US * 0.15), Shot.DOWN_US)
	check(h.begin(chip) == "", "chip au cocheur accepté depuis le collet")
	var hd := HolePlay.full_hole(cs)
	var drv := Shot.make_full(0.0, Clubs.DRIVER, Shot.UP_US / 2, Shot.DOWN_US)
	check(hd.begin(drv) == "", "bois 1 permis sur le tertre de départ")
	var hf := HolePlay.full_hole(cs)
	hf.x = hf.course.center_x(150.0)
	hf.y = 150.0
	var drv2 := Shot.make_full(0.0, Clubs.DRIVER, Shot.UP_US / 2, Shot.DOWN_US)
	check(hf.course.surface_at(hf.x, hf.y) != Course.Surface.TEE and hf.begin(drv2) != ""
		and hf.begin(Shot.make_full(0.0, 2, Shot.UP_US / 2, Shot.DOWN_US)) == "", "bois 1 refusé dans l'allée (bois 3 permis)")
	var n := 0
	while h.is_moving() and n < 20000:
		h.step()
		n += 1
	check(not h.is_moving() and Course.dist(gx, gy, h.x, h.y) > 1.0, "le chip part et s'arrête (%.1f m plus loin, reste %.1f m)" % [Course.dist(gx, gy, h.x, h.y), h.distance_to_hole()])
	var h2 := HolePlay.full_hole(cs)
	h2.x = c2.hole_x
	h2.y = c2.hole_y - 3.0
	check(not h2.can_chip() and h2.begin(Shot.make_full(aim, 5, Shot.UP_US / 2, Shot.DOWN_US)) != "", "sur le green : on doit putter")
	# Fosse de sable dans le cadre du green : coup complet, jamais le fer droit
	var found := false
	var lc: Dictionary = {}
	for e in CourseCatalog.list(1, 1):
		if e.id == "longchamp":
			lc = e
	for k in 18:
		var hs := CourseCatalog.make_hole(lc, k + 1, 0)
		var cc := hs.course
		var yy := cc.green_cy - cc.green_half.y
		while yy < cc.green_cy + cc.green_half.y and not found:
			var xx := cc.green_cx - cc.green_half.x
			while xx < cc.green_cx + cc.green_half.x:
				if cc.in_green_rect(xx, yy) and cc.surface_at(xx, yy) == Course.Surface.SAND:
					hs.x = xx
					hs.y = yy
					found = true
					check(not hs.on_green_area() and not hs.can_chip(), "fosse de sable près du green : pas de putt, coup complet")
					break
				xx += 0.5
			yy += 0.5
		if found:
			break
	check(found, "Longchamp a une fosse dans le cadre d'un green")
	# Tracé droit qui part un peu après le point vert et finit un peu avant le centre du cercle : 100 %
	var tl := PackedInt32Array([400, 300, 700, 800])
	var tt := PackedInt32Array()
	var ta := Vector2(400, 300)
	var tdir := (Vector2(700, 800) - ta).normalized()
	for i in 41:
		var q: Vector2 = ta + tdir * lerpf(25.0, 583.0 - 25.0, i / 40.0)
		tt.append_array([roundi(q.x), roundi(q.y), i * 20])
	var ev := SwingTrace.evaluate(tl, tt, 2000, true, 1.0)
	check(ev.quality > 0.99, "tracé droit, départ et fin à quelques unités des bouts : tracé 100 %% (%.0f %%)" % (ev.quality * 100.0))
	# Dénivelé : un drapeau plus haut se joue plus long
	var up := 0
	var down := 0
	for k in 18:
		var hl := CourseCatalog.make_hole(lc, k + 1, 0)
		var dz := hl.elevation_to_hole()
		if dz > 1.0 and hl.plays_like() > hl.distance_to_hole():
			up += 1
		elif dz < -1.0 and hl.plays_like() < hl.distance_to_hole():
			down += 1
	check(up > 0 and down > 0, "Longchamp : départs plus bas et plus hauts que le drapeau, distance jouée ajustée (%d en montée, %d en descente)" % [up, down])


## Vrais greens de Longchamp : pentes du LiDAR, lisses et réalistes.
func test_longchamp_greens() -> void:
	Course.layout = "longchamp"
	var real := true
	var smooth := true
	var slopes := PackedFloat64Array()
	var pins_ok := true
	for n in range(1, 19):
		var g := Course.from_seed(n).green
		real = real and g.real
		var gr := g.gradient(g.hole_x, g.hole_y)
		pins_ok = pins_ok and sqrt(gr[0] * gr[0] + gr[1] * gr[1]) < 0.03 + 1e-9
		var x := 0.25
		while x < g.w:
			var y := 0.25
			while y < g.h:
				if g.edge(x, y) < -0.1:
					var a := g.gradient(x, y)
					var e := 0.01
					var nx := (g.height(x + e, y) - g.height(x - e, y)) / (2.0 * e)
					var ny := (g.height(x, y + e) - g.height(x, y - e)) / (2.0 * e)
					smooth = smooth and absf(nx - a[0]) < 1e-3 and absf(ny - a[1]) < 1e-3
					slopes.append(sqrt(a[0] * a[0] + a[1] * a[1]))
				y += 1.3
			x += 1.3
	slopes.sort()
	var med := slopes[slopes.size() / 2]
	check(real, "18 vrais greens : altitudes du LiDAR")
	check(smooth, "pente du green = dérivée exacte de son altitude (roulé sans à-coups)")
	check(med > 0.008 and med < 0.04, "pente médiane des greens réaliste (%.1f %%)" % (med * 100.0))
	check(pins_ok, "drapeaux sur une zone de 3 % de pente ou moins")
	Course.layout = ""


## Un « robot » joue un trou complet : bâton selon la distance, visée au drapeau
## (sur un vrai parcours, il suit l'axe de l'allée dans les doglegs).
func _bot_hole(s: int) -> Dictionary:
	var h := HolePlay.full_hole(s)
	var live := HolePlay.full_hole(s)
	var frame := 0
	while not h.holed and h.strokes < 15:
		var hole := h.hole_world()
		var target := _bot_target(h, hole)
		var aim := atan2(target.y - h.y, target.x - h.x)
		var d := Vector2(target.x - h.x, target.y - h.y).length() if target != hole else h.distance_to_hole()
		var shot: Shot
		if h.on_green_area():
			var mode := 10 if d < 2.5 else (50 if d < 12.0 else 120)
			shot = Shot.make(aim, mode, mini(Shot.UP_US - 1, roundi((d + 0.35) / (mode * Shot.FT) * Shot.UP_US)), Shot.DOWN_US)
		else:
			var club := Clubs.count() - 1
			for c in range(Clubs.first_on(h.course.surface_at(h.x, h.y)), Clubs.count()):
				if FlightSim.full_carry(c) <= d * 0.93:
					club = c
					break
			var lv := clampf(d * 0.93 / FlightSim.full_carry(club), 0.05, 0.999)
			shot = Shot.make_full(aim, club, roundi(lv * Shot.UP_US), Shot.DOWN_US)
		h.play(shot)
		# Le même coup, avancé image par image comme dans le jeu
		live.begin(shot)
		while live.is_moving():
			for k in (5 + frame % 7):
				live.step()
			frame += 1
	return {"h": h, "live": live}


## Cible du robot : le drapeau s'il est à portée, sinon le point de l'axe de l'allée le plus loin à portée.
func _bot_target(h: HolePlay, hole: Vector2) -> Vector2:
	var reach := FlightSim.full_carry(1) * 0.93
	var m := h.course.map
	if m == null or h.distance_to_hole() <= reach or h.on_green_area():
		return hole
	var pts: Array = m.data.get("axe", [])
	var ball := Vector2(h.x, h.y)
	var k0 := 0
	for k in pts.size():
		if Vector2(pts[k][0], pts[k][1]).distance_to(ball) < Vector2(pts[k0][0], pts[k0][1]).distance_to(ball):
			k0 = k
	var best := hole
	var best_d := 0.0
	for k in range(k0, pts.size()):
		var p := Vector2(pts[k][0], pts[k][1])
		var dd := p.distance_to(ball)
		if dd <= reach and dd > best_d:
			best = p
			best_d = dd
	if best_d < reach * 0.4: # le prochain point de l'axe est trop loin : on joue vers lui, à pleine portée
		for k in range(k0, pts.size()):
			var p := Vector2(pts[k][0], pts[k][1])
			if p.distance_to(ball) > reach:
				return ball + (p - ball).limit_length(reach)
	return best


func test_bot_plays_full_hole() -> void:
	var all_ok := true
	var all_same := true
	var total := 0
	for s in [11, 12, 13]:
		var r := _bot_hole(s)
		var h: HolePlay = r.h
		var live: HolePlay = r.live
		all_ok = all_ok and h.holed
		all_same = all_same and live.x == h.x and live.y == h.y and live.strokes == h.strokes
		total += h.strokes
		var rep := HoleReplay.replay_full(s, h.shots)
		all_same = all_same and rep.ok and rep.putts == h.strokes and rep.holed
	check(all_ok, "un robot termine 3 trous complets (%d coups au total)" % total)
	check(all_same, "trou complet : image par image = rejeu « serveur »")


func _trace_along(line: PackedInt32Array, rot_deg: float, offset: float, wobble: float, ms: int, upto := 1.0) -> PackedInt32Array:
	var a := Vector2(line[0], line[1])
	var b := Vector2(line[2], line[3])
	var mid := (a + b) * 0.5
	var u := (b - a).rotated(deg_to_rad(rot_deg))
	var nrm := Vector2(-(b - a).normalized().y, (b - a).normalized().x)
	var out := PackedInt32Array()
	for i in 21:
		var t := float(i) / 20.0 * upto
		var p := mid - u * 0.5 + u * t + nrm * (offset + wobble * sin(i * 2.1))
		out.append_array([roundi(p.x), roundi(p.y), roundi(t * ms)])
	return out


## Tracé dessiné en coordonnées de la ligne : shape(t) donne (s, d) = (position le long de la ligne 0..1, écart).
func _trace_shape(line: PackedInt32Array, shape: Callable, points: int, ms: int) -> PackedInt32Array:
	var a := Vector2(line[0], line[1])
	var b := Vector2(line[2], line[3])
	var u := b - a
	var nrm := Vector2(-u.normalized().y, u.normalized().x)
	var out := PackedInt32Array()
	for i in points + 1:
		var t := float(i) / points
		var sd: Vector2 = shape.call(t)
		var p := a + u * sd.x + nrm * sd.y
		out.append_array([roundi(p.x), roundi(p.y), roundi(t * ms)])
	return out


func test_trace_detection() -> void:
	var line := SwingTrace.random_line(4242)
	var L := Vector2(line[2] - line[0], line[3] - line[1]).length()
	var fidele := func(t: float) -> Vector2: return Vector2(t, 22.0 * sin(t * PI) + 6.0 * sin(t * 37.0))
	var human := SwingTrace.evaluate(line, _trace_shape(line, fidele, 60, 900), 1400)
	check(human.quality > 0.97 and human.fault == "", "tracé humain fidèle (léger arc, petit tremblement) : 100 %% (%d %%)" % roundi(human.quality * 100))
	var dense := SwingTrace.evaluate(line, _trace_shape(line, fidele, 200, 900), 1400)
	var sparse := SwingTrace.evaluate(line, _trace_shape(line, fidele, 25, 900), 1400)
	check(absf(dense.quality - sparse.quality) < 0.03 and absf(dense.path_deg - sparse.path_deg) < 0.5,
		"même dessin, peu ou beaucoup de points (doigt rapide ou lent) : même résultat")
	var zig := SwingTrace.evaluate(line, _trace_shape(line, func(t): return Vector2(t, 45.0 * sin(t * 40.0)), 160, 900), 1400)
	check(zig.quality < 0.35 and zig.fault == "zigzag", "zigzag serré autour de la ligne : contact raté (%d %%, %s)" % [roundi(zig.quality * 100), zig.fault])
	var wide := SwingTrace.evaluate(line, _trace_shape(line, func(t): return Vector2(t, 90.0 * sin(t * 12.0)), 160, 900), 1400)
	check(wide.quality < 0.3, "zigzag large : contact raté (%d %%)" % roundi(wide.quality * 100))
	var scrib := SwingTrace.evaluate(line, _trace_shape(line, func(t): return Vector2(0.5 + 0.5 * sin(t * 18.0), 10.0 * sin(t * 50.0)), 200, 900), 1400)
	check(scrib.quality < 0.1, "gribouillage de va-et-vient sur la ligne : contact raté (%d %%, %s)" % [roundi(scrib.quality * 100), scrib.fault])
	var far := SwingTrace.evaluate(line, _trace_shape(line, func(t): return Vector2(t, 200.0), 40, 900), 1400)
	check(far.quality < 0.4 and far.fault in ["ecart", "sortie"], "tracé droit mais à côté de la ligne : pénalisé (%d %%)" % roundi(far.quality * 100))
	var near := SwingTrace.evaluate(line, _trace_shape(line, func(t): return Vector2(t, 14.0), 40, 900), 1400)
	check(near.quality > 0.97, "tracé un peu décalé (moins d'un demi-couloir) : pas pénalisé")
	var excursion := SwingTrace.evaluate(line, _trace_shape(line, func(t): return Vector2(t, 260.0 * exp(-pow((t - 0.5) * 12.0, 2.0))), 80, 900), 1400)
	check(excursion.quality < human.quality - 0.3, "grosse sortie de la ligne au milieu : pénalisée (%d %%)" % roundi(excursion.quality * 100))
	var hook := SwingTrace.evaluate(line, _trace_shape(line, func(t): return Vector2(t, 0.0) if t < 0.95 else Vector2(0.95, (t - 0.95) * 600.0), 80, 900), 1400)
	check(absf(hook.path_deg) < 2.0, "petit crochet à la fin : le path suit la direction moyenne (%.1f°)" % hook.path_deg)
	var there_back := func(t: float) -> Vector2:
		if t < 0.4: return Vector2(t / 0.4 * 0.8, 0.0)
		if t < 0.6: return Vector2(0.8 - (t - 0.4) / 0.2 * 0.3, 0.0)
		return Vector2(0.5 + (t - 0.6) / 0.4 * 0.5, 0.0)
	var back := SwingTrace.evaluate(line, _trace_shape(line, there_back, 80, 900), 1400)
	check(back.backtrack > 0.25 and back.quality < 0.3, "aller-retour sur la ligne : détecté et raté (%d %%)" % roundi(back.quality * 100))
	var rev := SwingTrace.evaluate(line, _trace_shape(line, func(t): return Vector2(1.0 - t, 0.0), 40, 900), 1400)
	check(rev.strike_v < -0.9 and rev.quality < 0.2, "tracé à l'envers : raté")
	var mid := func(t: float) -> Vector2: return Vector2(t, 35.0 + 15.0 * sin(t * 9.0))
	var mouse := SwingTrace.evaluate(line, _trace_shape(line, mid, 60, 900), 1400, false)
	var finger := SwingTrace.evaluate(line, _trace_shape(line, mid, 60, 900), 1400, true)
	check(finger.quality > mouse.quality + 0.1 and finger.quality > 0.8,
		"au doigt, tolérance plus large qu'à la souris (%d %% contre %d %%)" % [roundi(finger.quality * 100), roundi(mouse.quality * 100)])
	var ok := true
	for i in 50:
		var l := SwingTrace.random_line(i * 131 + 5)
		var e := SwingTrace.evaluate(l, _trace_shape(l, fidele, 50, 900), 1400)
		ok = ok and e.quality > 0.95
	check(ok and L > 0.0, "tracé fidèle bien noté sur 50 lignes différentes (gauche, droite, penchées)")
	check(SwingTrace.grade_name(1.0) == "Parfait" and SwingTrace.grade_name(0.1) == "Raté" and SwingTrace.fault_tip("zigzag") != "", "notes et conseils du tracé")


func test_difficulty() -> void:
	var c := Course.flat()
	var carries := []
	var downs := []
	for lvl in Shot.LEVELS.size():
		var s := Shot.make_full(PI / 2.0, 5, Shot.UP_US - 1, 0)
		s.difficulty = lvl
		s.down_us = s.down_time_us()
		var f := FlightSim.new(c, 0.0, 0.0)
		f.start(s, Golfer.new())
		f.run_to_end()
		carries.append(f.carry)
		downs.append(s.down_time_us())
	check(carries[0] < carries[1] and carries[1] < carries[2] and carries[2] < carries[3],
		"niveau plus haut = plus loin (fer 5 : %s)" % ", ".join(carries.map(func(v): return "%.0f m" % v)))
	check(downs[0] > downs[1] and downs[1] > downs[2] and downs[2] > downs[3], "niveau plus haut = jauge plus rapide")
	var late := Shot.make_full(0.0, 5, Shot.UP_US - 1, Shot.DOWN_US + 40000)
	var late_e := Shot.make_full(0.0, 5, Shot.UP_US - 1, 0)
	late_e.difficulty = 3
	late_e.down_us = late_e.down_time_us() + 40000
	var late_b := Shot.make_full(0.0, 5, Shot.UP_US - 1, 0)
	late_b.difficulty = 0
	late_b.down_us = late_b.down_time_us() + 40000
	check(absf(late_e.face_error()) > absf(late_b.face_error()), "même retard : plus pénalisé au niveau Élite qu'au niveau Débutant")
	var line := SwingTrace.random_line(31)
	var a := Vector2(line[0], line[1])
	var b := Vector2(line[2], line[3])
	var n := Vector2(-(b - a).normalized().y, (b - a).normalized().x)
	var tr := PackedInt32Array()
	for i in 41:
		var p := a.lerp(b, i / 40.0) + n * 45.0
		tr.append_array([roundi(p.x), roundi(p.y), i * 20])
	var easy := SwingTrace.evaluate(line, tr, 2000, false, Shot.LEVELS[0][3])
	var hard := SwingTrace.evaluate(line, tr, 2000, false, Shot.LEVELS[3][3])
	check(easy.quality > hard.quality + 0.1, "même tracé : mieux noté au niveau Débutant (%d %% contre %d %%)" % [roundi(easy.quality * 100), roundi(hard.quality * 100)])
	var sd := Shot.make_full(0.0, 5, 1_000_000, Shot.DOWN_US)
	sd.difficulty = 3
	check(Shot.from_dict(sd.to_dict()).difficulty == 3 and Shot.from_dict({"kind": 1, "club": 5}).difficulty == 2,
		"le niveau voyage avec le coup (rejeu serveur); ancien coup sans niveau = Pro")
	# Impact sur la face : talon = fade (droite), pointe = draw (gauche); haut = plus haut, bas = plus bas
	var base_sw := SwingTrace.neutral()
	var res := {}
	for k in ["centre", "pointe", "talon", "haut", "bas"]:
		var sw := base_sw.duplicate()
		match k:
			"pointe": sw.strike = 0.8
			"talon": sw.strike = -0.8
			"haut": sw.strike_v = 0.8
			"bas": sw.strike_v = -0.8
		var fs := FlightSim.new(c, 0.0, 0.0)
		fs.start(Shot.make_full(PI / 2.0, 1, Shot.UP_US - 1, Shot.DOWN_US), Golfer.new(), sw)
		var apex := 0.0
		while fs.phase == FlightSim.Phase.AIR:
			fs.step()
			apex = maxf(apex, fs.z)
		res[k] = [fs.x, apex]
	# (x plus grand = vers la gauche, comme dans les autres tests)
	check(res.pointe[0] > res.centre[0] + 5.0 and res.talon[0] < res.centre[0] - 5.0,
		"bois 1 : pointe = draw (%.0f m à gauche), talon = fade (%.0f m à droite)" % [res.pointe[0] - res.centre[0], res.centre[0] - res.talon[0]])
	# Fer 9, face ouverte par rapport au path, impact vers la pointe (le coup de Sébastien) :
	# l'engrenage est presque nul sur un fer, la balle doit quand même tourner vers la droite (fade)
	var swi := SwingTrace.neutral()
	swi.strike = 0.4
	swi.path_deg = -0.3
	var si := Shot.make_full(PI / 2.0, 10, Shot.UP_US - 1, Shot.DOWN_US)
	si.down_us = si.down_time_us() + 8000 # un peu tard = face ouverte
	var fi := FlightSim.new(c, 0.0, 0.0)
	fi.start(si, Golfer.new(), swi)
	while fi.phase == FlightSim.Phase.AIR:
		fi.step()
	check(rad_to_deg(si.face_error()) > 0.1 and fi.x < 0.0, "fer 9 face ouverte / path ext.-int., impact pointe : la balle finit à droite, pas de draw (x %.2f m)" % fi.x)
	check(res.haut[1] > res.centre[1] - 0.5 and res.bas[1] < res.centre[1] - 2.0,
		"haut de la face = balle plus haute (%.0f m), bas = plus basse (%.0f m), centre %.0f m" % [res.haut[1], res.bas[1], res.centre[1]])
	var lnt := SwingTrace.random_line(8)
	var ex_tr := PackedInt32Array()
	for i in 21:
		var t := i / 20.0
		ex_tr.append_array([roundi(lerpf(lnt[0], lnt[2], t)) + 60, roundi(lerpf(lnt[1], lnt[3], t)), i * 40])
	var s_easy := SwingTrace.evaluate(lnt, ex_tr, 2000, false, Shot.LEVELS[0][3])
	var s_hard := SwingTrace.evaluate(lnt, ex_tr, 2000, false, Shot.LEVELS[3][3])
	check(absf(s_hard.strike) > absf(s_easy.strike) + 0.15, "même écart au bout : plus décentré au niveau Élite (cible plus petite)")
	var bad := Shot.make_full(0.0, 5, 1_000_000, Shot.DOWN_US)
	bad.difficulty = 9
	check(not bad.is_valid(), "niveau inconnu refusé")


func test_meter_edges() -> void:
	# 2e touche juste après le bout de la jauge (avant que l'image suivante ne la fasse redescendre),
	# et 3e touche juste après la fin de la zone permise : le coup doit rester valide.
	var m := PowerMeter.new()
	var got := []
	m.struck.connect(func(u: int, d: int): got.append([u, d]))
	var tmpl := Shot.make_full(0.0, 7, 1, 0)
	m.down_us = tmpl.down_time_us()
	m.over_us = tmpl.over_us()
	m.tap(1_000_000)
	m.tap(1_000_000 + Shot.UP_US + 5000)
	m.tap(1_000_000 + Shot.UP_US + 5000 + m.down_us + m.over_us + 40_000)
	var ok := got.size() == 1
	if ok:
		var s := Shot.make_full(0.0, 7, got[0][0], got[0][1])
		ok = s.is_valid()
	check(ok, "jauge : touchers juste après les limites = coup quand même valide (pas refusé)")
	m.free()


func _tree_shot(tf: TreeField, club := 7) -> FlightSim:
	var c := Course.flat()
	c._trees = tf
	var f := FlightSim.new(c, 0.0, 0.0)
	f.start(Shot.make_full(PI / 2.0, club, Shot.UP_US - 1, Shot.DOWN_US), Golfer.new())
	f.run_to_end()
	return f


func test_trees() -> void:
	var free := _tree_shot(TreeField.new())
	# Un feuillu sur la trajectoire, la balle traverse le côté de sa couronne
	var y_mid := free.carry * 0.5
	var leafy := TreeField.new()
	leafy.add(3.5, y_mid, 0.0, 40.0, 6.0, false)
	var a := _tree_shot(leafy)
	var b := _tree_shot(leafy)
	check(a.in_leaves and a.y < free.y - 10.0 and a.y > y_mid - 5.0,
		"feuillage : la balle est freinée (%.0f m au lieu de %.0f) sans être arrêtée net" % [a.y, free.y])
	check(a.x == b.x and a.y == b.y and a.tree_hits == b.tree_hits, "arbres : même coup = même résultat (rejeu)")
	# En plein dans la couronne : la balle traverse l'arbre et ressort de l'autre côté, freinée et à
	# peine déviée (jamais renvoyée dans tous les sens comme par un ressort)
	var through_ok := true
	var hits := 0
	var worst := ""
	for ox in [-2.0, -1.0, 0.5, 1.5, 2.5]:
		var dense := TreeField.new()
		dense.add(ox, y_mid, 0.0, 40.0, 6.0, false)
		var r := _tree_shot(dense)
		hits += r.tree_hits
		var fine := r.y > y_mid + 2.0 and r.y < free.y and absf(r.x) < 0.3 * (r.y - y_mid) + 4.0
		if not fine:
			worst = "%.1f, %.1f (libre %.1f, milieu %.1f)" % [r.x, r.y, free.y, y_mid]
		through_ok = through_ok and fine
	check(through_ok and hits > 0, "couronne : la balle traverse et continue vers l'avant (%d branches touchées) %s" % [hits, worst])
	# Un tronc juste devant : la balle, encore basse, rebondit vers l'arrière
	var trunk := TreeField.new()
	trunk.add(0.0, 6.0, 0.0, 20.0, 4.0, false)
	var t := _tree_shot(trunk)
	check(t.tree_hits > 0 and t.y < 6.0, "tronc : la balle rebondit (finit à %.1f m)" % t.y)
	# Les arbres du vrai parcours sont bien chargés pour la physique
	var lc := Course.from_map("longchamp", 1)
	check(lc.trees().size() > 50, "Longchamp : %d arbres dans la physique" % lc.trees().size())


func test_swing_trace() -> void:
	var line := SwingTrace.random_line(12345)
	var ok := true
	for i in 200:
		ok = ok and SwingTrace.line_is_valid(SwingTrace.random_line(i * 31 + 7))
	check(ok and line != SwingTrace.random_line(12346), "lignes au hasard, toujours dans la zone et de longueur permise")
	var up_ok := true
	var min_ax := 1000
	var max_ax := 0
	var min_tilt := 0.0
	var max_tilt := 0.0
	for i in 300:
		var l := SwingTrace.random_line(i * 7919 + 3)
		up_ok = up_ok and l[3] < l[1] - 300
		min_ax = mini(min_ax, l[0])
		max_ax = maxi(max_ax, l[0])
		var tilt := rad_to_deg(atan2(l[2] - l[0], l[1] - l[3]))
		min_tilt = minf(min_tilt, tilt)
		max_tilt = maxf(max_tilt, tilt)
	check(up_ok and min_ax < 250 and max_ax > 750 and min_tilt < -30.0 and max_tilt > 30.0,
		"ligne toujours du bas vers le haut, départ à gauche/centre/droite, angles variés")
	check(not SwingTrace.line_is_valid(PackedInt32Array([500, 200, 500, 850])), "ligne du haut vers le bas refusée")
	var snap := Shot.make_full(0.0, 1, roundi(Shot.UP_US * 0.97), Shot.DOWN_US)
	check(snap.level() == 1.0 and Shot.make(0.0, 50, roundi(Shot.UP_US * 0.97), Shot.DOWN_US).level() < 1.0,
		"coup complet : 97 % compte pour 100 % (pas au putting)")
	var late := Shot.make_full(0.0, 1, 1_000_000, 0)
	late.down_us = late.down_time_us() + late.over_us()
	check(late.is_valid(), "jauge arrêtée au bout sans 3e touche : coup accepté (en retard au maximum)")
	check(not SwingTrace.line_is_valid(PackedInt32Array([0, 0, 1000, 1000])), "ligne trop longue refusée")
	var perfect := SwingTrace.evaluate(line, _trace_along(line, 0.0, 0.0, 0.0, 800), 1400)
	check(absf(perfect.path_deg) < 0.5 and absf(perfect.strike) < 0.05 and perfect.quality > 0.95, "tracé parfait : path neutre, impact au centre")
	var rotated := SwingTrace.evaluate(line, _trace_along(line, 8.0, 0.0, 0.0, 800), 1400)
	check(rotated.path_deg > 3.0, "tracé tourné : path de l'intérieur vers l'extérieur (%.1f°)" % rotated.path_deg)
	var shifted := SwingTrace.evaluate(line, _trace_along(line, 0.0, 90.0, 0.0, 800), 1400)
	check(shifted.strike > 0.4, "tracé décalé : impact sur la pointe")
	var high := SwingTrace.evaluate(line, _trace_along(line, 0.0, 0.0, 0.0, 800, 1.2), 1400)
	var low := SwingTrace.evaluate(line, _trace_along(line, 0.0, 0.0, 0.0, 800, 0.8), 1400)
	check(high.strike_v > 0.3 and low.strike_v < -0.3, "doigt plus loin que le bout = haut de la face, avant = bas")
	var shaky := SwingTrace.evaluate(line, _trace_along(line, 0.0, 0.0, 70.0, 800), 1400)
	check(shaky.quality < perfect.quality - 0.2, "tracé tremblant : contact moins bon")
	var slow := SwingTrace.evaluate(line, _trace_along(line, 0.0, 0.0, 0.0, 2500), 1400)
	check(slow.coverage < 0.7 and absf(slow.path_deg) > 2.0, "trop lent : élan incomplet, coup erratique")
	var c := Course.flat()
	var good := FlightSim.new(c, 0.0, 0.0)
	good.start(Shot.make_full(PI / 2.0, 8, Shot.UP_US - 1, Shot.DOWN_US), Golfer.new(), perfect)
	good.run_to_end()
	var mess := SwingTrace.neutral()
	mess.quality = 0.0 # tracé gribouillé : contact raté
	var bad := FlightSim.new(c, 0.0, 0.0)
	bad.start(Shot.make_full(PI / 2.0, 8, Shot.UP_US - 1, Shot.DOWN_US), Golfer.new(), mess)
	bad.run_to_end()
	check(bad.carry < good.carry * 0.65, "tracé gribouillé : contact raté, beaucoup moins loin (%.0f m au lieu de %.0f m)" % [bad.carry, good.carry])
	var toe := FlightSim.new(c, 0.0, 0.0)
	toe.start(Shot.make_full(PI / 2.0, 8, Shot.UP_US - 1, Shot.DOWN_US), Golfer.new(), shifted)
	toe.run_to_end()
	check(toe.carry < good.carry - 3.0 and absf(toe.x - good.x) < 4.0, "impact sur la pointe d'un fer : moins loin, à peine dévié (%+.1f m)" % (toe.x - good.x))
	var io := FlightSim.new(c, 0.0, 0.0)
	io.start(Shot.make_full(PI / 2.0, 8, Shot.UP_US - 1, Shot.DOWN_US), Golfer.new(), rotated)
	io.run_to_end()
	check(io.x > good.x + 2.0, "path intérieur-extérieur, face droite : draw (%.1f m)" % (io.x - good.x))
	# Rejeu serveur avec tracé
	var s := 202612073
	var h := HolePlay.full_hole(s)
	var shot := Shot.make_full(0.0, 1, 1_500_000, Shot.DOWN_US)
	var hole := h.hole_world()
	shot.aim_urad = roundi(atan2(hole.y - h.y, hole.x - h.x) * 1e6)
	shot.line = SwingTrace.random_line(99)
	shot.trace = _trace_along(shot.line, 5.0, 20.0, 10.0, 900)
	h.play(shot)
	var r := HoleReplay.replay_full(s, [Shot.from_dict(shot.to_dict())])
	check(r.ok and r.x == h.x and r.y == h.y, "coup avec tracé : le serveur obtient le même résultat")


func test_water() -> void:
	# Un trou avec de l'eau : on tire au cocheur vers le milieu de l'étang, à plusieurs forces
	var s := 202612073
	var c: Course = null
	while true:
		c = Course.from_seed(s)
		if not c.water.is_empty() and c.par != 3:
			break
		s += 1
	var w := c.water
	check(c.surface_at(w[0], w[1]) == Course.Surface.WATER, "l'étang est une surface d'eau")
	var club := 13
	var sx := w[0] - w[2] - 30.0 # 30 m avant le bord de l'eau
	while c.water_q(sx, w[1]) < 1.3 or c.out_of_bounds(sx, w[1]):
		sx += 2.0 # on se place hors de l'eau, dans les limites
	var h: HolePlay = null
	for k in range(30, 100, 3): # au moins une force finit dans l'eau
		h = HolePlay.full_hole(s)
		h.x = sx
		h.y = w[1]
		h.play(Shot.make_full(0.0, club, roundi(k / 100.0 * (Shot.UP_US - 1)), Shot.DOWN_US))
		if h.penalty != "":
			break
	check(h.strokes == 2 and h.penalty.begins_with("Dans l'eau") and h.course.water_q(h.x, h.y) > 1.0,
		"balle dans l'eau : 1 coup de pénalité, déposée hors de l'eau")


## Balle à l'eau : rejouer, drop latéral, ligne du drapeau, le long de tous les plans d'eau de Longchamp.
func test_relief() -> void:
	var edges := 0
	var lat := 0
	var line := 0
	var lat_ok := true
	var line_ok := true
	for n in range(1, 19):
		var c := HolePlay.map_hole("longchamp", n).course
		var hole := Vector2(c.hole_x, c.hole_y)
		var gx := -80.0
		while gx <= 80.0: # les bords de l'eau, en lignes droites vers le drapeau
			var was := false
			var y := 0.0
			while y < c.green_cy + 30.0:
				var wet := c.water_q(gx, y) < 1.0
				if wet and not was and y > 0.0 and not c.out_of_bounds(gx, y - 0.5):
					var e := Vector2(gx, y - 0.5)
					edges += 1
					var p := Relief.spot(c, Relief.LATERAL, Vector2.ZERO, e)
					if p != Relief.NONE:
						lat += 1 if p.distance_to(e) <= Relief.TWO_CLUBS + 0.001 else 0
						lat_ok = lat_ok and p.distance_to(hole) >= e.distance_to(hole) and Relief.playable(c, p, 0.4) and p.distance_to(e) <= Relief.LATERAL_MAX + 0.5
					var q := Relief.spot(c, Relief.LINE, Vector2.ZERO, e)
					if q != Relief.NONE:
						line += 1
						var d := (e - hole).normalized()
						line_ok = line_ok and absf((q - hole).cross(d)) < 0.01 and q.distance_to(hole) > e.distance_to(hole) and Relief.playable(c, q, 1.4)
				was = wet
				y += 0.5
			gx += 8.0
	check(edges > 20 and lat_ok and lat > edges * 0.8, "drop latéral : à deux bâtons, jamais plus près du trou, hors de l'eau (%d bords sur %d)" % [lat, edges])
	check(line_ok and line > edges * 0.8, "ligne du drapeau : derrière l'eau, exactement sur la ligne (%d bords sur %d)" % [line, edges])
	# Un vrai coup à l'eau, puis chaque choix : mêmes coups comptés, et le rejeu retrouve la balle
	var wet_play: HolePlay = null
	var wet_n := 0
	for n in range(1, 19):
		for club in [5, 8, 11, 13]:
			for k in [900_000, 1_250_000, 1_690_000]:
				if wet_play == null:
					var h := HolePlay.map_hole("longchamp", n)
					var shot := Shot.make_full(atan2(h.course.hole_y - h.y, h.course.hole_x - h.x), club, k, 0)
					shot.down_us = shot.down_time_us()
					h.play(shot)
					if h.relief_pending:
						wet_play = h
						wet_n = n
	check(wet_play != null, "un coup de départ finit dans l'eau (trou %d)" % wet_n)
	if wet_play == null:
		return
	var h := wet_play
	var before := Vector2(h.x, h.y)
	check(h.strokes == 2, "balle à l'eau : pénalité comptée avant le choix")
	var entry := Vector2(h.entry_x, h.entry_y)
	check(h.course.water_q(entry.x, entry.y) >= 1.0 and h.course.water_q(h.splash_x, h.splash_y) < 1.0, "point d'entrée hors de l'eau, plouf dans l'eau")
	var none := HolePlay.map_hole("longchamp", wet_n)
	none.play(Shot.from_dict(h.shots[0].to_dict()))
	check(Vector2(none.x, none.y) == before, "sans choix (coups gardés avant) : dépôt comme avant")
	var same := true
	for kind: int in Relief.KINDS:
		if not h.choose_relief(kind):
			continue
		# Application fermée avant de confirmer : le choix est encore offert à la reprise
		var r := RoundStats.new()
		r.note_live(h)
		var back := HolePlay.map_hole("longchamp", wet_n)
		r.restore_live(back)
		same = same and back.relief_pending and Vector2(back.x, back.y) == Vector2(h.x, h.y) and back.relief_spot(Relief.LATERAL) == h.relief_spot(Relief.LATERAL)
		var again := HolePlay.map_hole("longchamp", wet_n)
		same = same and again.play(Shot.from_dict(h.shots[0].to_dict())) == "" and Vector2(again.x, again.y) == Vector2(h.x, h.y) \
			and again.strokes == 2 and not again.relief_pending
	check(same, "chaque choix : 2 coups, même balle au rejeu et à la reprise")
	h.choose_relief(Relief.REPLAY)
	check(h.x == h.course.tee_x and h.y == h.course.tee_y and h.course.surface_at(h.x, h.y) == Course.Surface.TEE, "rejouer : retour au départ, bois 1 permis")
	h.confirm_relief()
	check(not h.choose_relief(Relief.LATERAL), "choix confirmé : on ne peut plus changer")
	var bad := Shot.from_dict(h.shots[0].to_dict())
	bad.relief = 7
	check(not bad.is_valid(), "choix inconnu refusé")


func test_longchamp() -> void:
	Course.layout = "longchamp"
	check(CourseMap.hole_count("longchamp") == 18, "18 trous dans data/longchamp")
	var pars := 0
	var ok := true
	var margin_ok := true
	var len_ok := true
	var w_in := 0
	var w_wet := 0
	for n in range(1, 19):
		var c := Course.from_seed(n)
		pars += c.par
		ok = ok and c.hole_number == n
		ok = ok and c.surface_at(c.tee_x, c.tee_y) == Course.Surface.TEE and not c.out_of_bounds(c.tee_x, c.tee_y)
		ok = ok and c.surface_at(c.hole_x, c.hole_y) == Course.Surface.GREEN and not c.out_of_bounds(c.hole_x, c.hole_y)
		var g := c.green
		for i in 36:
			var a := TAU * i / 36.0
			margin_ok = margin_ok and g.on_green(g.hole_x + cos(a) * 1.83, g.hole_y + sin(a) * 1.83)
		var yd := float(c.map.data.get("longueur_jeu", c.length)) / 0.9144 # le long de l'allée (doglegs)
		# 0,83 : le couloir du trou 11 n'a pas de place pour un départ plus reculé (environ 350 v pour 415)
		len_ok = len_ok and yd > c.map.yards * 0.83 and yd < float(c.map.data.verges_bleu) * 1.03
		for pond in c.map.ponds:
			# Points à 3 m d'écart dans chaque plan d'eau : presque tous sont de l'eau
			var r2 := Rect2(pond[0], Vector2.ZERO)
			for p in pond:
				r2 = r2.expand(p)
			var x := r2.position.x
			while x < r2.end.x:
				var y := r2.position.y
				while y < r2.end.y:
					if absf(x) < 150.0 and y > c.map.my0 + 5.0 and y < c.map.my0 + c.map.mny * c.map.mres - 5.0 \
							and Geometry2D.is_point_in_polygon(Vector2(x, y), pond):
						w_in += 1
						if c.surface_at(x, y) == Course.Surface.WATER:
							w_wet += 1
					y += 3.0
				x += 3.0
	check(pars == 72, "normale 72 (%d)" % pars)
	check(ok, "18 trous : départ sur le tertre, trou sur le vrai green")
	check(margin_ok, "règle des 6 pi sur les 18 vrais greens")
	check(len_ok, "longueurs proches de la carte de pointage (départs blancs à bleus, -17 % à +3 %)")
	check(w_wet > w_in * 0.97, "les étangs sont de l'eau (%d points sur %d)" % [w_wet, w_in])
	var c1 := Course.from_seed(1)
	check(absf(c1.height(0.0, 0.0)) < 0.5 and c1.height(0.0, 100.0) == Course.from_seed(1).height(0.0, 100.0), "relief réel lu au départ, toujours le même")
	var all_ok := true
	var all_same := true
	var total := 0
	var worst := 0
	for s in range(1, 19):
		var r := _bot_hole(s)
		var h: HolePlay = r.h
		var live: HolePlay = r.live
		all_ok = all_ok and h.holed
		all_same = all_same and live.x == h.x and live.y == h.y and live.strokes == h.strokes
		total += h.strokes
		worst = maxi(worst, h.strokes - h.course.par)
		var rep := HoleReplay.replay_full(s, h.shots)
		all_same = all_same and rep.ok and rep.putts == h.strokes and rep.holed
	check(all_ok, "un robot joue les 18 trous de Longchamp (%d coups, pire trou : %+d)" % [total, worst])
	check(all_same, "Longchamp : image par image = rejeu « serveur »")
	Course.layout = ""
	# Drapeaux au hasard à chaque ronde, toujours à 6 pi du bord; même numéro = mêmes drapeaux
	var entry := {}
	for e in CourseCatalog.list(20261208, 12345):
		if e.id == "longchamp":
			entry = e
	check(entry.get("ready", false), "Longchamp jouable dans le choix du parcours")
	var pins_ok := true
	var moved := 0
	for n in range(1, 19):
		var a := CourseCatalog.make_hole(entry, n, 777)
		var b := CourseCatalog.make_hole(entry, n, 777)
		var o := CourseCatalog.make_hole(entry, n, 0)
		pins_ok = pins_ok and a.course.hole_x == b.course.hole_x and a.course.hole_y == b.course.hole_y
		pins_ok = pins_ok and a.green.inside_by(a.green.hole_x, a.green.hole_y, Green.PIN_MARGIN)
		pins_ok = pins_ok and a.course.surface_at(a.course.hole_x, a.course.hole_y) == Course.Surface.GREEN
		if Course.dist(a.course.hole_x, a.course.hole_y, o.course.hole_x, o.course.hole_y) > 1.0:
			moved += 1
	check(pins_ok and moved >= 14, "Longchamp : drapeaux de la ronde valides et identiques pour tous (%d/18 déplacés)" % moved)
	var bot := _bot_entry(entry, 5, 777)
	var rep := HoleReplay.replay_entry(entry, 5, bot.shots, 777)
	check(bot.holed and rep.ok and rep.putts == bot.strokes, "Longchamp : rejeu « serveur » avec le catalogue (trou 5, %d coups)" % bot.strokes)


## Deuxième terrain : mêmes contrôles que Longchamp, des trois tertres.
func test_val_pinede() -> void:
	var entry := {}
	for e in CourseCatalog.list(20261208, 12345):
		if e.id == "val_pinede":
			entry = e
	check(entry.get("ready", false) and CourseMap.hole_count("val_pinede") == 18, "Val-Pinède : 18 trous, jouable dans le choix du parcours")
	var pars := 0
	var tees_ok := true
	var order_ok := true
	var pins_ok := true
	var len_ok := true
	var tot := {"avances": 0, "blancs": 0, "bleus": 0}
	for n in range(1, 19):
		for k: String in CourseCatalog.TEES:
			var h := CourseCatalog.make_hole(CourseCatalog.with_tee(entry, k), n, 777)
			var c := h.course
			var good := c.surface_at(c.tee_x, c.tee_y) == Course.Surface.TEE and not c.out_of_bounds(c.tee_x, c.tee_y)
			if not good:
				print("   trou %d, %s : surface %d, hors limites %s" % [n, k, c.surface_at(c.tee_x, c.tee_y), c.out_of_bounds(c.tee_x, c.tee_y)])
			tees_ok = tees_ok and good
			tot[k] += CourseCatalog.hole_yards(CourseCatalog.with_tee(entry, k), n)
			if k == "blancs":
				pars += c.par
				var gr := h.green.gradient(h.green.hole_x, h.green.hole_y)
				var p_ok := h.green.inside_by(h.green.hole_x, h.green.hole_y, Green.PIN_MARGIN) and sqrt(gr[0] * gr[0] + gr[1] * gr[1]) < 0.0301
				if not p_ok:
					print("   trou %d : drapeau sur une pente de %.1f %%" % [n, 100.0 * sqrt(gr[0] * gr[0] + gr[1] * gr[1])])
				pins_ok = pins_ok and p_ok
				var yd := float(c.map.data.longueur_jeu) / 0.9144
				len_ok = len_ok and absf(yd / c.map.yards - 1.0) < 0.11
	order_ok = tot.avances < tot.blancs and tot.blancs < tot.bleus
	check(pars == 72, "Val-Pinède : normale 72 (%d)" % pars)
	check(tees_ok, "Val-Pinède : les trois tertres sont de vrais départs, dans les limites")
	check(order_ok, "Val-Pinède : avancés %d v, blancs %d v, bleus %d v" % [tot.avances, tot.blancs, tot.bleus])
	check(len_ok, "Val-Pinède : longueurs à 11 % près de la carte")
	check(pins_ok, "Val-Pinède : drapeaux à 6 pi du bord, sur 3 % de pente ou moins")
	_check_pins_and_stops(entry)
	for k: String in ["blancs", "bleus"]:
		var total := 0
		var all_ok := true
		for n in range(1, 19):
			var e := CourseCatalog.with_tee(entry, k)
			var bot := _bot_entry(e, n, 777)
			var rep := HoleReplay.replay_entry(e, n, bot.shots, 777)
			if not (bot.holed and rep.ok and rep.putts == bot.strokes):
				print("   trou %d, %s : %d coups, rentrée %s, rejeu %s" % [n, k, bot.strokes, bot.holed, rep.ok])
				all_ok = false
			total += bot.strokes
		check(all_ok, "Val-Pinède : un robot joue les 18 trous, départs %s (%d coups), rejeu identique" % [k, total])


## Greens aux vraies pentes : le drapeau est toujours à un endroit prévu, et une balle lâchée n'importe où, vers le bas,
## finit toujours par s'arrêter d'elle-même (sans la limite de temps de la simulation).
func _check_pins_and_stops(entry: Dictionary) -> void:
	var listed := true
	var vary := 0
	var longest := 0
	var shots := 0
	for n in range(1, 19):
		var places := CourseMap.pin_places("val_pinede", n)
		var seen := {}
		for ps in range(0, 12):
			var h := CourseCatalog.make_hole(entry, n, ps)
			var q := Vector2(h.green.hole_x, h.green.hole_y)
			seen[q] = true
			listed = listed and places.has(q)
		vary += 1 if seen.size() > 1 else 0
		var c := Course.from_map("val_pinede", n)
		var y := 1.0
		while y < c.green.h:
			var x := 1.0
			while x < c.green.w:
				if c.green.on_green(x, y):
					var g := c.green.gradient(x, y)
					var p := PuttSim.new(c.green, x, y)
					p.course = c
					p.launch(atan2(-g[1], -g[0]), 3.0)
					p.run_to_end()
					longest = maxi(longest, p.steps)
					shots += 1
				x += 4.5
			y += 4.5
	check(listed and vary == 18, "Val-Pinède : drapeaux seulement aux endroits prévus, et ils changent d'une ronde à l'autre (%d trous)" % vary)
	check(longest < PuttSim.MAX_STEPS * 0.75, "Val-Pinède : une balle qui descend un green finit toujours par s'arrêter (%d essais, %.0f s au plus)" % [shots, longest / 600.0])


## Lecture du green : le robot essaie le putt, regarde où la balle finit, et corrige sa visée et sa force.
func _read_putt(h: HolePlay) -> Shot:
	var ball := Vector2(h.green_x(), h.green_y())
	var hole := Vector2(h.green.hole_x, h.green.hole_y)
	var at := hole + (hole - ball).normalized() * 0.35
	var best: Shot = null
	var best_d := INF
	for t in 14:
		var d := maxf(at.distance_to(ball), 0.3)
		var mode := 10 if d < 2.8 else (50 if d < 14.0 else 120)
		var s := Shot.make((at - ball).angle(), mode, clampi(roundi(d / (mode * Shot.FT) * Shot.UP_US), 1, Shot.UP_US - 1), Shot.DOWN_US)
		var p := PuttSim.new(h.green, ball.x, ball.y)
		p.course = h.course
		p.start(s)
		p.run_to_end()
		if p.holed:
			return s
		var end := Vector2(p.x, p.y)
		var left := end.distance_to(hole) + (100.0 if p.in_water else 0.0)
		if left < best_d:
			best_d = left
			best = s
		at += (hole - end).limit_length(4.0) * (0.7 if t < 7 else 0.35)
	return best


func _bot_entry(entry: Dictionary, n: int, pin_seed: int) -> HolePlay:
	var h := CourseCatalog.make_hole(entry, n, pin_seed)
	var wet := 0 # balles à l'eau de suite : le robot change de distance
	while not h.holed and h.strokes < 15:
		var had := h.strokes
		var hole := h.hole_world()
		var target := _bot_target(h, hole)
		var aim := atan2(target.y - h.y, target.x - h.x)
		var d := Vector2(target.x - h.x, target.y - h.y).length() if target != hole else h.distance_to_hole()
		var shot: Shot
		if h.on_green_area():
			shot = _read_putt(h)
		else:
			var club := Clubs.count() - 1
			for c in range(Clubs.first_on(h.course.surface_at(h.x, h.y)), Clubs.count()):
				if FlightSim.full_carry(c) <= d * 0.93:
					club = c
					break
			var want: float = d * [0.93, 1.02, 0.7, 0.5][wet % 4]
			if wet > 0:
				for c in range(Clubs.first_on(h.course.surface_at(h.x, h.y)), Clubs.count()):
					if FlightSim.full_carry(c) >= want:
						club = c
			var lv := clampf(want / FlightSim.full_carry(club), 0.05, 0.999)
			shot = Shot.make_full(aim, club, roundi(lv * Shot.UP_US), Shot.DOWN_US)
		h.play(shot)
		wet = wet + 1 if h.strokes > had + 1 else 0
	return h


func test_miss_face() -> void:
	print("\n[Coup complètement raté : face très ouverte]")
	for lvl in [3, 2, 0]:
		var s := Shot.new()
		s.kind = Shot.Kind.FULL
		s.club = 4
		s.difficulty = lvl
		s.up_us = 1_000_000
		s.down_us = s.down_time_us() + s.over_us()
		var miss := rad_to_deg(s.face_error())
		check(absf(miss - float(Shot.MISS_FACE_DEG[lvl])) < 0.05, "niveau %s, raté complet : face ouverte de %.1f°" % [Shot.LEVEL_NAMES[lvl], miss])
		s.down_us = s.down_time_us() - s.over_us()
		check(absf(rad_to_deg(s.face_error()) + float(Shot.MISS_FACE_DEG[lvl])) < 0.05, "niveau %s, beaucoup trop tôt : face fermée d'autant" % Shot.LEVEL_NAMES[lvl])
	var p := Shot.new()
	p.kind = Shot.Kind.FULL
	p.club = 4
	p.difficulty = 2
	p.up_us = 1_000_000
	p.down_us = p.down_time_us() + 20_000
	var small := rad_to_deg(p.face_error())
	check(small > 0.5 and small < 0.65, "Pro, 20 ms de retard : erreur fine inchangée (%.2f°)" % small)
	p.down_us = p.down_time_us() + 110_000
	var mid := rad_to_deg(p.face_error())
	check(mid > 5.0, "Pro, 110 ms de retard : face déjà bien ouverte (%.1f°, avant 3,2°)" % mid)


## Statistiques de la ronde, reprise après fermeture de l'application, records (game/round_stats.gd).
func test_round_stats() -> void:
	var r := RoundStats.new()
	r.round_path = "user://test_ronde.cfg"
	r.records_path = "user://test_records.cfg"
	r.shots_dir = "user://test_rondes"
	for f in [r.round_path, r.records_path]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	r.reset("longchamp", 1234)
	# Trou 1, normale 4 : départ dans l'allée, green en 2, 2 putts = normale
	r.begin_hole(1, 4)
	r.note_shot(1, 1, Course.Surface.FAIRWAY, false)
	r.note_shot(2, 2, Course.Surface.GREEN, false)
	r.note_shot(3, 3, Course.Surface.GREEN, false)
	r.finish_hole(4, 2)
	# Trou 2, normale 4 : départ à l'eau (pénalité), green en 4, 1 putt
	r.begin_hole(2, 4)
	r.note_shot(1, 2, Course.Surface.ROUGH, true)
	r.note_shot(2, 3, Course.Surface.ROUGH, false)
	r.note_shot(3, 4, Course.Surface.GREEN, false)
	r.finish_hole(5, 1)
	# Trou 3, normale 3 : trou d'un coup (allée sans objet)
	r.begin_hole(3, 3)
	r.note_shot(1, 1, Course.Surface.GREEN, false)
	r.finish_hole(1, 0)
	var t := r.totals()
	check(t.holes == 3 and t.strokes == 10 and t.par == 11, "ronde : 10 coups sur 3 trous (normale 11)")
	check(t.fairway_holes == 2 and t.fairways == 1, "allées : 1 sur 2 (pas compté sur une normale 3)")
	check(t.gir == 2, "greens en régulation : 2 sur 3")
	check(t.putts == 3 and t.penalties == 1, "3 putts, 1 pénalité")
	check(t.aces == 1 and t.eagles == 1 and t.pars == 1 and t.bogeys == 1, "trou d'un coup, normale, boguey")
	# Reprise : la ronde relue reprend au trou 4
	r.begin_hole(4, 5)
	r.save_round()
	var r2 := RoundStats.new()
	r2.round_path = r.round_path
	check(r2.load_round() and r2.course_id == "longchamp" and r2.pin_seed == 1234, "ronde relue (parcours, drapeaux)")
	check(r2.next_hole() == 4 and r2.totals().strokes == 10, "reprise au trou 4 avec les 3 trous joués")
	r.hole_no = 3
	check(r.next_hole() == 4, "trou terminé : on reprend au suivant")
	r.clear_round()
	check(not RoundStats.new().load_round() or not FileAccess.file_exists(r.round_path), "ronde effacée")
	# Records
	r.hole_no = 1
	check(not r.record_hole(), "premier score sur un trou : pas encore un record battu")
	r.holes[1].strokes = 3
	check(r.record_hole() and r.best_on_hole(1) == 3, "meilleur score du trou battu")
	check(not r.record_round("2026-12-10").official, "ronde incomplète : pas un record")
	for n in range(4, 19): # le reste de la ronde à la normale
		r.holes[n] = {"strokes": 4, "par": 4, "putts": 2, "fairway": 1, "gir": 1, "penalties": 0}
	var a := r.record_round("2026-12-11")
	check(a.first and a.best_total == 69, "première ronde enregistrée")
	r.holes[2].strokes = 4
	var b := r.record_round("2026-12-12")
	check(b.new_best and b.best_total == 68 and b.rounds == 3, "nouveau record de ronde")
	r.holes[2].strokes = 9
	var c := r.record_round("2026-12-13")
	check(not c.new_best and c.best_total == 68, "ronde moins bonne : le record reste")
	check(RoundStats.stats_line(r.totals()).begins_with("Allées 16/17 · Greens 17/18"), "ligne de statistiques")
	# Chaque niveau et chaque format a ses records
	var rec := r.load_records()
	check(RoundStats.leaderboard(rec, "longchamp", "18", 1).map(func(e: Dictionary) -> int: return e.total) == [68, 69, 73],
		"meilleures rondes dans l'ordre")
	check(RoundStats.leaderboard(rec, "longchamp", "18", 2).is_empty(), "record amateur absent du niveau Pro")
	check(RoundStats.leaderboard(rec, "longchamp", "aller", 1).is_empty(), "record de 18 trous absent de l'aller")
	r.level = 3
	check(r.best_on_hole(1) == -1 and RoundStats.hole_best(rec, "longchamp", 1, RoundStats.NO_LEVEL) == 3, "meilleur trou par niveau")
	check(r.record_round("2026-12-14").first, "premier record au niveau Élite")
	# Un trou recommencé : ni record de trou, ni record de ronde
	r.hole_no = 1
	r.restart_hole()
	check(not r.holes.has(1), "trou recommencé : son score est effacé")
	r.begin_hole(1, 4)
	r.finish_hole(1, 0)
	r.record_hole()
	check(r.best_on_hole(1) == -1, "trou recommencé : pas de record de trou")
	var d := r.record_round("2026-12-15")
	check(not d.official and not d.new_best and d.best_total == 73, "trou recommencé : la ronde ne bat pas le record")
	# Une ronde de neuf trous au retour
	r.reset("longchamp", 5, "retour", 2)
	check(r.next_hole() == 10 and r.last_hole() == 18, "retour : trous 10 à 18")
	for n in range(10, 19):
		r.holes[n] = {"strokes": 4, "par": 4, "putts": 2, "fairway": 1, "gir": 1, "penalties": 0}
	check(r.record_round("2026-12-16").official, "retour complet : ronde officielle")
	check(r.load_records().history.size() == 7, "historique des rondes")
	# Records d'une version d'avant (sans niveau) : gardés, visibles dans « Tous »
	var old := {"best": {"longchamp": {"total": 60, "diff": -12, "date": "2026-12-01"}}, "best_hole": {"longchamp:1": 2}, "top": {}}
	check(RoundStats.leaderboard(old, "longchamp", "18", RoundStats.NO_LEVEL)[0].total == 60
		and RoundStats.leaderboard(old, "longchamp", "18", 1).is_empty(), "ancien record gardé, sans niveau")
	check(RoundStats.hole_best(old, "longchamp", 1, RoundStats.NO_LEVEL) == 2, "ancien meilleur trou gardé")
	for f in [r.round_path, r.records_path]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))


## Application fermée au milieu d'un trou : même balle, mêmes coups; les coups gardés se rejouent à l'identique.
func test_round_resume() -> void:
	var r := RoundStats.new()
	r.round_path = "user://test_reprise.cfg"
	r.records_path = "user://test_reprise_records.cfg"
	r.shots_dir = "user://test_rondes"
	r.reset("longchamp", 77, "retour", 1)
	var play := HolePlay.map_hole("longchamp", 10, 77)
	r.begin_hole(10, play.course.par)
	var h := play.hole_world()
	var s1 := Shot.make_full(atan2(h.y - play.y, h.x - play.x), 1, 900_000, 0)
	s1.down_us = s1.down_time_us()
	play.play(s1)
	r.note_live(play)
	var s2 := Shot.make_full(atan2(h.y - play.y, h.x - play.x) + 0.02, 8, 700_000, 0)
	s2.down_us = s2.down_time_us() + 20_000
	r.note_live(play, s2) # la balle part, et l'application est fermée pendant le vol
	r.save_round()
	play.play(s2)
	var r2 := RoundStats.new()
	r2.round_path = r.round_path
	check(r2.load_round() and r2.next_hole() == 10 and r2.format == "retour" and r2.live_strokes() == 2, "reprise : trou 10, 2 coups")
	var again := HolePlay.map_hole("longchamp", 10, 77)
	var pending := r2.restore_live(again)
	check(pending != null and again.play(pending) == "", "reprise : le coup interrompu est rejoué")
	check(again.x == play.x and again.y == play.y and again.strokes == play.strokes and again.shots.size() == 2,
		"reprise : balle et nombre de coups identiques")
	# Les coups gardés en fichier redonnent la même balle
	r.finish_hole(play.strokes, 0)
	r.save_hole_shots(play.shots)
	var name := r._save_replay("2026-12-25")
	var rep := r.load_replay(name)
	check(rep.get("physics", 0) == HoleReplay.PHYSICS_VERSION and int(rep.pin_seed) == 77, "ronde gardée : version et drapeaux")
	var third := HolePlay.map_hole("longchamp", 10, 77)
	for d in rep.holes["10"].shots:
		third.play(Shot.from_dict(d))
	check(third.x == play.x and third.y == play.y, "ronde gardée : rejouée à l'identique")
	r.clear_round()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/%s" % [r.shots_dir, name]))


# ---------------------------------------------------------------- le trou, le poteau et les pentes, pour tous les coups

## Balle qui roule sans glisser depuis (x, y), comme après un chip.
func _rolling(c: Course, x: float, y: float, a: float, v: float) -> FlightSim:
	var f := FlightSim.new(c, x, y)
	f.vx = cos(a) * v
	f.vy = sin(a) * v
	f.qx = f.vx
	f.qy = f.vy
	f._hx = cos(a)
	f._hy = sin(a)
	f.phase = FlightSim.Phase.ROLL
	return f


func test_pin_and_cup() -> void:
	var c := Course.flat()
	c.length = c.hole_y
	# Le chip de la vidéo du 24 déc. : plein centre à 3 m/s. La balle traversait le poteau et finissait 7 m plus loin.
	var f := _rolling(c, c.hole_x, c.hole_y - 0.5, PI / 2.0, 3.0)
	f.run_to_end()
	var d := Course.dist(f.x, f.y, c.hole_x, c.hole_y)
	print("  chip plein centre à 3 m/s : %s" % ("dans le trou" if f.holed else "reste à %.2f m" % d))
	check(f.pin_hit and (f.holed or d < 1.5), "plein centre à 3 m/s : la balle frappe le poteau et reste tout près")
	for v in [0.9, 1.2, 1.7]:
		f = _rolling(c, c.hole_x, c.hole_y - 0.4, PI / 2.0, v)
		f.run_to_end()
		check(f.holed, "plein centre à %.1f m/s : dans le trou" % v)
	# Aucune vitesse ne traverse le poteau
	for v in [6.0, 15.0, 40.0]:
		f = _rolling(c, c.hole_x, c.hole_y - 0.6, PI / 2.0, v)
		f.run_to_end()
		check(f.pin_hit, "à %d m/s : le poteau est touché" % v)
	# À côté du trou : rien ne change
	f = _rolling(c, c.hole_x + 0.06, c.hole_y - 0.5, PI / 2.0, 1.5)
	f.run_to_end()
	check(not f.holed and not f.pin_hit and not f.lip, "à 6 cm du centre : la balle passe à côté")
	# En vol : la balle frappe le poteau, ou tombe directement dans le trou
	f = FlightSim.new(c, c.hole_x, c.hole_y - 1.0)
	f.z = 1.0
	f.vy = 25.0
	f.phase = FlightSim.Phase.AIR
	f.run_to_end()
	check(f.pin_hit, "en vol à 1 m de haut : la balle frappe le poteau")
	f = FlightSim.new(c, c.hole_x + 0.032, c.hole_y)
	f.z = 0.3
	f.phase = FlightSim.Phase.AIR
	f.run_to_end()
	check(f.holed, "balle qui tombe droit dans le trou : dedans, sans rebond sur le gazon")


## Le bord arrondi du trou : une balle qui le frôle est un peu déviée vers lui, d'autant plus qu'elle est lente,
## sans rendre le trou vraiment plus large.
func test_edge_of_hole() -> void:
	var c := Course.flat()
	for putt in [true, false]:
		var who := "putt" if putt else "chip"
		var slow := _turn_past_hole(c, putt, 0.066, 0.5)
		var fast := _turn_past_hole(c, putt, 0.066, 1.6)
		check(slow > 0.5 and slow < 6.0, "%s lent à 1,2 cm du bord : dévié de %.1f° vers le trou" % [who, slow])
		check(fast > 0.01 and fast < 1.0, "%s rapide à 1,2 cm du bord : à peine dévié (%.1f°)" % [who, fast])
		check(absf(_turn_past_hole(c, putt, 0.10, 0.5)) < 0.01, "%s à 4,6 cm du bord : tout droit" % who)


## Le trou capture une balle comme un vrai : modèle de Holmes (« Putting: How a golf ball and hole interact », 1991),
## vitesse maximale 1,63 m/s plein centre, de moins en moins vers le bord. Et une balle qui meurt à côté n'y tombe pas.
func test_capture_width() -> void:
	var c := Course.flat()
	for v in [0.45, 0.66, 0.94, 1.2, 1.4]:
		var best := 0
		for mm in range(0, 70):
			var p := PuttSim.new(c.green, c.green.hole_x + mm * 0.001, c.green.hole_y - 0.12)
			p.course = c
			p.vy = sqrt(v * v + 2.0 * c.green.green_decel() * 0.066)
			p.rolling = true
			p.run_to_end()
			if p.holed:
				best = mm
		var real := Cup.HOLE_R * 1000.0 * sqrt(1.0 - v / 1.63)
		check(absf(best - real) < 5.0, "à %.2f m/s, le trou prend la balle jusqu'à %d mm du centre (vrai trou : %d)" % [v, best, real])
	var dead := PuttSim.new(c.green, c.green.hole_x + 0.06, c.green.hole_y - 0.5)
	dead.course = c
	dead.launch(PI / 2.0, 0.5)
	dead.run_to_end()
	check(not dead.holed, "balle qui meurt à 6 mm du bord : elle reste sur le gazon")


## Au départ d'un putt, la balle glisse puis roule ; la distance sur le plat reste celle de la jauge.
func test_putt_skid() -> void:
	var c := Course.flat()
	for power in [1.0, 5.0, 15.0]:
		var p := PuttSim.new(c.green, c.green.hole_x + 0.7, 2.0)
		p.course = c
		p.launch(PI / 2.0, power)
		var skid := 0.0
		var free := Course.flat().green
		p.green = free
		free.hole_x += 500.0
		while p.rolling:
			p.step()
			if p.sliding:
				skid = p.y - 2.0
		check(absf(p.y - 2.0 - power) < 0.02 * power, "putt de %.0f m : s'arrête à %.2f m" % [power, p.y - 2.0])
		check(skid > 0.04 * power and skid < 0.18 * power, "... après avoir glissé sur %.0f cm" % (skid * 100.0))


## Angle (degrés, positif = vers le trou) dont tourne une balle qui passe à `off` du centre du trou, à la vitesse v.
func _turn_past_hole(c: Course, putt: bool, off: float, v: float) -> float:
	if putt:
		var p := PuttSim.new(c.green, c.green.hole_x + off, c.green.hole_y - 0.09)
		p.course = c
		p.vy = v
		p.rolling = true
		while p.rolling and p.y < c.green.hole_y + 0.09:
			p.step()
		return rad_to_deg(atan2(-p.vx, p.vy))
	var f := _rolling(c, c.hole_x + off, c.hole_y - 0.09, PI / 2.0, v)
	while f.phase == FlightSim.Phase.ROLL and f.y < c.hole_y + 0.09:
		f.step()
	return rad_to_deg(atan2(-f.vx, f.vy))


## Allée : la balle garde son élan au premier rebond (vidéo du 24 déc. : elle flottait à 2 m de haut en avançant à peine).
func test_fairway_first_bounce() -> void:
	for club in [Clubs.DRIVER, 2, 8]:
		var f := FlightSim.new(Course.flat(), 0.0, 0.0)
		f.start(Shot.make_full(PI / 2.0, club, Shot.UP_US - 1, Shot.DOWN_US), Golfer.new())
		var before := 0.0
		while f.bounces == 0:
			before = f.vy
			f.step()
		var after := f.vy
		var hop := 0.0
		while f.bounces == 1 and f.phase == FlightSim.Phase.AIR:
			f.step()
			hop = maxf(hop, f.z)
		check(after > before * 0.33 and hop > 0.3 and hop < 1.2,
			"%s dans l'allée : premier rebond vers l'avant (%.0f puis %.0f m/s), %.1f m de haut" % [Clubs.LIST[club].name, before, after, hop])


## Même pente pour un putt et pour un chip, sur les 18 greens; et la balle suit la pente sur toutes les surfaces.
func test_slopes_everywhere() -> void:
	var worst := 0.0
	var curve := 0.0
	var moved := {}
	for n in range(1, 19):
		var c := Course.from_map("longchamp", n)
		c._trees = TreeField.new()
		c.hole_x += 500.0 # le trou ne gêne pas la mesure
		c.green.hole_x += 500.0
		for i in 4:
			var a := TAU * i / 4.0 + n
			var p := PuttSim.new(c.green, c.green_half.x, c.green_half.y)
			p.course = c
			p.vx = cos(a) * 1.8
			p.vy = sin(a) * 1.8
			p.rolling = true
			p.run_to_end()
			var f := _rolling(c, c.green_cx, c.green_cy, a, 1.8)
			f.run_to_end()
			worst = maxf(worst, Course.dist(p.x + c.green_origin_x(), p.y + c.green_origin_y(), f.x, f.y))
			curve = maxf(curve, absf((f.y - c.green_cy) * cos(a) - (f.x - c.green_cx) * sin(a)))
		# Balle lancée en travers de la pente : elle doit dévier vers le bas sur chaque surface
		var r := Mulberry32.new(n)
		for i in 200:
			var x := c.green_cx + (r.next() - 0.5) * 80.0
			var y := c.green_cy + (r.next() - 0.5) * 80.0 if i % 2 == 0 else r.next() * c.length
			var s := c.surface_at(x, y)
			var g := c.roll_gradient(x, y)
			var sl := Vector2(g[0], g[1])
			if sl.length() < 0.05 or s == Course.Surface.WATER or c.out_of_bounds(x, y) or (moved.has(s) and moved[s].size() >= 40):
				continue
			var f := _rolling(c, x, y, sl.angle() + PI / 2.0, 1.5)
			f.run_to_end()
			if c.surface_at(f.x, f.y) != s:
				continue
			if not moved.has(s):
				moved[s] = []
			moved[s].append(-Vector2(f.x - x, f.y - y).dot(sl.normalized()))
	print("  greens : écart putt/chip %.4f m, courbe jusqu'à %.2f m" % [worst, curve])
	check(worst < 0.01 and curve > 0.3, "18 greens : un chip et un putt suivent exactement la même pente")
	for s in [Course.Surface.FAIRWAY, Course.Surface.ROUGH, Course.Surface.DEEP_ROUGH, Course.Surface.SAND, Course.Surface.GREEN]:
		var l: Array = moved.get(s, [])
		l.sort()
		var down := l.filter(func(q: float) -> bool: return q > 0.0).size()
		print("  %s : %d balles en travers de la pente, déviation médiane %.0f cm" % [Course.SURFACE_NAMES[s], l.size(), (l[l.size() / 2] if not l.is_empty() else 0.0) * 100.0])
		check(l.size() >= 5 and down >= l.size() * 0.9, "%s : la balle dévie vers le bas" % Course.SURFACE_NAMES[s])


## Une balle que la pente ramène vers le golfeur roule comme un putt (elle freinait trop).
class _Ramp extends Course:
	func surface_at(_x: float, _y: float) -> int:
		return Course.Surface.GREEN
	func gradient(_x: float, _y: float) -> PackedFloat64Array:
		return PackedFloat64Array([0.0, 0.12])
	func height(_x: float, y: float) -> float:
		return 0.12 * y


func test_rolls_back_down() -> void:
	var c := _Ramp.new()
	c.green = Green.flat(10.0)
	c.green_cy = 2000.0
	c.hole_y = 2000.0
	c._trees = TreeField.new()
	var f := _rolling(c, 0.0, 0.0, PI / 2.0, 2.0)
	while f.phase != FlightSim.Phase.DONE and f.y > -3.0:
		f.step()
	check(f.y <= -3.0, "pente de 12 % : la balle monte, s'arrête et redescend")


## Les bruitages : chaque son existe, la frappe dépend du bâton, et les écouter ne change pas la physique.
func test_sounds() -> void:
	for k: String in Sound.SFX:
		for s in Sound.SFX[k]:
			check(s is AudioStreamOggVorbis and s.get_length() > 0.03, "bruitage « %s » lisible" % k)
	check(Sound.club_sound(1) == "bois1" and Sound.club_sound(3) == "bois" and Sound.club_sound(4) == "hybride" and Sound.club_sound(5) == "fer"
		and Sound.club_sound(10) == "fer" and Sound.club_sound(11) == "cocheur", "le son suit le bâton")
	check(Sound.putt_db(0.5) < Sound.putt_db(5.0) and Sound.putt_db(40.0) <= -3.0, "putt : plus fort = plus sonore")
	check(Sound.wind_db(0.0) < Sound.wind_db(3.0) and Sound.wind_db(3.0) < Sound.wind_db(8.0), "vent : plus fort = plus sonore")
	var ends := []
	var heard := _Ear.new()
	for listen in [false, true]:
		var p := HolePlay.full_hole(20261208)
		var ears := BallSounds.new(heard)
		p.begin(Shot.make_full(PI / 2.0, 8, 1_500_000, 720_000))
		while p.is_moving():
			if listen:
				ears.before(p)
			p.step()
			if listen:
				ears.after()
		ends.append(Vector3(p.x, p.y, p.flight.bounces))
	check(ends[0] == ends[1], "écouter la balle ne change pas le coup")
	check(heard.names.filter(func(n: String) -> bool: return n.begins_with("sol_")).size() == int(ends[1].z) and ends[1].z > 0,
		"un bruit de sol par rebond (%d)" % int(ends[1].z))
	heard.free()


class _Ear extends Sound:
	var names: Array[String] = []
	func play(sfx: String, _volume_db := 0.0, _pitch := 1.0) -> void:
		names.append(sfx)


func test_carry_by_level() -> void:
	var ok := true
	for c in range(1, Clubs.count()):
		for l in range(1, Shot.LEVELS.size()):
			ok = ok and FlightSim.full_carry(c, l) > FlightSim.full_carry(c, l - 1)
	check(ok and FlightSim.full_carry(8) == FlightSim.full_carry(8, 2), "portée de chaque bâton selon le niveau")


## L'alerte d'eau des repères de visée.
func test_landing_preview() -> void:
	Course.layout = ""
	check(LandingPreview.water(Course.flat(), 0.0, 0.0, Shot.make_full(PI / 2.0, 8, Shot.UP_US - 1, 0)) == LandingPreview.Water.NONE,
		"pas d'eau : pas d'alerte")
	# Trou 2 de Longchamp, bois 5 en Élite, droit devant : l'étang des vidéos du 25 déc.
	var h := HolePlay.map_hole("longchamp", 2)
	var hole := h.hole_world()
	var wet := {}
	for off in range(-14, 15, 2):
		var s := Shot.make_full(atan2(hole.y - h.y, hole.x - h.x) + deg_to_rad(off), 3, Shot.UP_US - 1, 0)
		s.difficulty = 3
		var r := LandingPreview.water(h.course, h.x, h.y, s)
		s.down_us = s.down_time_us()
		h.course.wind_x = 0.0
		h.course.wind_y = 0.0
		var f := FlightSim.new(h.course, h.x, h.y)
		f.start(s, Golfer.new())
		f.run_to_end()
		if f.in_water and f.tree_hits == 0:
			wet[off] = r == LandingPreview.Water.IN
	check(wet.size() > 0 and not wet.values().has(false), "trou 2 : l'étang est annoncé pour chaque visée qui y finit (%s)" % [wet])


## Pour des greens variés : le putt « idéal » tombe, et l'analyse nomme la bonne cause.
func test_putt_report() -> void:
	var n := 0
	var found := 0
	var drops := 0
	var named := {PuttReport.Fault.FORCE: 0, PuttReport.Fault.AIM: 0, PuttReport.Fault.TIMING: 0}
	var tried := 0
	for sd in range(1, 41):
		var g := Green.from_seed(sd)
		n += 1
		var direct := atan2(g.hole_y - g.start_y, g.hole_x - g.start_x)
		var d := Course.dist(g.start_x, g.start_y, g.hole_x, g.hole_y)
		var s0 := PuttReport._solve(g, null, g.start_x, g.start_y, direct, d, -1.0)
		if s0.is_empty():
			continue
		found += 1
		drops += int(PuttReport._drops(g, null, g.start_x, g.start_y, direct + s0.off, s0.power))
		var up := func(p: float) -> int: return roundi(p / (120.0 * Shot.FT) * Shot.UP_US)
		var good := Shot.DOWN_US
		tried += 1
		# Une seule erreur à la fois, assez grosse pour rater
		var err := 0.35 / d
		var cases := {
			PuttReport.Fault.FORCE: Shot.make(direct + s0.off, 120, up.call(s0.power * 1.1 + 5.0), good),
			PuttReport.Fault.AIM: Shot.make(direct + s0.off + err, 120, up.call(s0.power), good),
			PuttReport.Fault.TIMING: Shot.make(direct + s0.off, 120, up.call(s0.power), good + roundi(err / Shot.TIMING_GAIN * 1e6))}
		for k: int in cases:
			var r := PuttReport.analyse(g, null, g.start_x, g.start_y, cases[k])
			named[k] += int(not r.is_empty() and int(r.fault) == k)
			if k == PuttReport.Fault.AIM:
				PuttWords.title(r)
				PuttWords.rows(r)
	check(found >= n - 2, "analyse du putt : une bonne ligne trouvée sur %d greens / %d" % [found, n])
	check(drops == found, "analyse du putt : la force et la visée données rentrent le putt (%d / %d)" % [drops, found])
	for k: int in named:
		check(named[k] >= tried * 0.9, "analyse du putt : cause %d bien nommée (%d / %d)" % [k, named[k], tried])


## Portées de la jauge d'un chip : la moitié de la portée = la moitié de la distance pour le même geste.
func test_short_reach() -> void:
	var carry := func(r: int, power: float) -> float:
		var s := Shot.make_full(PI / 2.0, Clubs.count() - 1, roundi((Shot.UP_US - 1) * power), 0, false, Shot.Style.CHIP)
		s.reach = r
		s.down_us = s.down_time_us()
		check(s.is_valid(), "chip à portée %d %% accepté" % r)
		var f := FlightSim.new(Course.flat(), 0.0, 0.0)
		f.start(Shot.from_dict(s.to_dict()), Golfer.new())
		while f.phase == FlightSim.Phase.AIR:
			f.step()
		return f.carry
	var full: float = carry.call(100, 1.0)
	check(absf(carry.call(50, 0.9) / full - 0.45) < 0.04, "chip : portée 50 %, jauge à 90 % = 45 % de la distance")
	check(absf(carry.call(25, 0.6) / full - 0.15) < 0.04, "mini chip : portée 25 %, jauge à 60 % = 15 % de la distance")
	var bad := Shot.make_full(0.0, Clubs.count() - 1, 1000, Shot.DOWN_US)
	bad.reach = 25
	check(not bad.is_valid(), "portée courte refusée pour un élan complet")
	bad.reach = 60
	bad.style = Shot.Style.CHIP
	check(not bad.is_valid(), "portée inconnue refusée")


## Le partenaire putte du green, d'un autre angle, atteint le trou, et sa balle tourne avec la pente.
func test_partner_putt() -> void:
	var g := Green.flat(10.0)
	g.tx = 0.02
	g.hole_y = 12.0
	var me := Vector2(g.hole_x, 17.0)
	for level in 4:
		var p := PartnerPutt.spot(g, me.x, me.y, level, level)
		check(p != Vector2.INF and g.on_green(p.x, p.y), "partenaire : placé sur le green")
		var hole := Vector2(g.hole_x, g.hole_y)
		var a := rad_to_deg(absf((p - hole).angle_to(me - hole)))
		check(a > 15.0 and a < 60.0, "partenaire : jamais sur la ligne du joueur (%d°)" % roundi(a))
		var sim := PartnerPutt.roll(g, null, p, PartnerPutt.shot(g, null, p))
		sim.run_to_end()
		var past := (Vector2(sim.x, sim.y) - p).dot((hole - p).normalized()) - hole.distance_to(p)
		check(sim.holed or past > 0.0 and past < 1.5, "partenaire : il a la bonne force (%.2f m)" % past)
	check(PartnerPutt.spot(g, g.hole_x + 0.5, g.hole_y, 2, 0) == Vector2.INF, "partenaire : rien pour un tout petit putt")
