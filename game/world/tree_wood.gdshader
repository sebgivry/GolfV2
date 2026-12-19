shader_type spatial;
// Bois des arbres (game/world/tree_models.gd) : tronc et branches allégés d'un vrai modèle, avec son
// écorce. Sous la couronne, le bois est surtout à l'ombre ; le pied, dans l'herbe, encore plus.
render_mode unshaded, cull_disabled, shadows_disabled;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float height = 15.0;
uniform float crown_base = 5.0;
uniform float lod0 = 120.0;
uniform float lod1 = 140.0;

varying vec3 w_n;
varying float lod_f;
varying float y_m;
varying vec3 tint;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 wc = foot + vec3(0.0, length(MODEL_MATRIX[1].xyz) * height * 0.6, 0.0);
	lod_f = smoothstep(lod0, lod1, distance(wc, CAMERA_POSITION_WORLD));
	y_m = VERTEX.y;
	if (lod_f >= 1.0) {
		VERTEX = vec3(0.0, -1.0e6, 0.0);
	}
	w_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	tint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	if (lod_f > 0.0 && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) < lod_f) {
		discard;
	}
	vec3 n = normalize(w_n);
	vec3 alb = texture(bark, UV).rgb * mix(vec3(1.0), tint, 0.3);
	float ndl = max(dot(n, SUN_DIR), 0.0);
	float under = smoothstep(crown_base * 0.7, crown_base * 1.1, y_m);
	float foot = smoothstep(0.0, 1.0, y_m);
	vec3 light = sky_light(n) * mix(0.55, 0.95, foot) * mix(1.0, 0.7, under) + SUN_COL * ndl * mix(0.9, 0.25, under);
	ALBEDO = alb * light;
}
