shader_type spatial;
// Objets du départ (game/world/tee_props.gd) : couleur et occlusion (alpha) peintes par sommet dans
// Blender, même soleil et même ciel que le sol et les arbres. Aucune texture à charger.
render_mode unshaded, shadows_disabled;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D baked_light : filter_linear_mipmap, repeat_disable; // R : part du soleil (ombre des arbres)
uniform vec2 baked_origin;
uniform vec2 baked_size = vec2(1.0);
uniform bool use_baked = false;

varying vec3 w_n;
varying vec3 w_p;
varying float sunlit;

void vertex() {
	w_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	w_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sunlit = use_baked ? textureLod(baked_light, (w_p.xz - baked_origin) / baked_size, 0.0).r : 1.0;
	sunlit = max(sunlit, UV.x);
}

void fragment() {
	vec3 n = normalize(w_n);
	float ao = COLOR.a;
	float d = dot(n, SUN_DIR);
	// Terminateur un peu enveloppant : volumes ronds et doux, comme peints
	float ndl = smoothstep(-0.15, 0.95, d);
	vec3 ciel = sky_light(n) * vec3(0.80, 0.86, 1.02) * ao;
	vec3 light = ciel + SUN_COL * ndl * 1.25 * mix(SHADOW_FLOOR * 3.0, 1.0, sunlit) * mix(0.6, 1.0, ao);
	// Liseré clair sur les bords vus de biais, du côté du ciel
	float bord = pow(1.0 - clamp(dot(n, normalize(CAMERA_POSITION_WORLD - w_p)), 0.0, 1.0), 3.0);
	light += vec3(0.30, 0.34, 0.38) * bord * max(n.y * 0.6 + 0.4, 0.0) * ao;
	ALBEDO = COLOR.rgb * light;
}
