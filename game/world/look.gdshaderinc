// L'allure du jeu, partagée par le sol, les arbres et l'eau : palette (en sRGB, comme on la choisit
// à l'écran) et lumière (soleil de l'après-midi, ciel). Un seul réglage pour que tout s'accorde.
// Le soleil vient de derrière le départ, à gauche, 24° au-dessus de l'horizon (ombres longues d'après-midi) : c'est la direction
// avec laquelle la carte « ombre » du parcours a été calculée (tools/longchamp/make_shade.py, SUN).

const vec3 SUN_DIR = vec3(-0.7018, 0.4067, -0.5848); // vers le soleil
const vec3 SUN_COL = vec3(1.13, 1.02, 0.84); // soleil chaud d'après-midi (les ombres, éclairées par le ciel, restent bleutées)
const float SHADOW_FLOOR = 0.04; // part du soleil qui passe encore sous les arbres

// Verts naturels (gazon réel au soleil), pas fluo : moins saturés, un peu plus bleutés.
const vec3 FAIRWAY_LIGHT = vec3(0.360, 0.515, 0.229);
const vec3 FAIRWAY_DARK = vec3(0.306, 0.450, 0.197);
const vec3 FIRST_CUT = vec3(0.270, 0.397, 0.184);
const vec3 ROUGH = vec3(0.275, 0.405, 0.190);
const vec3 DEEP_ROUGH = vec3(0.255, 0.375, 0.178);
const vec3 GREEN_LIGHT = vec3(0.401, 0.563, 0.256);
const vec3 GREEN_DARK = vec3(0.360, 0.519, 0.233);
const vec3 COLLAR = vec3(0.315, 0.471, 0.206);
const vec3 SAND = vec3(0.850, 0.790, 0.630);
const vec3 MUD = vec3(0.180, 0.200, 0.130);

vec3 srgb(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

// Lumière du ciel selon l'orientation : bleutée d'en haut, verdâtre (herbe) d'en bas.
vec3 sky_light(vec3 n) {
	return mix(vec3(0.26, 0.29, 0.22), vec3(0.50, 0.56, 0.66), n.y * 0.5 + 0.5);
}

// Feuillage et bois des arbres sculptés (style dessin) : n, direction vers l'œil, occlusion.
vec3 foliage_light(vec3 n, vec3 v, float ao) {
	float d = dot(n, SUN_DIR);
	float ndl = smoothstep(-0.25, 0.95, d);
	// Lumière qui traverse les feuilles, à contre-jour
	float back = pow(clamp(dot(-v, SUN_DIR), 0.0, 1.0), 3.0) * 0.35 * (1.0 - ndl);
	vec3 light = sky_light(n) * vec3(0.80, 0.86, 1.02) * ao + SUN_COL * (ndl * 1.22 + back) * mix(0.35, 1.0, ao);
	float bord = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);
	// Les parties au soleil tirent vers le jaune, les creux vers le bleu-vert
	light *= mix(vec3(0.86, 0.97, 1.12), vec3(1.10, 1.04, 0.86), ndl * ao);
	return light + vec3(0.22, 0.25, 0.24) * bord * max(n.y * 0.6 + 0.4, 0.0) * ao;
}

// B-spline cubique en 4 lectures bilinéaires : lisse (pas de cassure aux pixels de la carte).
// Toujours dans l'image pleine résolution (textureLod 0) : une image réduite (mipmap) donnerait, en
// regardant le sol en rasant, des bords en dents de scie. Le fondu d'un pixel (fwidth) suffit au loin.
vec4 bspline(sampler2D t, vec2 uv, vec2 size) {
	vec2 p = uv * size - 0.5;
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 f2 = f * f;
	vec2 f3 = f2 * f;
	vec2 w0 = (1.0 - 3.0 * f + 3.0 * f2 - f3) / 6.0;
	vec2 w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0;
	vec2 w2 = (1.0 + 3.0 * f + 3.0 * f2 - 3.0 * f3) / 6.0;
	vec2 w3 = f3 / 6.0;
	vec2 g0 = w0 + w1;
	vec2 g1 = w2 + w3;
	vec2 h0 = (i - 0.5 + w1 / g0) / size;
	vec2 h1 = (i + 1.5 + w3 / g1) / size;
	return g0.y * (g0.x * textureLod(t, h0, 0.0) + g1.x * textureLod(t, vec2(h1.x, h0.y), 0.0))
		+ g1.y * (g0.x * textureLod(t, vec2(h0.x, h1.y), 0.0) + g1.x * textureLod(t, h1, 0.0));
}
