class_name GolferLook
extends RefCounted
## L'apparence du golfeur choisie dans « Mon golfeur » : styles de tête et couleurs. Purement cosmétique : rien ici ne
## touche à l'élan, à la physique ou aux talents. Les valeurs par défaut sont le golfeur d'origine.
## Les pièces (assets/golfeur/pieces.glb) et la palette viennent de tools/golfeur3/pieces.py.

const PATH := "user://golfeur.cfg"

## Cases de la palette 8 x 4 (même ordre que PAL dans tools/golfeur3/pieces.py)
const PALETTE := ["peau", "polo", "pantalon", "garniture", "ceinture", "cheveux", "blanc", "iris",
	"noir", "bouche", "gant", "metal", "semelle", "chapeau", "visiere", "levre",
	"souliers", "bande", "fanion", "mat", "sourcils", "paupiere", "barbe", "monture",
	"verre", "dents", "taches", "bijou"]

## Styles : type → [[id, nom, pièces…], …]. Le premier est celui de départ.
const STYLES := {
	"expression": [["doux", "Souriant", "yeux", "sourcils_doux", "bouche_sourire"],
		["rire", "Radieux", "yeux", "sourcils_doux", "bouche_rire"],
		["taquin", "Taquin", "yeux", "sourcils_taquin", "bouche_coin"],
		["concentre", "Concentré", "yeux", "sourcils_concentre", "bouche_droite"],
		["cils", "Longs cils", "yeux", "cils", "sourcils_fins", "bouche_levres"],
		["cils_rire", "Éclatant", "yeux", "cils", "sourcils_fins", "bouche_rire"]],
	"taches": [["sans", "Sans"], ["avec", "Avec", "taches"]],
	"coiffure": [["classique", "Classique"], ["ras", "Ras"], ["pics", "En pics"], ["boucle", "Bouclés"],
		["milong", "Mi-longs"], ["long", "Longs"], ["queue", "Queue de cheval"], ["chignon", "Chignon"],
		["tresses", "Tresses"], ["chauve", "Chauve"]],
	"barbe": [["sans", "Sans"], ["moustache", "Moustache", "barbe_moustache"], ["bouc", "Bouc", "barbe_bouc"],
		["bouc_moustache", "Bouc et moustache", "barbe_bouc_moustache"], ["pleine", "Barbe", "barbe_pleine"]],
	"chapeau": [["casquette", "Casquette", "chapeau_casquette"], ["envers", "À l'envers", "chapeau_envers"],
		["visiere", "Visière", "chapeau_visiere"], ["bob", "Bob", "chapeau_bob"], ["paille", "Chapeau de paille", "chapeau_paille"],
		["gavroche", "Gavroche", "chapeau_gavroche"], ["tuque", "Tuque", "chapeau_tuque"], ["sans", "Sans"]],
	"lunettes": [["sans", "Sans"], ["rondes", "Rondes", "lunettes_rondes"], ["carrees", "Carrées", "lunettes_carrees"],
		["soleil", "Soleil", "lunettes_soleil"]],
	"boucles": [["sans", "Sans"], ["perles", "Perles dorées", "boucles"]],
}

const SKIN := ["#fbd3b6", "#f2b48c", "#e39f74", "#c98459", "#a8663f", "#86492b", "#633420", "#452418"]
const HAIR := ["#6b3a1e", "#1f1a1c", "#3d2416", "#96562a", "#c98a3c", "#ecc56a", "#c2502a", "#a8a6a4", "#f1eee8",
	"#e0567f", "#3f7fd0", "#4a9d6b"]
const EYES := ["#2f8f83", "#3b78c2", "#5b3a20", "#8a6a2c", "#4f8a3a", "#6b7683"]
const CLOTH := ["#f0583a", "#f3ead6", "#fff6e3", "#24406e", "#ffffff", "#1f2227", "#8b9199", "#c62f3a",
	"#f59a23", "#f7cf3d", "#5fae48", "#1f6b47", "#35b5b0", "#4c9be8", "#7a55c7", "#f08bb4"]

## Couleurs : clé → [nom, couleurs offertes, couleur de départ]
const COLORS := {
	"peau": ["Teint", SKIN, "#f2b48c"], "iris": ["Couleur des yeux", EYES, "#2f8f83"],
	"cheveux": ["Couleur des cheveux et de la barbe", HAIR, "#6b3a1e"],
	"chapeau": ["Couleur", CLOTH, "#fff6e3"], "visiere": ["Garniture", CLOTH, "#24406e"],
	"monture": ["Monture", CLOTH, "#1f2227"],
	"polo": ["Polo", CLOTH, "#f0583a"], "bande": ["Bande", CLOTH, "#fff6e3"], "garniture": ["Col", CLOTH, "#fff6e3"],
	"pantalon": ["Pantalon", CLOTH, "#f3ead6"], "ceinture": ["Ceinture", CLOTH, "#24406e"],
	"souliers": ["Souliers", CLOTH, "#24406e"], "gant": ["Gant", CLOTH, "#ffffff"],
}

var styles := {} ## type → id
var colors := {} ## clé → "#rrggbb"

static var _meshes := {}


func _init() -> void:
	reset()


