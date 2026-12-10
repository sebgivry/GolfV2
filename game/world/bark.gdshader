shader_type spatial;
// Troncs et branches : écorce (couleur par sommet, sRGB), stries verticales, même lumière que le reste.
// UV.y : hauteur le long du tronc (m), pour les stries et le pied plus sombre.
render_mode unshaded, shadows_disabled;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;

varying vec3 wnrm;

void vertex() {
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wnrm);
	float grain = texture(detail, vec2(UV.x * 0.5, UV.y * 0.12)).g;
	vec3 alb = srgb(COLOR.rgb) * (0.75 + 0.5 * grain);
	float ndl = max(dot(n, SUN_DIR), 0.0);
	// Sous la couronne, le tronc est surtout à l'ombre ; le pied, dans l'herbe, encore plus
	float foot = smoothstep(0.0, 1.2, UV.y);
	vec3 light = sky_light(n) * mix(0.55, 0.9, foot) + SUN_COL * ndl * COLOR.a;
	ALBEDO = alb * light;
}
