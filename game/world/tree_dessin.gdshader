shader_type spatial;
// Arbres du style dessin, de près et à moyenne distance (game/world/forest.gd) : volumes pleins modelés et peints par sommet dans
// Blender (tools/blender/arbres.py), occlusion dans l'alpha. Une seule petite image par modèle (tools/blender/grains.py) pour le grain des feuilles et l'écorce, aucune transparence : chaque
// pixel n'est dessiné qu'une fois. Même soleil et même ciel que le sol et les objets du départ.
// UV.x : 1 = feuillage, 2 = petite feuille détachée, 0 = bois ; UV.y : hauteur 0..1. INSTANCE_CUSTOM : teinte.
// CUSTOM0 à 2 : où va chaque sommet (écart, normale, couleur, occlusion) dans le maillage suivant. Avant la
// bascule, l'arbre glisse vers cette forme : le changement de maillage ne se voit pas.
// Deux faces (cull_disabled) : les petites feuilles n'ont qu'un côté dans le maillage, la lumière vient du sommet.
render_mode unshaded, shadows_disabled, cull_disabled;

#include "res://game/world/look.gdshaderinc"
#include "res://game/world/degage.gdshaderinc"

uniform float lod0 = 0.0; // distances entre lesquelles ce maillage est montré (puis tree_dessin_loin.gdshader)
uniform float lod1 = 70.0;
// Éclat à atteindre en fin de glissement (mesuré par tools/rendu/lod_seul.gd) : les sapins glissés vers le
// maillage suivant sont plus sombres que ce maillage (aiguilles repliées les unes sur les autres) ; sans ce
// rattrapage, ils s'éclaircissaient d'un coup de 20 % à la bascule (survol du trou 6, 21 déc.).
uniform float eclat = 1.0;
// Maillage moyen suivi d'images (game/world/tree_image.gdshader) : plus de glissement vers le maillage lointain,
// l'image est prise de ce maillage même (tools/rendu/imposteurs.gd).
uniform bool vers_image = false;
// Un seul maillage à toutes les distances (23 déc.) : CUSTOM0 = centre du bouquet (x, y, z) et 1 (sinon 0). La
// normale de chaque pixel est celle d'une boule parfaite : ombrage lisse, sans facettes.
uniform bool boules = false;
uniform float grain_max = 1.0; // force du grain des feuilles (de près)
// Avec les grappes de feuilles (tree_cartes) : les boules rentrent vers leur centre, les grappes font le contour
uniform float retrait = 1.0;
// Sapins (24 déc.) : étages ombrés comme un sapin dessiné, sombres près du tronc, clairs au bout des branches
uniform bool sapin = false;
// Précalcul des images (tools/rendu/imposteurs.gd) : 0 = jeu ; 1 = couleur sans lumière ; 2 = normale ; 3 = occlusion.
uniform int sortie = 0;
uniform float height = 10.0;
uniform vec3 crown_c;
uniform vec3 crown_r = vec3(3.0);

uniform sampler2D feuilles : filter_linear_mipmap_anisotropic, repeat_enable; // R feuillage, V écorce, B seconde teinte de l'écorce
uniform vec3 teinte2 = vec3(0.10, 0.16, 0.035); // mousse ou lichen ; marques noires du bouleau
uniform float pied = 1.0; // 1 : la seconde teinte reste vers le pied (mousse), 0 : sur tout le tronc

varying vec3 w_n;
varying vec4 w_b; // centre du bouquet (monde), poids de la normale de boule
varying vec3 w_cc; // centre de la couronne (monde)
varying float leaf;
varying vec3 w_p;
varying vec3 tint;
varying float haut; // m au-dessus du pied
varying float grain; // le grain des feuilles s'adoucit au loin
varying float glisse; // avancement du glissement vers le maillage suivant (0..1)
varying vec3 l_p; // position dans le modèle

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 cc = (MODEL_MATRIX * vec4(crown_c, 1.0)).xyz;
	float dist = distance(foot, CAMERA_POSITION_WORLD);
	leaf = min(UV.x, 1.0);
	glisse = 0.0;
	// Petites feuilles détachées (UV.x = 2) : plus du tout dessinées depuis le 21 déc. Elles sortaient de la
	// couronne entre 40 et 20 m (« des choses qui apparaissent dans l'arbre quand on s'approche ») et
	// coûtaient des triangles et des pixels ; le bord du feuillage reste découpé par les bouquets.
	if (dist < lod0 || dist >= lod1 || UV.x > 1.5) {
		VERTEX = vec3(0.0, -1.0e6, 0.0);
	} else {
		// Glissement vers le maillage suivant, sur le dernier quart de la distance
		float m = vers_image ? 0.0 : smoothstep(lod1 * 0.76, lod1 * 0.985, dist);
		glisse = m;
		// Petites feuilles détachées : elles rentrent dans le bouquet entre 20 et 40 m. Plus loin, elles ne font
		// qu'un ou deux pixels à l'écran et clignotaient au téléphone (vues en survol : « des feuilles qui
		// apparaissent et disparaissent »). Leur cible (CUSTOM0) est déjà le cœur du bouquet.
		float mv = max(m, step(1.5, UV.x) * smoothstep(20.0, 40.0, dist));
		VERTEX += CUSTOM0.xyz * mv;
		NORMAL = mix(NORMAL, CUSTOM1.xyz, mv);
		COLOR = mix(COLOR, vec4(CUSTOM2.rgb, CUSTOM0.w), mv);
		// Caméra dans la couronne : le feuillage se replie au lieu de remplir l'écran
		vec3 rw = crown_r * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		float k = smoothstep(0.95, 1.25, length((CAMERA_POSITION_WORLD - cc) / rw));
		k *= degage_k(CAMERA_POSITION_WORLD, cc, rw);
		VERTEX = mix(VERTEX, crown_c + (VERTEX - crown_c) * k, leaf);
		// Vent : la cime ondule doucement
		float ph = foot.x * 0.13 + foot.z * 0.07;
		VERTEX.xz += vec2(sin(TIME * 1.1 + ph), cos(TIME * 0.9 + ph * 1.3)) * 0.006 * height * UV.y * UV.y;
		VERTEX.y += sin(TIME * 1.7 + ph + VERTEX.x * 1.3 + VERTEX.z) * 0.002 * height * leaf;
		// Les petites feuilles frémissent
		VERTEX += NORMAL * sin(TIME * 4.3 + VERTEX.x * 9.0 + VERTEX.y * 7.0 + ph) * 0.0045 * height * step(1.5, UV.x) * (1.0 - m);
	}
	if (boules && CUSTOM0.w > 0.5 && retrait < 1.0) {
		VERTEX = CUSTOM0.xyz + (VERTEX - CUSTOM0.xyz) * retrait;
	}
	w_b = vec4(0.0);
	w_cc = (MODEL_MATRIX * vec4(crown_c, 1.0)).xyz;
	if (boules && CUSTOM0.w > 0.5) {
		w_b = vec4((MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz, 1.0);
	}
	l_p = VERTEX;
	w_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	w_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	haut = w_p.y - foot.y;
	tint = mix(vec3(1.0), INSTANCE_CUSTOM.rgb, leaf);
	// Le grain des feuilles s'efface doucement avec la distance (sous le pixel, il scintillait en bougeant)
	grain = grain_max * mix(1.0, 0.0, smoothstep(30.0, 120.0, dist));
}

