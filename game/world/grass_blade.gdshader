shader_type spatial;
// Brin d'herbe autour de la balle : foncé au pied, clair à la pointe, éclairé comme le sol (même
// soleil, même ciel), qui ondule un peu au vent. COLOR : teinte du brin (rgb) et phase du vent (a).
render_mode unshaded, cull_disabled, shadows_disabled;

#include "res://game/world/look.gdshaderinc"

uniform vec3 base_col = vec3(0.30, 0.48, 0.18);

varying float tip;
varying vec3 tint;

void vertex() {
	tip = UV.y;
	tint = COLOR.rgb;
	float ph = COLOR.a * 6.2832;
	VERTEX.x += sin(TIME * 1.7 + ph) * 0.006 * UV.y * UV.y;
	VERTEX.z += cos(TIME * 1.3 + ph) * 0.004 * UV.y * UV.y;
}

void fragment() {
	// Pied de la couleur du sol, pointe plus claire et plus jaune (le soleil passe à travers le brin) :
	// sans ça, les brins se découpent en noir sur le sol
	vec3 tip_col = base_col * vec3(1.3, 1.2, 1.1) + vec3(0.02, 0.02, 0.0);
	vec3 c = srgb(mix(base_col * 0.9, tip_col, tip)) * tint;
	vec3 sun_sky = sky_light(vec3(0.0, 1.0, 0.0)) * 0.82 + SUN_COL * 0.5 * 1.22;
	ALBEDO = c * sun_sky;
}
