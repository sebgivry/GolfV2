shader_type spatial;
// Arbres du style dessin, à toutes les distances : une image lisse par arbre (tools/rendu/arbres_sprites.py),
// toujours de face pour la caméra, posée sur le pied de l'arbre. Une seule façon de dessiner l'arbre, de
// près comme de loin : rien ne bascule ni ne change avec la distance (demande du 23 déc.). La normale et
// l'occlusion de l'image rallument l'arbre avec le soleil du jeu : le côté au soleil reste du côté du soleil.
// Instance : origine = pied ; échelles x et y = côté de l'image (m).
// INSTANCE_CUSTOM : x = version (0..7 : 4 côtés de l'arbre, en miroir au-delà de 3), y = modèle (rangée),
// z = hauteur du centre de l'image au-dessus du pied (m), w = teinte.
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_n : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float modeles = 8.0;
uniform float cotes = 4.0;
uniform int voir = 0; // outil : 1 couleur, 2 normale, 3 occlusion

varying vec3 tint_k;
varying vec2 cell; // colonne, rangée
varying float miroir;
varying vec3 ax_r;
varying vec3 ax_u;
varying vec3 ax_z;
varying vec3 w_pos;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	// Plan de l'image parallèle à l'écran, mais sans roulis : l'arbre reste droit à l'écran. Tous les arbres
	// sont dans des plans parallèles : ils ne se coupent jamais entre eux quand la caméra tourne.
	vec3 cr = INV_VIEW_MATRIX[0].xyz;
	vec3 right = normalize(vec3(cr.x, 0.0, cr.z) + vec3(1.0e-5, 0.0, 0.0));
	vec3 back = INV_VIEW_MATRIX[2].xyz; // vers la caméra
	vec3 up = normalize(cross(back, right));
	float v = INSTANCE_CUSTOM.x;
	miroir = step(3.5, v);
	cell = vec2(mod(v, cotes), INSTANCE_CUSTOM.y);
	tint_k = vec3(INSTANCE_CUSTOM.w);
	// Le vent balance doucement la cime (le pied ne bouge pas)
	float ph = foot.x * 0.13 + foot.z * 0.07;
	float hy = VERTEX.y + 0.5;
	vec3 w = foot + right * (VERTEX.x * sx + sin(TIME * 1.1 + ph) * 0.006 * sx * hy * hy)
		+ up * (VERTEX.y * sy + INSTANCE_CUSTOM.z);
	ax_r = right;
	ax_u = up;
	ax_z = cross(right, up);
	w_pos = w;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 uv = vec2(mix(UV.x, 1.0 - UV.x, miroir), UV.y);
	vec2 t = (uv + cell) / vec2(cotes, modeles);
	vec4 a = texture(atlas, t);
	vec4 n4 = texture(atlas_n, t);
	// Au loin (petites images), la couverture s'amincit dans les mipmaps : on la renforce
	vec2 lod_t = t * vec2(textureSize(atlas, 0));
	float lod = 0.5 * log2(max(dot(dFdx(lod_t), dFdx(lod_t)), dot(dFdy(lod_t), dFdy(lod_t))));
	float cov = clamp(a.a * (1.0 + max(lod - 0.5, 0.0) * 0.35), 0.0, 1.0);
	vec3 nl = n4.rgb * 2.0 - 1.0;
	nl.x *= mix(1.0, -1.0, miroir);
	vec3 n = normalize(ax_r * nl.x + ax_u * nl.y + ax_z * nl.z);
	vec3 v = normalize(CAMERA_POSITION_WORLD - w_pos);
	ALBEDO = a.rgb * tint_k * foliage_light(n, v, n4.a);
	if (voir == 1) { ALBEDO = a.rgb; } else if (voir == 2) { ALBEDO = n * 0.5 + 0.5; } else if (voir == 3) { ALBEDO = vec3(n4.a); }
	ALPHA = cov;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
}