void fragment() {
	vec3 n = normalize(w_n);
	if (w_b.w > 0.5) {
		// Comme arbres.py : direction depuis le centre du bouquet, mêlée à celle depuis le centre de la couronne
		vec3 nb = normalize(normalize(w_p - w_b.xyz) * 0.68 + normalize(w_p - w_cc) * 0.45);
		n = normalize(mix(n, nb, 0.85));
	}
	vec3 im = texture(feuilles, UV2).rgb;
	float t = im.r - 0.5;
	float g = 1.0 + t * grain;
	// Écorce : crevasses sombres et chaudes, crêtes claires, puis mousse, lichen ou marques
	vec3 ecorce = COLOR.rgb * mix(vec3(0.16, 0.11, 0.09), vec3(1.75, 1.72, 1.66), im.g);
	ecorce = mix(ecorce, teinte2 * (0.5 + im.g), im.b * mix(0.95, 0.85 * (1.0 - smoothstep(0.3, 2.6, haut)), pied));
	// Feuilles plus ou moins tournées vers le soleil : taches de lumière franches du côté éclairé
	vec3 nf = normalize(n + SUN_DIR * t * 1.5 * leaf * grain);
	vec3 alb = mix(ecorce, COLOR.rgb * tint * g, leaf);
	if (sapin) {
		// Rayon relatif dans le cône (0 au tronc, 1 au bout des branches) : chaque étage passe de l'ombre du cœur
		// au vert clair des pointes, et la cime est un peu plus claire que le bas
		float bas = crown_c.y - crown_r.y;
		float hr = clamp((l_p.y - bas) / max(height - bas, 0.1), 0.0, 1.0);
		float rc = max(max(crown_r.x, crown_r.z) * (1.0 - hr), 0.15);
		float rad = length(l_p.xz - crown_c.xz) / rc;
		float pointe = smoothstep(0.30, 1.0, rad);
		alb *= mix(1.0, mix(0.50, 1.28, pointe) * mix(0.94, 1.10, hr), leaf);
		alb = mix(alb, alb * vec3(1.06, 1.10, 0.86), leaf * pointe * 0.6); // pointes plus jaunes (jeunes pousses)
	}
	// (2 janv.) Bois à l'ombre de sa couronne : les troncs clairs (bouleaux, trembles) brillaient comme des
	// poteaux blancs sous les arbres. Le bois s'assombrit dans la couronne, un peu sous elle, et au pied dans
	// l'herbe ; le côté au soleil garde un peu plus d'éclat. Quelques opérations, aucune lecture en plus.
	if (!sapin) {
		float base_c = crown_c.y - crown_r.y;
		float dans = smoothstep(base_c - 0.6, base_c + 0.8, l_p.y);
		float pied_herbe = smoothstep(0.0, 0.9, haut);
		float soleil = max(dot(n, SUN_DIR), 0.0);
		float bois_l = mix(0.80, 0.58, dans) * mix(0.78, 1.0, pied_herbe) * mix(0.92, 1.08, soleil * (1.0 - dans));
		alb *= mix(bois_l, 1.0, leaf);
	}
	// Sous les grappes de feuilles, le cœur des bouquets est l'ombre du feuillage : plus sombre
	alb *= mix(1.0, mix(1.0, 0.55, leaf), step(retrait, 0.999));
	ALBEDO = alb * foliage_light(nf, normalize(CAMERA_POSITION_WORLD - w_p), COLOR.a) * mix(1.0, eclat, glisse);
	if (sortie > 0) {
		// Valeurs écrites telles quelles dans l'image (la sortie de l'écran les encode en sRGB : on l'annule)
		vec3 v = sortie == 1 ? alb : (sortie == 2 ? nf * 0.5 + 0.5 : vec3(COLOR.a, leaf, 0.0));
		ALBEDO = sortie == 1 ? v : mix(v / 12.92, pow((v + 0.055) / 1.055, vec3(2.4)), step(0.04045, v));
	}
}
