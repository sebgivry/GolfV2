shader_type spatial;
// Volume plein des couronnes (forest.gd) : il donne à l'arbre la même forme de tous les côtés, les
// bouquets (foliage.gdshader) posés dessus font le contour feuillu. Feuillage sombre et tacheté, même
// lumière que les bouquets. COLOR.rgb : teinte, COLOR.a : ombre (plus sombre dessous).
render_mode unshaded, shadows_disabled;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 an = abs(n);
	// Taches de feuillage projetées sur les trois axes
	float m = texture(detail, wpos.zy / 1.1).g * an.x + texture(detail, wpos.xz / 1.1).g * an.y
		+ texture(detail, wpos.xy / 1.1).g * an.z;
	vec3 alb = srgb(vec3(0.20, 0.33, 0.11)) * COLOR.rgb * (0.65 + 0.7 * m);
	float wrap = clamp(dot(n, SUN_DIR) * 0.65 + 0.35, 0.0, 1.0);
	float ao = COLOR.a;
	vec3 light = mix(vec3(0.22, 0.25, 0.20), vec3(0.50, 0.56, 0.66), n.y * 0.5 + 0.5) * ao
		+ SUN_COL * wrap * wrap * 0.95 * mix(0.55, 1.0, ao);
	ALBEDO = alb * light;
}