func reset() -> void:
	for k in STYLES:
		styles[k] = STYLES[k][0][0]
	for k in COLORS:
		colors[k] = COLORS[k][2]


func shuffle() -> void:
	for k in STYLES:
		styles[k] = STYLES[k].pick_random()[0]
	# Barbe, taches et bijoux plus rares : des personnages plus variés qu'en tirant tout au hasard
	for k in ["barbe", "taches", "boucles", "lunettes"]:
		if randf() < 0.45:
			styles[k] = "sans"
	colors.peau = SKIN.pick_random()
	colors.iris = EYES.pick_random()
	colors.cheveux = (HAIR.slice(0, 9) if randf() < 0.75 else HAIR).pick_random() # naturels le plus souvent
	# Une tenue qui se tient : une couleur vive, une couleur d'accent et des neutres
	var neutral := ["#ffffff", "#fff6e3", "#f3ead6", "#24406e", "#1f2227", "#8b9199"]
	var main: String = CLOTH.pick_random()
	var accent: String = CLOTH.filter(func(c: String) -> bool: return c != main).pick_random()
	colors.polo = main
	colors.bande = accent
	colors.garniture = [accent, "#ffffff"].pick_random()
	colors.pantalon = neutral.filter(func(c: String) -> bool: return c != main).pick_random()
	colors.ceinture = [accent, "#1f2227", "#24406e"].pick_random()
	colors.souliers = [accent, main, "#ffffff", "#24406e"].pick_random()
	colors.gant = ["#ffffff", "#ffffff", accent].pick_random()
	colors.chapeau = [main, accent, "#ffffff"].pick_random()
	colors.visiere = (accent if colors.chapeau != accent else main)
	colors.monture = ["#1f2227", accent].pick_random()


func load_saved(path := PATH) -> void:
	reset()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	# Une valeur inconnue (style retiré, fichier abîmé) garde celle de départ
	for k in STYLES:
		var id := str(cfg.get_value("styles", k, ""))
		if STYLES[k].any(func(s: Array) -> bool: return s[0] == id):
			styles[k] = id
	for k in COLORS:
		var c := str(cfg.get_value("couleurs", k, ""))
		if c in COLORS[k][1]:
			colors[k] = c


func save(path := PATH) -> void:
	var cfg := ConfigFile.new()
	for k in STYLES:
		cfg.set_value("styles", k, styles[k])
	for k in COLORS:
		cfg.set_value("couleurs", k, colors[k])
	cfg.save(path)


func _style_pieces(kind: String) -> Array:
	for s in STYLES[kind]:
		if s[0] == styles[kind]:
			return s.slice(2)
	return []


## Les pièces de tête à montrer (noms dans pieces.glb).
func pieces() -> Array[String]:
	var hat: String = styles.chapeau
	var hair: String = styles.coiffure
	# La tête d'origine porte l'ombre peinte de sa casquette et de ses cheveux ; les autres ont une tête sans cette ombre
	var out: Array[String] = ["tete" if hat == "casquette" and hair == "classique" else "tete_nue"]
	for k in ["expression", "taches", "barbe", "chapeau", "lunettes", "boucles"]:
		out.append_array(_style_pieces(k))
	if hair != "chauve":
		out.append("cheveux_" + hair + ("" if hat == "sans" else "_bas"))
		if hat == "visiere": # ouverte sur le dessus
			out.append("cheveux_dessus")
	return out


func color_of(cell: String) -> Color:
	match cell:
		"blanc", "dents":
			return Color.WHITE
		"noir":
			return Color("#1d1a1f")
		"bouche":
			return Color("#7a2b2b")
		"metal", "bijou":
			return Color("#f2c14e")
		"semelle":
			return Color("#fbfbf7")
		"verre":
			return Color("#20262e")
		"levre":
			return Color(colors.peau).lerp(Color("#c23b4a"), 0.55)
		"taches":
			return Color(colors.peau).darkened(0.28)
		"sourcils", "barbe":
			return Color(colors.cheveux)
		"paupiere": # le trait qui cerne l'œil reste foncé, même avec des cheveux pâles
			var c := Color(colors.cheveux)
			return c if c.get_luminance() < 0.32 else c.darkened(0.6)
		"mat":
			return Color(colors.visiere)
		"fanion": # couleur du polo, sauf s'il disparaissait sur la casquette
			return Color(colors.polo if colors.polo != colors.chapeau else colors.visiere)
	return Color(colors[cell])


func palette_texture() -> ImageTexture:
	var img := Image.create(8, 4, false, Image.FORMAT_RGB8)
	for i in PALETTE.size():
		img.set_pixel(i % 8, i / 8, color_of(PALETTE[i]))
	return ImageTexture.create_from_image(img)


## Maillage d'une pièce (repère du modèle au repos), chargé une seule fois.
static func mesh(piece: String) -> Mesh:
	if _meshes.is_empty():
		var src: Node = (load("res://assets/golfeur/pieces.glb") as PackedScene).instantiate()
		for mi in src.find_children("*", "MeshInstance3D", true, false):
			_meshes[str(mi.name)] = (mi as MeshInstance3D).mesh
		src.free()
	return _meshes.get(piece)
