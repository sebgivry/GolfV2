shader_type spatial;
// Feuillage des arbres du style dessin (24 déc.) : des grappes de feuilles dessinées (tools/rendu/grappe_feuilles.py)
// posées en couronne sur chaque bouquet du maillage plein (tree_dessin.gdshader), toujours de face pour la caméra.
// La découpe des feuilles donne la définition du contour ; la normale de chaque pixel est celle de la boule du
// bouquet (mêlée à celle de la couronne) : volume doux, même lumière que le reste de l'arbre. Le même rendu à
// toutes les distances, sans bascule.
// Sommets : VERTEX = centre de la grappe ; UV = coin (0..1) ; UV2 = (côté, rotation) ; CUSTOM0 = centre du bouquet
// (x, y, z) et grappe (0 feuilles allongées, 1 rondes) ; COLOR = couleur du bouquet, occlusion (a).
// INSTANCE_CUSTOM : teinte de l'arbre.
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled;

#include "res://game/world/look.gdshaderinc"
#include "res://game/world/degage.gdshaderinc"

uniform vec3 crown_r = vec3(3.0);

uniform sampler2D grappe : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 crown_c;
uniform float height = 10.0;
uniform float eclat = 1.6; // la grappe est dessinée en gris moyen : on la ramène à la couleur du bouquet

varying vec3 w_p;
varying vec3 w_b;
varying vec3 w_cc;
varying vec3 tint;
varying float sorte;

void vertex() {
	vec3 wc = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sc = length(MODEL_MATRIX[0].xyz);
	// Tournée vers la POSITION de la caméra (et non vers son plan de vue) : quand on fait pivoter la caméra sur
	// place (alignement), les grappes ne bougent pas et leur ordre de superposition non plus (sinon des
	// feuilles passent devant / derrière d'une image à l'autre : scintillement).
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 vers = normalize(cam - wc);
	vec3 right = cross(vec3(0.0, 1.0, 0.0), vers);
	right = length(right) > 0.05 ? normalize(right) : INV_VIEW_MATRIX[0].xyz;
	vec3 up = cross(vers, right);
	float a = UV2.y;
	vec2 k = (UV - 0.5) * vec2(1.0, -1.0);
	k = vec2(k.x * cos(a) - k.y * sin(a), k.x * sin(a) + k.y * cos(a));
	vec3 foot = MODEL_MATRIX[3].xyz;
	// Vent : la cime ondule doucement, comme le maillage plein
	float ph = foot.x * 0.13 + foot.z * 0.07;
	float hy = clamp((wc.y - foot.y) / max(height * sc, 0.1), 0.0, 1.5);
	vec3 vent = vec3(sin(TIME * 1.1 + ph), 0.0, cos(TIME * 0.9 + ph * 1.3)) * 0.006 * height * sc * hy * hy;
	// Les grappes se replient avec le cœur plein (tree_dessin) : caméra dans la couronne, ou couronne devant la balle
	vec3 cc = (MODEL_MATRIX * vec4(crown_c, 1.0)).xyz;
	vec3 rw = crown_r * vec3(sc, length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	float ouvert = smoothstep(0.95, 1.25, length((cam - cc) / rw)) * degage_k(cam, cc, rw);
	wc = mix(cc, wc, ouvert);
	vec3 w = wc + vent + (right * k.x + up * k.y) * UV2.x * sc * ouvert;
	w_p = w;
	w_b = (MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz + vent;
	w_cc = (MODEL_MATRIX * vec4(crown_c, 1.0)).xyz;
	tint = INSTANCE_CUSTOM.rgb;
	sorte = CUSTOM0.w;
	// Grappe avancée vers la caméra (taille à l'écran inchangée) : elle ne traverse plus le cœur plein et reste
	// nettement devant lui, même au loin où la précision de profondeur du téléphone ne suffit plus (scintillement).
	float pres = length(wc + vent - cam);
	float s = clamp((pres - 0.75 * UV2.x * sc) / max(pres, 0.01), 0.35, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(cam + (w - cam) * s, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec4 g = texture(grappe, vec2((UV.x + step(0.5, sorte)) * 0.5, UV.y));
	vec3 n = normalize(normalize(w_p - w_b) * 0.68 + normalize(w_p - w_cc) * 0.45);
	vec3 v = normalize(CAMERA_POSITION_WORLD - w_p);
	ALBEDO = COLOR.rgb * tint * g.r * eclat * foliage_light(n, v, COLOR.a);
	// Couverture gardée au loin : les petites mipmaps moyennent la découpe et feraient s'ouvrir des trous qui
	// clignotent d'une image à l'autre ; on remonte l'alpha selon le niveau de mipmap (grappe plus pleine au loin).
	vec2 tx = UV * vec2(textureSize(grappe, 0)) * vec2(0.5, 1.0);
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(tx), dFdx(tx)), dot(dFdy(tx), dFdy(tx)))));
	ALPHA = g.a * (1.0 + mip * 0.3);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(grappe, 0)) * vec2(0.5, 1.0);
}
