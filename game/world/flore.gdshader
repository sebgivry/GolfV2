shader_type spatial;
// Petite flore du style dessin (game/world/flore.gd). Couleur peinte par sommet, occlusion dans l'alpha, aucune
// texture de feuille ni transparence. UV.x = 1 : herbe (sa couleur multiplie celle du sol, elle s'y fond) ;
// UV.y : souplesse au vent. INSTANCE_CUSTOM : distance d'effacement (m), part de couleur d'allée, teinte.
// Au loin, chaque plante rapetisse jusqu'à disparaître : jamais d'apparition brusque.
render_mode unshaded, shadows_disabled, cull_disabled;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D baked_light : filter_linear_mipmap, repeat_disable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec2 baked_origin;
uniform vec2 baked_size = vec2(1.0);
uniform bool use_baked = false;
uniform vec3 balle = vec3(0.0, -1000.0, 0.0);
uniform float portee = 1.0; // Haute : fleurs et touffes visibles plus loin

varying vec3 col;

void vertex() {
	vec3 pied = MODEL_MATRIX[3].xyz;
	float dist = distance(pied, CAMERA_POSITION_WORLD);
	float k = 1.0 - smoothstep(INSTANCE_CUSTOM.x * portee * 0.72, INSTANCE_CUSTOM.x * portee, dist);
	k *= smoothstep(0.25, 0.9, distance(pied.xz, balle.xz));
	k *= smoothstep(0.7, 1.4, dist);
	if (k < 0.02) {
		VERTEX = vec3(0.0, -1.0e6, 0.0);
	} else {
		VERTEX *= k;
		float ph = pied.x * 0.35 + pied.z * 0.22;
		float rafale = 0.6 + 0.4 * sin(TIME * 0.5 + pied.x * 0.05);
		VERTEX.xz += vec2(sin(TIME * 2.1 + ph), cos(TIME * 1.7 + ph * 1.4)) * 0.16 * UV.y * rafale * k;
	}
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	float sunlit = use_baked ? textureLod(baked_light, (pied.xz - baked_origin) / baked_size, 0.0).r : 1.0;
	// Couleur du sol à cet endroit (mêmes taches que terrain.gdshader)
	float big = textureLod(detail, pied.xz / 41.0, 0.0).a;
	vec3 sol = mix(srgb(ROUGH) * 0.80, srgb(FAIRWAY_LIGHT), INSTANCE_CUSTOM.y) * vec3(0.95, 1.0, 0.92);
	sol *= 1.0 + (big - 0.5) * 0.55;
	vec3 base = mix(COLOR.rgb, COLOR.rgb * 2.0 * sol, UV.x) * INSTANCE_CUSTOM.z;
	// L'herbe prend la lumière du sol ; les autres, celle de leur forme
	vec3 nl = normalize(mix(n, vec3(0.0, 1.0, 0.0), UV.x));
	float ndl = mix(smoothstep(-0.15, 0.95, dot(nl, SUN_DIR)) * 1.25, SUN_DIR.y * 1.9, UV.x);
	float ao = mix(COLOR.a, 1.0, UV.x);
	vec3 light = sky_light(nl) * vec3(0.72, 0.78, 0.94) * ao + SUN_COL * ndl * mix(SHADOW_FLOOR * 2.0, 1.0, sunlit) * mix(0.6, 1.0, ao);
	col = base * light;
}

void fragment() {
	ALBEDO = col;
}
