shader_type spatial;
// Arbres du style dessin, de loin : l'image du maillage moyen de l'arbre (tools/rendu/imposteurs.gd), vue
// du côté de la caméra parmi 8, à 4 hauteurs de regard (4°, 19°, 34°, 49°), fondue entre les vues voisines ;
// vue d'en haut quand on regarde de très haut. Deux rangées de l'atlas par modèle (imposteurs_atlas.py).
// Avec 2 hauteurs seulement (5° et 40°), le fondu entre deux silhouettes trop différentes rapetissait l'arbre
// de 15 à 25 % vers 25° : on le voyait sauter à la bascule pendant le survol. La normale et l'occlusion de l'image rallument l'arbre comme le
// vrai (même soleil, même ciel, même rotation) : la bascule depuis le maillage moyen ne se voit pas.
// Instance : origine = centre de l'image ; échelles = côté de l'image (x, y) et côté vu d'en haut (z).
// INSTANCE_CUSTOM : x = rotation de l'arbre (rad), y = modèle (rangée), z = hauteur du centre au-dessus du
// pied (m), w = teinte.
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D atlas_n : filter_linear_mipmap, repeat_disable;
uniform float modeles = 8.0;
// Correction de couleur par modèle et hauteur de regard (modèle * 4 + hauteur) : ce qui reste d'écart entre
// l'arbre en 3D et son image rallumée, mesuré par tools/rendu/bascule.gd (moyenne de normales lissées).
uniform vec3 corr[32];
uniform float vues = 17.0;
uniform float lod_arbre = 185.0; // distance de bascule depuis le maillage moyen (pied de l'arbre)
uniform float lod_buisson = 85.0;
uniform float buisson = 5.0; // rangée du buisson

const float AZ = 8.0;
const float HAUT = 0.90; // sin(64°) : au-delà, vue d'en haut
const float EL0 = 0.0698; // 4°
const float EL_PAS = 0.2618; // 15° entre deux hauteurs de regard

varying float yaw;
varying float tint_k;
varying vec4 cases; // 2 côtés voisins (x, y) ; poids du second côté (z) ; hauteur de regard, 0..3 (w)
varying float dessus;
varying float rangee;
varying vec3 w_pos;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 foot = c - vec3(0.0, INSTANCE_CUSTOM.z, 0.0);
	float lod1 = abs(INSTANCE_CUSTOM.y - buisson) < 0.5 ? lod_buisson : lod_arbre;
	vec3 tc = CAMERA_POSITION_WORLD - c;
	vec3 tn = normalize(tc);
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float st = length(MODEL_MATRIX[2].xyz);
	yaw = INSTANCE_CUSTOM.x;
	float cy = cos(yaw), sn = sin(yaw);
	dessus = step(HAUT, tn.y);
	vec3 w;
	if (dessus > 0.5) {
		// À plat, comme vue d'en haut : le haut de l'image est le -z de l'arbre
		vec3 ax = vec3(cy, 0.0, -sn);
		vec3 az = vec3(sn, 0.0, cy);
		w = c + ax * VERTEX.x * st - az * VERTEX.y * st;
	} else {
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), tn));
		vec3 up = cross(tn, right);
		w = c + right * VERTEX.x * sx + up * VERTEX.y * sy;
	}
	// Côté vu, dans le repère de l'arbre
	float lx = tc.x * cy - tc.z * sn;
	float lz = tc.x * sn + tc.z * cy;
	float f = mod(atan(lx, lz) / (6.2831853 / AZ) + AZ, AZ);
	float i0 = floor(f);
	cases = vec4(i0, mod(i0 + 1.0, AZ), f - i0, clamp((asin(clamp(tn.y, -1.0, 1.0)) - EL0) / EL_PAS, 0.0, 3.0));
	rangee = INSTANCE_CUSTOM.y;
	tint_k = INSTANCE_CUSTOM.w;
	w_pos = w;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	if (distance(foot, CAMERA_POSITION_WORLD) < lod1) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

// Case d'un côté (az, 0..7) à une hauteur (e, 0..3) ; e = 4 : vue d'en haut
vec2 cas(vec2 uv, float e, float az) {
	vec2 c = e > 3.5 ? vec2(16.0, rangee * 2.0) : vec2(mod(e, 2.0) * 8.0 + az, rangee * 2.0 + floor(e * 0.5));
	return (uv + c) / vec2(vues, modeles * 2.0);
}

void fragment() {
	vec4 a;
	vec4 n4;
	vec2 uv0;
	vec3 k;
	if (dessus > 0.5) {
		uv0 = cas(UV, 4.0, 0.0);
		a = texture(atlas, uv0);
		n4 = texture(atlas_n, uv0);
		k = corr[int(rangee) * 4 + 3];
	} else {
		// 4 vues : 2 côtés voisins, aux 2 hauteurs de regard qui encadrent la caméra
		float e0 = min(floor(cases.w), 2.0);
		float we = cases.w - e0;
		uv0 = cas(UV, e0, cases.x);
		vec2 uv1 = cas(UV, e0, cases.y);
		vec2 uv2 = cas(UV, e0 + 1.0, cases.x);
		vec2 uv3 = cas(UV, e0 + 1.0, cases.y);
		a = mix(mix(texture(atlas, uv0), texture(atlas, uv1), cases.z), mix(texture(atlas, uv2), texture(atlas, uv3), cases.z), we);
		n4 = mix(mix(texture(atlas_n, uv0), texture(atlas_n, uv1), cases.z), mix(texture(atlas_n, uv2), texture(atlas_n, uv3), cases.z), we);
		int i = int(rangee) * 4 + int(e0);
		k = mix(corr[i], corr[i + 1], we);
	}
	// Au loin (petites images), la couverture des feuilles s'amincit dans les mipmaps : on la renforce
	vec2 lod_t = uv0 * vec2(textureSize(atlas, 0));
	float lod = 0.5 * log2(max(dot(dFdx(lod_t), dFdx(lod_t)), dot(dFdy(lod_t), dFdy(lod_t))));
	float cov = clamp(a.a * (1.0 + max(lod - 0.5, 0.0) * 0.35), 0.0, 1.0);
	vec3 nl = normalize(n4.rgb * 2.0 - 1.0);
	float cy = cos(yaw), sn = sin(yaw);
	vec3 n = normalize(vec3(nl.x * cy + nl.z * sn, nl.y, -nl.x * sn + nl.z * cy));
	vec3 v = normalize(CAMERA_POSITION_WORLD - w_pos);
	ALBEDO = a.rgb * tint_k * k * foliage_light(n, v, n4.a);
	ALPHA = cov;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = lod_t;
}
