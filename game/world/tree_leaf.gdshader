shader_type spatial;
// Feuillage des arbres (game/world/tree_models.gd) : cartes tirées d'un vrai modèle 3D, chacune avec
// l'image de son paquet de feuilles (couleur, transparence, normales). La lumière mêle la normale des
// feuilles (relief) et la forme de la couronne (COLOR.rgb : direction depuis son centre) : côté soleil
// clair, cœur et dessous plus sombres (COLOR.a : 0 au cœur, 1 au bord).
// De LOD0 à LOD1, l'arbre s'efface en pointillé devant son image lointaine (tree_far.gdshader).
render_mode unshaded, cull_disabled, shadows_disabled;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_n : filter_linear_mipmap, repeat_disable;
uniform float height = 15.0;
uniform float lod0 = 120.0;
uniform float lod1 = 140.0;
uniform bool painted = false; // arbres stylisés (assets/arbres_stylises/)

varying vec3 w_n;
varying vec3 w_t;
varying vec3 w_c;
varying float depth;
varying float lod_f;
varying float hgt;
varying vec3 tint;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 wc = foot + vec3(0.0, length(MODEL_MATRIX[1].xyz) * height * 0.6, 0.0);
	lod_f = smoothstep(lod0, lod1, distance(wc, CAMERA_POSITION_WORLD));
	hgt = VERTEX.y / height;
	// Vent : la couronne ondule doucement, plus en haut
	float ph = foot.x * 0.13 + foot.z * 0.07;
	vec3 sway = vec3(sin(TIME * 1.1 + ph + VERTEX.y * 0.4), 0.0, cos(TIME * 0.9 + ph * 1.3 + VERTEX.x * 0.5)) * 0.035 * hgt;
	VERTEX += sway;
	if (lod_f >= 1.0) {
		VERTEX = vec3(0.0, -1.0e6, 0.0);
	}
	w_n = normalize((MODEL_NORMAL_MATRIX * NORMAL));
	w_t = normalize((MODEL_NORMAL_MATRIX * TANGENT));
	w_c = normalize(MODEL_NORMAL_MATRIX * (COLOR.rgb * 2.0 - 1.0));
	depth = COLOR.a;
	tint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	if (lod_f > 0.0 && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) < lod_f) {
		discard;
	}
	// Feuilles tout près de la caméra (caméra de vol qui passe dans une couronne) : effacées en
	// pointillé plutôt que de remplir l'écran d'un coup
	float near_fade = 1.0 - smoothstep(2.5, 7.0, length(VERTEX));
	if (near_fade > 0.0 && fract(52.9829189 * fract(dot(FRAGCOORD.xy + 17.0, vec2(0.06711056, 0.00583715)))) < near_fade) {
		discard;
	}
	vec4 col = texture(atlas, UV);
	if (painted) {
		// Découpe prise sur une image un peu plus floue : silhouettes de paquets de feuilles stables
		// quand la caméra bouge (pas de feuilles fines qui scintillent, apparaissent et disparaissent)
		col.a = texture(atlas, UV, 1.5).a;
	}
	// Comme textureQueryLod(atlas, UV * taille).y, mais aussi permis par le rendu Compatibilité (OpenGL)
	// des téléphones sans Vulkan.
	vec2 lod_t = UV * vec2(textureSize(atlas, 0)) * vec2(textureSize(atlas, 0));
	float lod = 0.5 * log2(max(dot(dFdx(lod_t), dFdx(lod_t)), dot(dFdy(lod_t), dFdy(lod_t))));
	col.a = clamp(col.a * (1.0 + max(lod - 1.0, 0.0) * 0.3), 0.0, 1.0);
	vec3 nt = texture(atlas_n, UV).xyz * 2.0 - 1.0;
	vec3 n0 = normalize(w_n);
	vec3 t0 = normalize(w_t - n0 * dot(w_t, n0));
	vec3 b0 = cross(n0, t0);
	// Carte vue de dos : les feuilles aussi
	if (!FRONT_FACING) {
		n0 = -n0;
	}
	vec3 nl = normalize(t0 * nt.x + b0 * nt.y + n0 * nt.z);
	vec3 view_w = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	vec3 n = normalize(mix(nl, normalize(w_c), 0.5));
	float ndl = dot(n, SUN_DIR);
	float wrap = clamp(ndl * 0.6 + 0.4, 0.0, 1.0);
	float back = pow(clamp(dot(view_w, SUN_DIR), 0.0, 1.0), 4.0) * 0.4 * (1.0 - wrap);
	// Ombre interne : cœur et bas de la couronne plus sombres
	float ao = mix(0.6, 1.0, smoothstep(0.25, 1.0, depth)) * mix(0.75, 1.0, smoothstep(0.2, 0.8, hgt));
	// Arbres peints : cœur de la couronne plus sombre, bouts éclairés (volume net, comme dessiné)
	if (painted) {
		ao = mix(0.4, 1.0, smoothstep(0.2, 1.0, depth)) * mix(0.7, 1.0, smoothstep(0.2, 0.8, hgt));
	}
	vec3 alb = col.rgb * tint;
	// Arbres photo : couleurs ravivées. Arbres stylisés (peints) : leurs couleurs telles quelles
	if (!painted) {
		alb = max(mix(vec3(dot(alb, vec3(0.3, 0.59, 0.11))), alb, 1.4) * vec3(0.95, 1.12, 0.8), 0.0);
	}
	vec3 light = sky_light(n) * ao * 1.25 + SUN_COL * (wrap * wrap * 1.15 + back) * mix(0.45, 1.0, ao);
	ALBEDO = alb * light;
	ALPHA = col.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(atlas, 0));
}
