shader_type spatial;
// Petites bêtes du style dessin (game/world/flore.gd) : canards qui nagent en rond, papillons sur les fleurs,
// oiseaux qui tournent dans le ciel. Tout le mouvement est calculé ici, rien à mettre à jour dans le jeu.
// UV.x : côté de l'aile (-1 ou 1), UV.y : distance au corps. INSTANCE_CUSTOM : distance d'effacement, hasard, teinte.
render_mode unshaded, shadows_disabled, cull_disabled;

#include "res://game/world/look.gdshaderinc"

uniform int genre = 0; // 0 canard, 1 papillon, 2 oiseau

varying vec3 col;

vec3 tourner(vec3 v, float a) {
	return vec3(v.x * cos(a) + v.z * sin(a), v.y, -v.x * sin(a) + v.z * cos(a));
}

void vertex() {
	vec3 pied = MODEL_MATRIX[3].xyz;
	float ech = length(MODEL_MATRIX[0].xyz);
	float ph = fract(pied.x * 0.731 + pied.z * 0.417) * 6.2832;
	vec3 v = VERTEX * ech;
	vec3 n = NORMAL;
	vec3 pos = pied;
	float cap;
	if (genre == 0) {
		float a = TIME * 0.16 + ph;
		float r = 1.1 + 0.5 * sin(ph * 3.0);
		pos += vec3(cos(a) * r, 0.012 * sin(TIME * 2.0 + ph), -sin(a) * r);
		cap = a;
		v.y += 0.018 * sin(TIME * 2.6 + ph) * v.z;
	} else if (genre == 1) {
		float t = TIME * 0.55 + ph;
		vec3 d = vec3(cos(t) * 0.75 + 0.35 * sin(t * 2.7), 0.48 + 0.18 * sin(t * 3.1) + 0.05 * sin(TIME * 9.0 + ph), sin(t * 1.3) * 0.75);
		vec3 dd = vec3(-sin(t) * 0.75 + 0.945 * cos(t * 2.7), 0.0, cos(t * 1.3) * 0.975);
		pos += d;
		cap = atan(-dd.x, -dd.z);
		float bat = 0.25 + 1.0 * abs(sin(TIME * 11.0 + ph));
		v = vec3(UV.x * UV.y * ech * cos(bat) + v.x * step(abs(UV.x), 0.1), v.y + abs(UV.x) * UV.y * ech * sin(bat), v.z);
	} else {
		float s = INSTANCE_CUSTOM.y;
		float a = TIME * (0.10 + 0.05 * s) + ph;
		float r = 26.0 + 30.0 * s;
		pos += vec3(cos(a) * r, 34.0 + 16.0 * s + 2.5 * sin(TIME * 0.3 + ph), -sin(a) * r);
		cap = a;
		// Quelques battements, puis il plane
		float bat = sin(TIME * 7.5 + ph) * smoothstep(-0.1, 0.5, sin(TIME * 0.7 + ph * 2.0)) * 0.55 + 0.12;
		v.y += abs(UV.x) * UV.y * ech * sin(bat);
	}
	float k = 1.0 - smoothstep(INSTANCE_CUSTOM.x * 0.8, INSTANCE_CUSTOM.x, distance(pied, CAMERA_POSITION_WORLD));
	vec3 w = pos + tourner(v, cap) * k;
	n = normalize(tourner(n, cap));
	if (genre != 0) {
		n = vec3(0.0, 1.0, 0.0);
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	vec3 light = sky_light(n) * vec3(0.80, 0.86, 1.02) * COLOR.a + SUN_COL * smoothstep(-0.15, 0.95, dot(n, SUN_DIR)) * 1.25;
	col = COLOR.rgb * light * (genre == 1 ? INSTANCE_CUSTOM.z : 1.0);
}

void fragment() {
	ALBEDO = col;
}
