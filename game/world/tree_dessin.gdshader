shader_type spatial;
// Arbres du style dessin, de près et à moyenne distance (game/world/forest.gd) : volumes pleins modelés et peints par sommet dans
// Blender (tools/blender/arbres.py), occlusion dans l'alpha. Une seule petite image grise pour le grain des feuilles, aucune transparence : chaque
// pixel n'est dessiné qu'une fois. Même soleil et même ciel que le sol et les objets du départ.
// UV.x : 1 = feuillage, 0 = bois ; UV.y : hauteur 0..1. INSTANCE_CUSTOM : teinte.
render_mode unshaded, shadows_disabled;

#include "res://game/world/look.gdshaderinc"

uniform float lod0 = 0.0; // distances entre lesquelles ce maillage est montré (puis tree_dessin_loin.gdshader)
uniform float lod1 = 70.0;
uniform float height = 10.0;
uniform vec3 crown_c;
uniform vec3 crown_r = vec3(3.0);

uniform sampler2D feuilles : filter_linear_mipmap_anisotropic, repeat_enable; // grain du feuillage (gris)

varying vec3 w_n;
varying float leaf;
varying vec3 w_p;
varying vec3 tint;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 cc = (MODEL_MATRIX * vec4(crown_c, 1.0)).xyz;
	float dist = distance(foot.xz, CAMERA_POSITION_WORLD.xz);
	if (dist < lod0 || dist >= lod1) {
		VERTEX = vec3(0.0, -1.0e6, 0.0);
	} else {
		// Caméra de vol dans la couronne : le feuillage se replie au lieu de remplir l'écran
		vec3 rw = crown_r * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		float k = smoothstep(1.05, 1.6, length((CAMERA_POSITION_WORLD - cc) / rw));
		VERTEX = mix(VERTEX, crown_c + (VERTEX - crown_c) * k, UV.x);
		// Vent : la cime ondule doucement
		float ph = foot.x * 0.13 + foot.z * 0.07;
		VERTEX.xz += vec2(sin(TIME * 1.1 + ph), cos(TIME * 0.9 + ph * 1.3)) * 0.006 * height * UV.y * UV.y;
		VERTEX.y += sin(TIME * 1.7 + ph + VERTEX.x * 1.3 + VERTEX.z) * 0.002 * height * UV.x;
	}
	w_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	w_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	leaf = UV.x;
	tint = mix(vec3(1.0), INSTANCE_CUSTOM.rgb, UV.x);
}

void fragment() {
	vec3 n = normalize(w_n);
	float g = mix(1.0, 0.40 + 1.2 * texture(feuilles, UV2).r, leaf);
	ALBEDO = COLOR.rgb * tint * g * foliage_light(n, normalize(CAMERA_POSITION_WORLD - w_p), COLOR.a);
}
