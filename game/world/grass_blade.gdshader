shader_type spatial;
// Brin d'herbe autour de la balle : foncé au pied, clair à la pointe, éclairé comme le sol (même
// soleil, même ciel), qui ondule un peu au vent. COLOR : couleur du brin en sRGB (rgb, palette du sol) et phase du vent (a).
render_mode unshaded, cull_disabled, shadows_disabled;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D shade_tex : filter_linear_mipmap, repeat_disable; // R soleil, V occlusion
uniform vec2 shade_origin;
uniform vec2 shade_size = vec2(0.0);

varying float tip;
varying vec2 wxz;
varying vec3 tint;

void vertex() {
	tip = UV.y;
	wxz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	tint = COLOR.rgb;
	float ph = COLOR.a * 6.2832;
	VERTEX.x += sin(TIME * 1.7 + ph) * 0.006 * UV.y * UV.y;
	VERTEX.z += cos(TIME * 1.3 + ph) * 0.004 * UV.y * UV.y;
}

void fragment() {
	// Pied de la couleur du sol (un peu plus sombre : l'ombre des autres brins), pointe plus claire et
	// plus jaune (le soleil passe à travers le brin) : sans ça, les brins se découpent en noir sur le sol
	vec3 base_col = tint;
	vec3 tip_col = base_col * vec3(1.3, 1.22, 1.05) + vec3(0.02, 0.02, 0.0);
	vec3 c = srgb(mix(base_col * 0.85, tip_col, tip));
	// Même lumière que le sol plat (terrain.gdshader), avec l'ombre des arbres de la carte « ombre »
	vec2 sh = vec2(1.0);
	vec2 suv = (wxz - shade_origin) / max(shade_size, vec2(0.001));
	if (shade_size.x > 0.0 && suv.x > 0.0 && suv.y > 0.0 && suv.x < 1.0 && suv.y < 1.0) {
		sh = textureLod(shade_tex, suv, 0.0).rg;
	}
	float sunlit = clamp((sh.r - 0.46) / 0.54, 0.0, 1.0);
	vec3 sun_sky = sky_light(vec3(0.0, 1.0, 0.0)) * mix(0.8, 1.0, sh.g) * 0.92 + SUN_COL * SUN_DIR.y * 1.4 * mix(SHADOW_FLOOR, 1.0, sunlit);
	ALBEDO = c * sun_sky;
}
