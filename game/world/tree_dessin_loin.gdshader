shader_type spatial;
// Arbres du style dessin, de loin : versions très légères (une centaine de triangles), tous les arbres d'une
// zone fondus en un seul maillage (un seul appel de dessin), éclairées par sommet.
// UV : teinte (négative pour le bois, + 10 pour les conifères : aiguilles), distance de bascule ; UV2 : place dans l'image des feuilles ;
// CUSTOM0 : pied de l'arbre.
render_mode unshaded, shadows_disabled, cull_disabled;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D feuilles : filter_linear_mipmap, repeat_enable; // R feuilles, V aiguilles

varying vec3 col;
varying float leaf;
varying float conif;

void vertex() {
	if (distance(CUSTOM0.xyz, CAMERA_POSITION_WORLD) < UV.y) {
		VERTEX = vec3(0.0, -1.0e6, 0.0);
	}
	leaf = step(0.0, UV.x);
	conif = step(5.0, UV.x);
	col = COLOR.rgb * (abs(UV.x) - 10.0 * conif) * foliage_light(normalize(NORMAL), normalize(CAMERA_POSITION_WORLD - VERTEX), COLOR.a);
}

void fragment() {
	vec2 im = texture(feuilles, UV2).rg;
	ALBEDO = col * mix(1.0, 1.0 + 0.85 * (mix(im.r, im.g, conif) - 0.5), leaf);
}
