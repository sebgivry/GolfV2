shader_type spatial;
// Arbres du style dessin, de loin : versions très légères (une centaine de triangles), tous les arbres d'une
// zone fondus en un seul maillage (un seul appel de dessin), éclairées par sommet.
// UV : teinte (négative pour le bois), distance de bascule ; UV2 : place dans l'image des feuilles ;
// CUSTOM0 : pied de l'arbre.
render_mode unshaded, shadows_disabled, cull_disabled;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D feuilles : filter_linear_mipmap, repeat_enable; // grain du feuillage (gris)

varying vec3 col;
varying float leaf;

void vertex() {
	if (distance(CUSTOM0.xyz, CAMERA_POSITION_WORLD) < UV.y) {
		VERTEX = vec3(0.0, -1.0e6, 0.0);
	}
	leaf = step(0.0, UV.x);
	col = COLOR.rgb * abs(UV.x) * foliage_light(normalize(NORMAL), normalize(CAMERA_POSITION_WORLD - VERTEX), COLOR.a);
}

void fragment() {
	ALBEDO = col * mix(1.0, 1.0 + 0.85 * (texture(feuilles, UV2).r - 0.5), leaf);
}
