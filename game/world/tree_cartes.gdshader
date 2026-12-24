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
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	float a = UV2.y;
	vec2 k = (UV - 0.5) * vec2(1.0, -1.0);
	k = vec2(k.x * cos(a) - k.y * sin(a), k.x * sin(a) + k.y * cos(a));
	vec3 foot = MODEL_MATRIX[3].xyz;
	// Vent : la cime ondule doucement, comme le maillage plein
	float ph = foot.x * 0.13 + foot.z * 0.07;
	float hy = clamp((wc.y - foot.y) / max(height * sc, 0.1), 0.0, 1.5);
	vec3 vent = vec3(sin(TIME * 1.1 + ph), 0.0, cos(TIME * 0.9 + ph * 1.3)) * 0.006 * height * sc * hy * hy;
	vec3 w = wc + vent + (right * k.x + up * k.y) * UV2.x * sc;
	w_p = w;
	w_b = (MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz + vent;
	w_cc = (MODEL_MATRIX * vec4(crown_c, 1.0)).xyz;
	tint = INSTANCE_CUSTOM.rgb;
	sorte = CUSTOM0.w;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec4 g = texture(grappe, vec2((UV.x + step(0.5, sorte)) * 0.5, UV.y));
	vec3 n = normalize(normalize(w_p - w_b) * 0.68 + normalize(w_p - w_cc) * 0.45);
	vec3 v = normalize(CAMERA_POSITION_WORLD - w_p);
	ALBEDO = COLOR.rgb * tint * g.r * eclat * foliage_light(n, v, COLOR.a);
	ALPHA = g.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(grappe, 0)) * vec2(0.5, 1.0);
}
