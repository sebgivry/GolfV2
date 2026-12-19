shader_type spatial;
// Arbre lointain : l'image du vrai modèle vue du côté le plus proche de la caméra (8 vues, précalculées
// dans Blender, tools/arbres/), sur un panneau tourné vers la caméra autour de la verticale. Normales
// de l'image (loin_n.png, repère du modèle) : même lumière que le feuillage de près.
// Dès LOD0, l'image est entière ; l'arbre proche s'efface devant elle jusqu'à LOD1.
// INSTANCE_CUSTOM : x = rotation de l'arbre (rad), y = rangée (modèle), z = hauteur du centre, w = teinte.
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_n : filter_linear_mipmap, repeat_disable;
uniform float rows = 5.0;
uniform float views = 8.0;
uniform float lod0 = 120.0;
uniform float lod1 = 140.0;
uniform bool painted = false; // arbres stylisés (assets/arbres_stylises/)

varying float yaw;
varying float tint_k;

void vertex() {
	vec3 foot = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 cc = foot + vec3(0.0, INSTANCE_CUSTOM.z, 0.0);
	float lod_f = smoothstep(lod0, lod1, distance(cc, CAMERA_POSITION_WORLD));
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 to_cam = CAMERA_POSITION_WORLD - foot;
	vec3 side = normalize(vec3(to_cam.z, 0.0, -to_cam.x) + vec3(1e-4, 0.0, 0.0));
	vec3 w = foot + side * VERTEX.x * sx + vec3(0.0, VERTEX.y * sy, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	if (lod_f <= 0.0) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	}
	// Vue la plus proche : direction de la caméra dans le repère de l'arbre
	yaw = INSTANCE_CUSTOM.x;
	float c = cos(yaw), s = sin(yaw);
	vec2 lc = vec2(to_cam.x * c - to_cam.z * s, to_cam.x * s + to_cam.z * c);
	float a = atan(lc.x, lc.y);
	float v = mod(round(a / (6.2831853 / views)), views);
	UV = (vec2(v, INSTANCE_CUSTOM.y) + UV) / vec2(views, rows);
	tint_k = INSTANCE_CUSTOM.w;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec4 col = texture(atlas, UV);
	// Comme textureQueryLod(atlas, UV * taille).y, mais aussi permis par le rendu Compatibilité (OpenGL)
	// des téléphones sans Vulkan.
	vec2 lod_t = UV * vec2(textureSize(atlas, 0)) * vec2(textureSize(atlas, 0));
	float lod = 0.5 * log2(max(dot(dFdx(lod_t), dFdx(lod_t)), dot(dFdy(lod_t), dFdy(lod_t))));
	col.a = clamp(col.a * (1.0 + max(lod - 1.0, 0.0) * 0.3), 0.0, 1.0);
	vec3 nm = texture(atlas_n, UV).xyz * 2.0 - 1.0;
	float c = cos(yaw), s = sin(yaw);
	vec3 n = normalize(vec3(nm.x * c + nm.z * s, nm.y, -nm.x * s + nm.z * c));
	vec3 view_w = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	if (dot(n, view_w) > 0.0) {
		n = -n;
	}
	float ndl = dot(n, SUN_DIR);
	float wrap = clamp(ndl * 0.6 + 0.4, 0.0, 1.0);
	float back = pow(clamp(dot(view_w, SUN_DIR), 0.0, 1.0), 4.0) * 0.4 * (1.0 - wrap);
	float hgt = fract(UV.y * rows);
	float ao = mix(0.78, 1.0, smoothstep(0.85, 0.3, hgt));
	vec3 light = sky_light(n) * ao * 1.25 + SUN_COL * (wrap * wrap * 1.15 + back) * mix(0.45, 1.0, ao);
	vec3 alb = col.rgb * tint_k;
	// Arbres photo : couleurs ravivées. Arbres stylisés (peints) : leurs couleurs telles quelles
	if (!painted) {
		alb = max(mix(vec3(dot(alb, vec3(0.3, 0.59, 0.11))), alb, 1.4) * vec3(0.95, 1.12, 0.8), 0.0);
	}
	ALBEDO = alb * light;
	ALPHA = col.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(atlas, 0));
}
