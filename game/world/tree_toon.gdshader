shader_type spatial;
// Arbre stylisé (allure « dessin », tools/blender/arbres_stylises.py) : volume plein, sans transparence.
// Ombrage doux en deux tons (côté soleil / côté ombre bleutée), liseré clair au bord côté soleil,
// ombre interne précalculée (COLOR.r). COLOR.g : 1 feuillage, 0 bois.
// INSTANCE_CUSTOM.rgb : couleur du feuillage (sRGB) de cet arbre.
// Deux niveaux : proche (far_lod faux) jusqu'à lod0, fondu en pointillé jusqu'à lod1 ; lointain au-delà.
render_mode unshaded, shadows_disabled;

#include "res://game/world/look.gdshaderinc"

uniform float height = 15.0;
uniform float lod0 = 150.0;
uniform float lod1 = 175.0;
uniform bool far_lod = false;
uniform vec3 wood_col : source_color = vec3(0.36, 0.25, 0.17);

varying float lod_f;
varying vec3 w_n;
varying float ao;
varying float leaf;
varying vec3 tint;
varying float hgt;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 wc = foot + vec3(0.0, length(MODEL_MATRIX[1].xyz) * height * 0.6, 0.0);
	lod_f = smoothstep(lod0, lod1, distance(wc, CAMERA_POSITION_WORLD));
	hgt = clamp(VERTEX.y / height, 0.0, 1.0);
	leaf = COLOR.g;
	ao = COLOR.r;
	// Vent : la couronne se balance doucement, plus en haut
	float ph = foot.x * 0.13 + foot.z * 0.07;
	VERTEX += vec3(sin(TIME * 0.9 + ph), 0.0, cos(TIME * 0.7 + ph * 1.3)) * 0.05 * hgt * hgt * leaf;
	if ((!far_lod && lod_f >= 1.0) || (far_lod && lod_f <= 0.0)) {
		VERTEX = vec3(0.0, -1.0e6, 0.0);
	}
	w_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	tint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	float d = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if ((!far_lod && d < lod_f) || (far_lod && d >= lod_f)) {
		discard;
	}
	vec3 n = normalize(w_n);
	vec3 view_w = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	float ndl = dot(n, SUN_DIR);
	// Deux tons au passage doux : la forme se lit comme un dessin
	float lit = smoothstep(-0.12, 0.28, ndl);
	float rim = pow(1.0 - clamp(dot(n, -view_w), 0.0, 1.0), 3.0) * (0.25 + 0.5 * lit);
	vec3 alb = mix(wood_col, srgb(tint), leaf);
	float occ = mix(0.45, 1.0, ao);
	vec3 shade = vec3(0.50, 0.58, 0.74) * mix(0.75, 1.0, n.y * 0.5 + 0.5);
	vec3 light = shade * occ + SUN_COL * lit * 0.55 * mix(0.55, 1.0, ao) + vec3(1.0, 0.95, 0.8) * rim * 0.22 * leaf;
	// Bois : plus clair qu'à l'ombre réelle (pas de troncs noirs)
	light = mix(light, max(light, vec3(0.75)), 1.0 - leaf);
	ALBEDO = alb * light;
}
