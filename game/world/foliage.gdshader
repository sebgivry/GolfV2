shader_type spatial;
// Couronnes des arbres : chaque bouquet est une image pré-rendue dans Blender (tools/make_clumps.py :
// des dizaines de rameaux en boule, avec leur ombre interne et leurs normales), posée sur un panneau
// tourné vers la caméra. Une couronne = 10 à 40 bouquets. La lumière mêle la forme de la couronne
// (normale de la boule) et le relief du bouquet (sa carte de normales) : l'arbre a du volume, côté
// soleil clair, côté ombre et dessous plus sombres.
// Par panneau : COLOR.rgb teinte, COLOR.a ombre interne (bouquets du cœur et du bas plus sombres);
// INSTANCE_CUSTOM.xyz décalage vers le centre de la couronne (m), .w = case de l'atlas + rotation.
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_n : filter_linear_mipmap, repeat_disable;
uniform float tiles = 4.0;
// Au loin, chaque arbre devient une seule image (tree_far.gdshader) : fondu pointilliste entre les deux
uniform float lod0 = 190.0;
uniform float lod1 = 210.0;

varying vec3 sph; // de la couronne vers le point (repère de la vue), en rayons
varying vec2 rot_cs;
varying vec4 tint;
varying float far_f;
varying float lod_f;

void vertex() {
	vec3 c = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	float a = fract(INSTANCE_CUSTOM.w) * 6.2831853;
	rot_cs = vec2(cos(a), sin(a));
	vec3 wc = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 cc = (VIEW_MATRIX * vec4(wc + INSTANCE_CUSTOM.xyz, 1.0)).xyz;
	// À mi-distance, une couronne garde moins de bouquets, un peu plus grands (la silhouette reste,
	// le téléphone dessine nettement moins de feuillage)
	float thin = smoothstep(100.0, 175.0, length(cc)) * 0.4;
	// Chaque bouquet a sa distance de retrait, et s'efface en pointillé sur ~15 m autour d'elle (avant,
	// il disparaissait d'un coup : des bouquets « sautaient » sans arrêt quand la caméra avançait)
	float drop_r = fract(INSTANCE_CUSTOM.w * 13.37 + 0.31);
	float drop_f = clamp((thin - drop_r) / 0.06, 0.0, 1.0);
	vec2 q = VERTEX.xy;
	q = vec2(q.x * rot_cs.x - q.y * rot_cs.y, q.x * rot_cs.y + q.y * rot_cs.x) * s * (1.0 + thin * 0.45);
	float cr = max(length(INSTANCE_CUSTOM.xyz), s * 0.5);
	VERTEX = c + vec3(q, 0.0);
	sph = (VERTEX - cc) / (cr + s * 0.5);
	float tile = floor(INSTANCE_CUSTOM.w);
	// Arbuste (case + 16) : il s'efface au loin ; arbre : il passe à son image lointaine
	float shrub = step(15.5, tile);
	tile -= 16.0 * shrub;
	lod_f = smoothstep(lod0, lod1, length(cc) + shrub * 20.0);
	lod_f = max(lod_f, drop_f * (1.0 - shrub));
	// Bouquet caché derrière le volume plein de la couronne : on ne le dessine pas
	vec3 off_v = c - cc;
	bool behind = shrub < 0.5 && dot(off_v, -cc) < -0.45 * length(off_v) * length(cc);
	if (lod_f >= 1.0 || behind) {
		VERTEX = vec3(0.0, 0.0, 1.0e6); // hors de la vue : rien à dessiner
	}
	vec2 cell = vec2(mod(tile, tiles), floor(tile / tiles));
	UV = (cell + UV) / tiles;
	tint = COLOR;
	far_f = smoothstep(60.0, 300.0, -c.z);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	if (lod_f > 0.0 && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) < lod_f) {
		discard;
	}
	vec4 col = texture(atlas, UV);
	// Au loin, les petites images (mipmaps) perdent leur bord : on le redonne
	// Comme textureQueryLod(atlas, UV * taille).y, mais aussi permis par le rendu Compatibilité (OpenGL)
	// des téléphones sans Vulkan.
	vec2 lod_t = UV * vec2(textureSize(atlas, 0)) * vec2(textureSize(atlas, 0));
	float lod = 0.5 * log2(max(dot(dFdx(lod_t), dFdx(lod_t)), dot(dFdy(lod_t), dFdy(lod_t))));
	col.a = clamp(col.a * (1.0 + max(lod - 1.0, 0.0) * 0.35), 0.0, 1.0);
	vec3 nt = texture(atlas_n, UV).xyz * 2.0 - 1.0;
	nt.xy = vec2(nt.x * rot_cs.x - nt.y * rot_cs.y, nt.x * rot_cs.y + nt.y * rot_cs.x);
	vec3 ns = sph;
	float sl = length(ns);
	ns = sl > 0.001 ? ns / sl : vec3(0.0, 0.0, 1.0);
	vec3 n = normalize(mix(ns, normalize(nt), mix(0.45, 0.25, far_f)));
	vec3 sun_v = normalize((VIEW_MATRIX * vec4(SUN_DIR, 0.0)).xyz);
	vec3 up_v = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float ndl = dot(n, sun_v);
	float wrap = clamp(ndl * 0.65 + 0.35, 0.0, 1.0);
	// Lumière qui traverse les feuilles quand on regarde vers le soleil
	float back = pow(clamp(dot(-normalize(VERTEX), sun_v), 0.0, 1.0), 4.0) * 0.35 * (1.0 - wrap);
	float up = dot(n, up_v);
	float ao = tint.a * mix(0.8, 1.0, clamp(sl, 0.0, 1.0));
	vec3 alb = col.rgb * tint.rgb; // source_color : déjà en lumière linéaire
	vec3 light = mix(vec3(0.22, 0.25, 0.20), vec3(0.50, 0.56, 0.66), up * 0.5 + 0.5) * ao
		+ SUN_COL * (wrap * wrap * 0.95 + back) * mix(0.55, 1.0, ao);
	ALBEDO = alb * light;
	ALPHA = col.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(atlas, 0));
}
