shader_type spatial;
// Le sol du trou, peint à chaque pixel à partir des cartes du parcours (aucune image précalculée).
//  - les bords des surfaces (allée, sable, green, eau) sont lus en B-spline dans les cartes de distance :
//    contours ronds, sans marches, nets à toute distance (largeur du fondu = taille d'un pixel à l'écran);
//  - l'ombre des arbres et l'occlusion au pied des arbres viennent de la carte « ombre » du parcours;
//  - la lumière est calculée ici (soleil + ciel), comme pour les arbres : un seul éclairage pour tout.
// Mêmes règles de surfaces que core/course.gd (_map_surface) et core/green.gd (surface_at).
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
// Éclairé « à la main » (EMISSION) pour garder la palette, sauf la part directe du soleil, posée dans
// light() : elle reçoit l'ombre en temps réel du golfeur, du bâton, de la balle et du drapeau.

#include "res://game/world/look.gdshaderinc"

uniform sampler2D map_tex : filter_linear, repeat_disable; // R allée, V sable, B eau, A autres greens
uniform sampler2D map_loin : filter_linear_mipmap_anisotropic, repeat_disable; // la même, 8 bits avec mipmaps (au loin)
uniform vec2 map_origin;
uniform vec2 map_size;
uniform float map_scale = 8.0;
uniform sampler2D green_tex : filter_linear, repeat_disable; // distance au bord du green
uniform vec2 green_origin; // coin du rectangle du green (m, coordonnées du parcours)
uniform vec2 green_size;
uniform float green_scale = 16.0;
uniform float green_res = 0.125;
uniform float collar_m = 1.08;
uniform sampler2D shade_tex : filter_linear_mipmap, repeat_disable; // R soleil, V occlusion
uniform vec2 shade_origin;
uniform vec2 shade_size;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable; // A : grandes taches (variation de couleur)
// Grain photo (scans Poly Haven, tools/sol/make_photo_ground.py), codé autour de 0,5 (= teinte de la palette) :
// R gazon ras, V rough (brins), B sable, A touffes du rough. Normales : RG gazon ras, BA rough.
uniform sampler2D photo : filter_linear_mipmap, repeat_enable;
uniform sampler2D photo_n : filter_linear_mipmap, repeat_enable;
uniform float photo_m = 2.0; // côté d'un scan au sol (m)
uniform vec2 tee;
uniform vec2 green_c;
uniform vec2 hole_pos;
uniform float hole_r = 0.054;
uniform vec2 axis_dir = vec2(0.0, 1.0); // direction du jeu (bandes de tonte)
// Lecture des pentes sur le green (putting) : 0 rien, 1 couleurs (1 teinte = 1 po), 2 ombrage
uniform int green_mode = 0;
uniform sampler2D slope_h : filter_linear, repeat_disable;
uniform sampler2D slope_shade : filter_linear, repeat_disable;
// Relief ressenti au putting : la surface du green est montrée plus marquée (hauteurs seulement à l'écran, jamais dans
// la physique), autour de la hauteur relief_ref. Même calcul dans golf_world.gd (_felt).
uniform float relief_k = 0.0;
uniform float relief_ref = 0.0;
uniform float n0 = 0.0;
uniform float nb = 1.0;
// Finition Blender du trou (tools/blender/cuire_trou.py), si le trou en a une :
//  - baked_tint (25 cm) : ce que les textures photo ajoutent aux couleurs peintes ici (grain, taches,
//    sous-bois, usure), en rapport x 0,5. Les bords et les bandes de tonte restent peints ici : nets de près;
//  - baked_light (25 cm), précalculé par Cycles : R part du soleil, V part du ciel,
//    B tapis d'aiguilles de pin.
// Style « vif » (trou fini dans Blender, cuisson.json : "style": "vif") : gazon propre et lumineux,
// sans grain photo, couleurs franches, ombres claires et bleutées. 0 = style photo.
uniform float vif = 0.0;
uniform bool use_baked = false;
// Banc d'essai 6 (game/bench.gd) : 0 = jeu ; 1 = sans grain ni taches ; 2 = carte des zones en une lecture ;
// 3 = sans la lumière ; 4 = couleur unie (le coût fixe du sol)
uniform int banc = 0;
// Sol précalculé (24 déc.) : au chargement du trou, le sol peint est rendu vu de dessus dans une image
// (cuisson = vrai pendant ce rendu, game/world/golf_world.gd) ; au-delà de 50 à 65 m, une seule lecture de cette
// image remplace tout le calcul. Le green et ses abords gardent le calcul complet (contour net, couleurs de lecture).
uniform bool cuisson = false;
uniform bool use_loin = false;
// (2 janv.) Diagnostic du sol, choisi au menu (les traits de l'allée, visibles seulement sur le téléphone) :
// 2 = image du sol lointain partout, même de près ; 4 = tuiles allégées teintées en rouge, tuiles fines en bleu
uniform int diag = 0;
instance uniform float tuile_allegee = 0.0;
uniform sampler2D sol_loin : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D baked_tint : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D baked_light : filter_linear_mipmap, repeat_disable;
uniform vec2 baked_origin;
uniform vec2 baked_size = vec2(1.0);

varying vec3 wpos;
varying vec3 wnrm;
varying vec3 sun_part; // part directe du soleil (avant l'ombre en temps réel)
// Poids de l'ombre en temps réel : nul avant le bout de la carte d'ombre du soleil (22 m). Au bout, le téléphone
// lisait hors de la carte : double trait sombre en pointillé en travers de l'allée, qui suivait la caméra en vol
// (vidéos du 24 déc.).
varying float ombre_w;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (relief_k > 0.0) {
		vec2 q = wpos.xz - green_origin;
		vec2 qc = clamp(q, vec2(0.3), green_size - 0.3);
		float gd = (textureLod(green_tex, qc / green_size, 0.0).r * 255.0 - 128.0) / green_scale + distance(q, qc);
		float m = 1.0 - smoothstep(0.0, 6.0, gd);
		if (m > 0.0) {
			vec2 e = vec2(0.25, 0.0);
			float h = textureLod(slope_h, qc / green_size, 0.0).r;
			vec2 gr = vec2(textureLod(slope_h, (qc + e.xy) / green_size, 0.0).r - textureLod(slope_h, (qc - e.xy) / green_size, 0.0).r,
				textureLod(slope_h, (qc + e.yx) / green_size, 0.0).r - textureLod(slope_h, (qc - e.yx) / green_size, 0.0).r) / 0.5;
			float d = relief_k * (h - relief_ref) * m;
			VERTEX.y += d; // les tuiles ne sont ni tournées ni agrandies
			wpos.y += d;
			wnrm = normalize(wnrm - vec3(gr.x, 0.0, gr.y) * relief_k * m);
		}
	}
}


// Union arrondie de deux distances (raccord en courbe de rayon k), comme Course.smin
float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

// Part couverte par la surface de distance signée d (< 0 dedans), fondu d'un pixel à l'écran.
// d est d'abord borné : là où une carte s'arrête (bord du rectangle du green, de la carte), d saute
// d'un coup ; sans borne, ce saut ferait un fondu énorme et un fil pointillé le long de ce bord.
float inside(float d, float soft) {
	d = clamp(d, -2.0, 2.0);
	float e = max(fwidth(d) * 0.75, soft);
	return 1.0 - smoothstep(-e, e, d);
}

// Liseré de largeur w juste à l'extérieur (w > 0) ou à l'intérieur (w < 0) d'une limite de distance d,
// bords nets des deux côtés (demande du 19 déc. : des limites de zones bien définies, jamais fondues).
float edge_band(float d, float w, float soft) {
	return w > 0.0 ? inside(d - w, soft) * (1.0 - inside(d, soft)) : inside(d, soft) * (1.0 - inside(d - w, soft));
}

// Bandes de tonte : 1 ou -1, fondu d'un pixel.
float stripes(float u, float w) {
	float e = max(fwidth(u / w) * 1.2, 0.002);
	float d = abs(fract(u / w) - 0.5) - 0.25;
	return mix(-1.0, 1.0, smoothstep(-e, e, d));
}

vec3 ramp(float t) {
	vec3 c0 = vec3(0.165, 0.357, 0.843);
	vec3 c1 = vec3(0.122, 0.710, 0.788);
	vec3 c2 = vec3(0.235, 0.769, 0.353);
	vec3 c3 = vec3(0.949, 0.824, 0.188);
	vec3 c4 = vec3(0.949, 0.541, 0.180);
	vec3 c5 = vec3(0.878, 0.224, 0.243);
	t = clamp(t, 0.0, 1.0) * 5.0;
	vec3 c = mix(c0, c1, clamp(t, 0.0, 1.0));
	c = mix(c, c2, clamp(t - 1.0, 0.0, 1.0));
	c = mix(c, c3, clamp(t - 2.0, 0.0, 1.0));
	c = mix(c, c4, clamp(t - 3.0, 0.0, 1.0));
	return mix(c, c5, clamp(t - 4.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = wpos.xz;
	float dist = cuisson ? 60.0 : length(CAMERA_POSITION_WORLD - wpos);
	// Le trou : le gazon est ouvert au-dessus de la coupe (la coupe 3D est dessous)
	if (length(p - hole_pos) < hole_r) {
		discard;
	}
	vec2 luv = (p - map_origin) / map_size;
	vec2 lg = (p - green_origin) / green_size;
	// Dérivées prises hors des branches : dans une branche que tous les pixels d'un carré 2x2 ne suivent pas,
	// elles sont indéfinies (ligne pointillée en travers de l'allée au raccord, vidéo du 24 déc. 15 h 31)
	vec2 luv_dx = dFdx(luv);
	vec2 luv_dy = dFdy(luv);
	vec2 nuv = p / 310.0 + vec2(TIME * 0.0035, TIME * 0.0016);
	vec2 nuv_dx = dFdx(nuv);
	vec2 nuv_dy = dFdy(nuv);
	float wl = 0.0;
	if (use_loin && !cuisson && banc != 4 && luv.x > 0.0 && luv.y > 0.0 && luv.x < 1.0 && luv.y < 1.0
			&& (lg.x < -0.05 || lg.y < -0.05 || lg.x > 1.05 || lg.y > 1.05)) {
		wl = smoothstep(50.0, 62.0, dist);
		if (diag == 2) {
			wl = 1.0;
		}
	}
	// Fond d'étang : sous l'eau profonde (plus de 2,5 m du bord), l'eau est opaque (water.gdshader) ; le calcul
	// complet du sol y est sauté. Vidéo du 25 déc. : l'étang du trou 2 en plein écran coûtait 31 ms par image
	// (le sol entier, puis l'eau par-dessus).
	float eau_v = (textureGrad(map_loin, clamp(luv, vec2(0.0), vec2(1.0)), luv_dx, luv_dy).b * 255.0 - 128.0) / map_scale;
	bool fond = banc != 4 && eau_v < -2.5 && luv.x > 0.0 && luv.y > 0.0 && luv.x < 1.0 && luv.y < 1.0;
	// (lu partout où le sol précalculé existe, sans branche : vidéo du 26 déc., le double trait pointillé en
	// travers de l'allée en vol était encore là, au bord de la zone 62-66 m ; tout ce qui touche au raccord est
	// maintenant calculé sans branche, et la zone sautée donne elle-même le sol précalculé)
	vec3 loin = vec3(0.0);
	// (28 déc.) Lu seulement là où il pèse (au-delà de 50 m) : lectures à dérivées données (textureGrad), sans
	// souci dans une branche. Le double trait de l'allée venait des jupes des tuiles (terrain.gd), pas d'ici.
	if (use_loin && wl > 0.0) {
		loin = textureGrad(sol_loin, clamp(luv, vec2(0.0), vec2(1.0)), luv_dx, luv_dy).rgb * 2.0;
		// Ce qui dépend du regard ou du temps est remis ici : le velours de l'herbe en rasant, les ombres de nuages
		float herbe = smoothstep(0.0, 0.04, loin.g - loin.r) * vif;
		float ras_l = 1.0 - max(dot(normalize(wnrm), normalize(CAMERA_POSITION_WORLD - wpos)), 0.0);
		loin *= 1.0 + vec3(0.30, 0.26, 0.10) * pow(ras_l, 4.0) * (1.0 - smoothstep(60.0, 220.0, dist)) * herbe;
		float nuage_l = smoothstep(0.50, 0.72, textureGrad(detail, nuv, nuv_dx, nuv_dy).a);
		loin *= 1.0 - vif * 0.24 * 0.55 * nuage_l;
	}
	if (banc == 4) {
		ALBEDO = vec3(0.0);
		EMISSION = vec3(0.25, 0.5, 0.15);
		sun_part = vec3(0.0);
	} else if (fond) {
		ALBEDO = vec3(0.0);
		// (la vase du fond, éclairée en moyenne : vue en biais près de la rive, le fond qu'on voit à travers
		// l'eau peu profonde est déjà plus loin que 2,5 m du bord)
		EMISSION = mix(srgb(MUD), srgb(vec3(0.42, 0.40, 0.28)), vif);
		sun_part = vec3(0.0);
	} else if (wl >= 1.0 && dist > 66.0) {
		// (calcul complet sauté seulement au-delà de 66 m : entre 62 et 66 m, il est fait mais pèse zéro)
		ALBEDO = vec3(0.0);
		EMISSION = loin;
		sun_part = vec3(0.0);
	} else {
	// Distance au bord du green (rectangle du green seulement)
	vec2 guv = (p - green_origin) / green_size;
	float gd = 99.0;
	if (guv.x > 0.0 && guv.y > 0.0 && guv.x < 1.0 && guv.y < 1.0) {
		gd = (bspline(green_tex, guv, vec2(textureSize(green_tex, 0))).r * 255.0 - 128.0) / green_scale;
	}
	vec2 muv = (p - map_origin) / map_size;
	// Hors de la carte : « loin de tout » (16 m), mais en fondu sur 3 m depuis son bord (un saut
	// brusque laissait une fine ligne claire le long du bord de la carte)
	vec2 msz = vec2(textureSize(map_tex, 0));
	float out_m = length(max(max(-muv, muv - 1.0), vec2(0.0)) * map_size);
	vec4 sd = vec4(16.0);
	if (out_m < 3.0) {
		// De près, B-spline lisse en pleine résolution ; au loin (au-delà de 60 m), une seule lecture dans les
		// mipmaps : quatre lectures de la grande carte par pixel saturaient la carte graphique du téléphone.
		vec2 cuv = clamp(muv, vec2(0.0), vec2(1.0));
		float lp = banc == 2 ? 1.0 : smoothstep(45.0, 60.0, dist);
		// Bien dans le green (plus de 2 m du bord), la carte des zones ne change rien : une seule lecture.
		// Vidéo du 26 déc. : en vue de putting, le green plein écran coûtait 17 à 19 ms par image.
		lp = gd < -2.0 ? 1.0 : lp;
		vec4 raw = vec4(0.0);
		// (28 déc., banc d'essai 8 : le sol coûte la moitié de l'image au départ) B-spline (4 lectures) seulement
		// jusqu'à 22 m ; plus loin, une lecture bilinéaire de la même carte précise : au-delà, la différence de
		// courbure des contours tient sous le pixel
		float lb = smoothstep(16.0, 22.0, dist);
		if (lp < 1.0 && lb < 1.0) {
			raw = bspline(map_tex, cuv, msz);
		}
		if (lp < 1.0 && lb > 0.0) {
			raw = mix(raw, texture(map_tex, cuv), lb);
		}
		if (lp > 0.0) {
			raw = mix(raw, textureGrad(map_loin, cuv, luv_dx, luv_dy), lp);
		}
		sd = mix((raw * 255.0 - 128.0) / map_scale, vec4(16.0), smoothstep(0.0, 3.0, out_m));
	}
	float fw = sd.r;
	float sand = sd.g;
	float water = sd.b;
	float other = sd.a;
	// Grain photo : gazon, brins et touffes du rough, sable (rapport à la teinte de la palette, 0 = neutre).
	// Au loin, les mipmaps ramènent le grain à 0 : seules les grandes taches restent.
	// (Les lectures dont l'effet est nul à cette distance sont sautées : banc 5 du 24 déc., le sol est ce qui
	// coûte le plus à la carte graphique du téléphone)
	float near_f = 1.0 - smoothstep(35.0, 120.0, dist);
	vec4 ph = vec4(0.0);
	if (near_f > 0.0 && banc != 1) {
		ph = texture(photo, p / photo_m) * 2.0 - 1.0;
	}
	float big = 0.5;
	float big2 = 0.5;
	if (banc != 1) {
		big = texture(detail, p / 41.0).a;
		big2 = texture(detail, p / 7.3 + 0.37).a;
	}
	// Tout près (sous le golfeur, autour de la balle) : le même scan, tourné et plus fin, par-dessus
	float close_f = 1.0 - smoothstep(3.0, 20.0, dist);
	// (style vif : coups de pinceau étirés dans le sens de la tonte)
	vec2 sens = normalize(axis_dir);
	vec2 uv2 = vif > 0.5 ? vec2(dot(p, vec2(-sens.y, sens.x)), dot(p, sens) * 0.20) / (photo_m * 0.34) : vec2(p.y, -p.x) / (photo_m * 0.37);
	close_f = mix(close_f, 1.0 - smoothstep(6.0, 42.0, dist), vif);
	vec4 ph2 = vec4(0.0);
	vec4 pn = vec4(0.0);
	if (dist < 45.0 && banc != 1) {
		ph2 = texture(photo, uv2 + 0.31) * 2.0 - 1.0;
		// Relief du scan (normale), au soleil : brins, creux, mottes
		pn = texture(photo_n, p / photo_m) * 2.0 - 1.0;
	}
	// Style vif : gazon peint (sol_dessin.py) ; herbe rase très douce, touffes franches dans le rough
	ph *= mix(vec4(1.0), vec4(0.60, 1.0, 1.0, 0.35), vif);
	ph2 *= mix(vec4(1.0), vec4(0.62, 0.0, 0.4, 0.3), vif);
	pn *= mix(vec4(1.0), vec4(0.35, 0.35, 1.0, 1.0), vif);

	// ---- les surfaces, de la plus large à la plus fine
	vec3 c = srgb(DEEP_ROUGH);
	float dg = length(vec2((p.x - green_c.x) / 1.4, p.y - green_c.y));
	// Rough : une bande de largeur fixe autour de l'allée, une ellipse autour du green, le devant du
	// départ. Bord net et rond (distance), l'herbe haute du gros rough fait une ombre le long du bord.
	vec2 dt = abs(p - tee);
	// Limite rough / gros rough : exactement celle du jeu (core/course.gd, rough_sd), nette et arrondie
	// (demande du 19 déc. : la pénalité change, la limite doit se lire ; coupes en courbes, jamais carrées)
	vec2 tq = vec2(dt.x, abs(p.y - 26.0)) - vec2(16.0 - 6.0, 34.0 - 6.0);
	float tee_box = length(max(tq, 0.0)) + min(max(tq.x, tq.y), 0.0) - 6.0;
	float rd = smin(smin(fw - 12.0, dg - 30.0, 8.0), tee_box, 8.0);
	float near_play = inside(rd, 0.05);
	c = mix(c, srgb(ROUGH), near_play);
	// Style vif : gros rough plus sombre, et l'herbe haute fait une ombre nette juste derrière la limite
	// Liserés nets : ombre de l'herbe haute (40 cm) côté gros rough, filet clair côté rough
	c *= 1.0 - vif * (1.0 - near_play) * (0.20 + 0.28 * edge_band(rd, 0.55, 0.02)); // (2 janv. : plus marqué)
	c *= 1.0 - 0.14 * (1.0 - smoothstep(0.0, 0.8, -rd)) * near_play * (1.0 - vif);
	c *= 1.0 + vif * 0.10 * edge_band(rd, -0.14, 0.02);
	float rough_tex = 1.0 + (ph.g * 1.1 + ph.a * 0.8) * near_f;
	c *= rough_tex;
	// Style vif : pointes dorées, pieds bleutés
	c *= mix(vec3(1.0), clamp(vec3(1.0 + ph.g * 0.6, 1.0 + ph.g * 0.1, 1.0 - ph.g * 0.8), 0.5, 1.5), vif * near_f);
	// 1re coupe : bande un peu plus claire autour de l'allée
	// Lignes de tonte nettes (vraie tondeuse), mais pas tirées au cordeau : quelques brins dépassent
	float cut1 = inside(fw - 1.7 + ph2.g * 0.05 * close_f * (1.0 - vif), mix(0.08, 0.02, vif));
	vec3 cut_c = srgb(FIRST_CUT) * (1.0 + (ph.r * 1.1 + ph.g * 0.5) * near_f);
	// Bord de tonte : l'herbe plus haute juste à l'extérieur fait une ombre (limite bien lisible)
	c *= 1.0 - 0.16 * mix(1.0 - smoothstep(0.0, 0.7, fw - 1.7), edge_band(fw - 1.7, 0.30, 0.02), vif) * step(1.7, fw);
	c = mix(c, cut_c, cut1);
	// Allée : bandes de tonte le long du jeu
	float fair = inside(fw, mix(0.06, 0.02, vif));
	vec2 ax = normalize(axis_dir);
	float across = dot(p - tee, vec2(-ax.y, ax.x));
	float st = stripes(across + 0.0, 9.0);
	// Style vif : comme du velours, les bandes s'éclairent ou s'assombrissent avec l'angle du regard
	float velours_a = cuisson ? 0.0 : clamp(dot(normalize(CAMERA_POSITION_WORLD.xz - p + vec2(1e-4)), -ax), -1.0, 1.0);
	// Bandes de tonte un peu moins marquées (lumière rasante sur l'herbe couchée, pas deux peintures)
	vec3 fair_c = mix(srgb(FAIRWAY_DARK), srgb(FAIRWAY_LIGHT), st * mix(0.26, 0.38 + 0.16 * velours_a, vif) + 0.5);
	// Style vif : tonte croisée (bandes en biais, plus discrètes), comme un allée soignée
	float biais = stripes(dot(p - tee, ax) * 0.94 + across * 0.34, 12.0);
	fair_c *= 1.0 + vif * 0.032 * biais;
	fair_c *= 1.0 + ph.r * 1.15 * near_f;
	c *= 1.0 - mix(0.12, 0.20, vif) * mix(1.0 - smoothstep(0.0, 0.45, fw), edge_band(fw, 0.32, 0.02), vif) * step(0.0, fw);
	// Style vif : rough nettement plus profond, première coupe plus claire, bord d'allée franc
	c *= 1.0 - vif * mix(0.21, -0.07, cut1);
	fair_c *= 1.0 + 0.05 * vif;
	// Style vif : un filet clair souligne le bord de l'allée (brins couchés par la tondeuse)
	fair_c *= 1.0 + vif * 0.22 * edge_band(fw, -0.26, 0.02);
	// (2 janv.) Bandes larges, lisibles de loin (les liserés fins passent sous le pixel) : l'herbe haute du gros
	// rough assombrit 2,5 m derrière sa limite, l'allée est bordée d'une ombre douce de 1,2 m côté rough
	c *= 1.0 - vif * 0.18 * (1.0 - near_play) * (1.0 - smoothstep(0.0, 2.5, rd));
	c *= 1.0 - vif * 0.10 * step(0.0, fw) * (1.0 - smoothstep(0.0, 1.2, fw));
	c = mix(c, fair_c, fair);
	// Départ : rectangle tondu ras, coins arrondis
	float tee_d = length(max(dt - vec2(3.4, 5.4), 0.0)) - 0.6;
	float tee_in = inside(tee_d, 0.05);
	vec3 tee_c = mix(srgb(FAIRWAY_DARK), srgb(FAIRWAY_LIGHT), stripes(across, 1.5) * mix(0.4, 0.1, vif) + 0.5) * (1.0 + ph.r * 1.1 * near_f);
	// Style vif : tertre plus clair, ceinturé d'une bande plus haute et plus foncée (bord net)
	tee_c *= 1.0 + 0.07 * vif;
	float tee_ring = inside(tee_d - 0.75, 0.05) * (1.0 - tee_in) * vif;
	c = mix(c, srgb(FIRST_CUT) * 0.92, tee_ring * 0.85);
	tee_c *= 1.0 + vif * 0.12 * edge_band(tee_d, -0.14, 0.02);
	c = mix(c, tee_c, tee_in);
	// Autres greens (autres trous) : comme un collet
	c = mix(c, srgb(COLLAR) * (1.0 + ph.r * near_f), inside(other, 0.05));
	// Le green et son collet
	float collar = inside(gd - collar_m, 0.04);
	float on_green = inside(gd, 0.03);
	vec3 col_c = srgb(COLLAR) * (1.0 + ph.r * 1.2 * near_f);
	c *= 1.0 - mix(0.14 * (1.0 - smoothstep(0.0, 0.5, gd - collar_m)), 0.22 * edge_band(gd - collar_m, 0.26, 0.02), vif) * step(collar_m, gd);
	c = mix(c, col_c, collar * (1.0 - on_green));
	// Collet : tondu en couronne autour du green (fines bandes qui le suivent)
	float ring_s = stripes(gd, 0.7);
	c = mix(c, c * (1.0 + mix(0.05, 0.02, vif) * ring_s), collar * (1.0 - on_green));
	// Style vif : collet net et plus profond, liseré clair de chaque côté ; le green ressort comme un tapis
	float col_in = collar * (1.0 - on_green) * vif;
	c *= 1.0 - 0.10 * col_in; // (2 janv. : 0,04 -> 0,10, le collet se lit mieux entre le green et l'allée)
	c *= 1.0 + col_in * 0.30 * edge_band(gd - collar_m, -0.12, 0.02);
	c *= 1.0 - col_in * 0.34 * edge_band(gd, 0.20, 0.02);
	float gs = stripes(dot(p - hole_pos, ax), 1.6);
	vec3 green_col = mix(srgb(GREEN_DARK), srgb(GREEN_LIGHT), gs * 0.5 + 0.5);
	if (vif > 0.0) {
		// Tonte en damier : bandes dans le sens du jeu et en travers (les bandes en travers, plus marquées,
		// donnent les distances) ; vert franc et lumineux, et un velours qui change avec l'angle du regard
		float gt = stripes(dot(p - hole_pos, vec2(-ax.y, ax.x)), 1.6);
		vec3 vue = normalize(CAMERA_POSITION_WORLD - wpos);
		float velours = clamp(dot(normalize(vue.xz + vec2(1e-4)), -ax), -1.0, 1.0);
		green_col = mix(srgb(GREEN_DARK), srgb(GREEN_LIGHT), 0.5 + gs * (0.40 + 0.12 * velours) + gt * 0.30);
		green_col *= vec3(1.10, 1.17, 1.02);
		green_col *= 1.0 + 0.24 * edge_band(gd, -0.15, 0.02);
		// Gazon usé et un peu plus clair autour de la coupe, ombre fine au bord du trou
		float dh = length(p - hole_pos);
		green_col *= 1.0 + 0.05 * (1.0 - smoothstep(0.3, 1.6, dh));
		green_col *= 1.0 - 0.35 * (1.0 - smoothstep(0.0, 0.022, dh - hole_r));
	}
	green_col *= 1.0 + ph.r * 0.6 * near_f;
	if (green_mode == 1) {
		vec2 suv = (p - green_origin) / green_size;
		float h = texture(slope_h, suv).r;
		green_col = ramp((floor(h / 0.0254) - n0) / nb) * mix(0.93, 1.0, gs * 0.5 + 0.5);
		// Style vif : lumière plus forte, donc couleurs posées plus profondes (sinon elles pâlissent et les paliers se confondent)
		green_col = mix(green_col, srgb(green_col) * 0.85, vif);
	} else if (green_mode == 2) {
		green_col *= texture(slope_shade, (p - green_origin) / green_size).r * 1.5;
	}
	c = mix(c, green_col, on_green);
	// Variations douces de la couleur de l'herbe (loin : grandes taches)
	float grass = 1.0 - inside(sand, 0.05);
	c *= mix(1.0, 1.0 + ((big - 0.5) * 0.65 + (big2 - 0.5) * 0.3) * mix(1.0, mix(0.55, 0.15, max(fair, tee_in)), vif), grass * (1.0 - on_green * 0.7));
	float blades = ph2.r * 1.3 + ph2.g * 0.6;
	c *= 1.0 + blades * close_f * grass * (1.0 - on_green * mix(0.6, 0.75, vif));
	// Pointes plus jaunes, creux plus bleutés : l'herbe n'est jamais d'un seul vert
	c *= mix(vec3(1.0), vec3(1.0 + blades * 0.25, 1.0, 1.0 - blades * 0.35), close_f * grass);
	// Sable : bord de la fosse irrégulier (l'herbe déborde en touffes de quelques cm), du sable
	// projeté sur l'herbe juste autour, la lèvre (herbe plus sombre au bord), puis le sable ratissé.
	// Style vif (demande du 21 déc. : « contour plus défini, clair et net ») : le bord suit la courbe
	// lisse de la fosse, sans effilochage ; un liseré d'herbe sombre dessine le contour, puis la lèvre
	// de gazon, bombée, accroche la lumière ; sous la lèvre, une coupe de terre franche et l'ombre de la berge.
	sand += (ph.a * 0.35 + ph.g * 0.25) * (1.0 - vif);
	// (en grains épars sur 30 cm, là où le scan montre de la terre entre les brins)
	float splash = (1.0 - smoothstep(0.0, 0.3, sand)) * step(0.0, sand) * clamp(-ph.g * 6.0 - ph2.g * 3.0, 0.0, 1.0);
	c = mix(c, srgb(SAND) * 0.85, splash * 0.5 * near_f * (1.0 - vif));
	float lip = (1.0 - smoothstep(0.0, 0.45, sand)) * step(0.0, sand);
	c *= 1.0 - 0.25 * lip * (1.0 - vif);
	if (vif > 0.0 && sand < 0.7) { // (seulement près du sable : le reste de l'écran ne paie rien)
		float trait = edge_band(sand, 0.17, 0.015); // liseré net, juste dehors
		float levre = edge_band(sand - 0.17, 0.42, 0.03); // gazon de la lèvre, juste après
		c *= 1.0 + vif * (0.17 * levre - 0.52 * trait);
	}
	float in_sand = inside(sand, mix(0.04, 0.012, vif));
	// Sous la lèvre, le sable est dans l'ombre de la bordure (côté soleil surtout) : la fosse a du creux
	float under = 1.0 - smoothstep(0.0, 1.4, -sand);
	vec3 sand_c = srgb(mix(SAND, vec3(0.90, 0.80, 0.60), vif)) * (1.0 + ph.b * mix(1.0, 0.45, vif) * near_f) * (1.0 - 0.28 * under * under);
	if (vif > 0.0) {
		// Râteau : sillons qui suivent le bord de la fosse, crêtes chaudes, creux plus froids ; puis la coupe de terre sous la lèvre
		float r = (sd.g + (big - 0.5) * 1.6) / 0.24;
		float net = (1.0 - smoothstep(0.22, 0.55, fwidth(r))) * smoothstep(0.25, 0.7, -sand);
		float s1 = sin(r * 6.2832) + 0.35 * sin(r * 12.566 + 0.9);
		sand_c *= 1.0 + vif * net * s1 * vec3(0.075, 0.085, 0.11);
		// Coupe de terre : bande franche de 14 cm (bords nets à toute distance), puis la face de sable
		// sous la berge, plus sombre et plus chaude, qui s'éclaircit vers le fond
		float coupe = sand > -1.0 ? edge_band(sand, -0.14, 0.012) : 0.0;
		sand_c *= mix(vec3(1.0), vec3(0.80, 0.76, 0.70), vif * (1.0 - smoothstep(0.14, 0.9, -sand)) * (1.0 - coupe));
		sand_c = mix(sand_c, srgb(vec3(0.50, 0.37, 0.23)) * (1.0 + ph.b * 0.5), vif * 0.9 * coupe);
	}
	c = mix(c, sand_c, in_sand);
	// Fond de l'eau : vase sombre (l'eau, transparente au bord, est un plan au-dessus)
	// Berge : une lisière nette d'herbe sombre et mouillée le long de l'eau (on voit exactement où
	// l'eau commence), puis la vase sous l'eau
	float bank = inside(water - 0.55, 0.03) * (1.0 - inside(water, 0.03));
	c = mix(c, c * vec3(0.55, 0.58, 0.48), bank * (1.0 - vif));
	if (vif > 0.0) {
		// Berge dessinée : herbe haute plus sombre, au bord festonné, puis une lèvre de terre chaude
		float fest = (big2 - 0.5) * 1.1 + (texture(detail, p / 2.3).a - 0.5) * 0.7;
		c *= 1.0 - 0.26 * inside(water - 1.7 - fest, 0.10) * vif;
		vec3 terre = mix(srgb(vec3(0.33, 0.24, 0.15)), srgb(vec3(0.56, 0.43, 0.28)), smoothstep(0.0, 0.45, water));
		c = mix(c, terre, inside(water - 0.42 - fest * 0.22, 0.04) * vif);
	}
	c = mix(c, mix(srgb(MUD), srgb(vec3(0.42, 0.40, 0.28)), vif), inside(water, 0.03));

	// Finition Blender : fondu sur 2 m au bord de la carte cuite (pas de couture)
	vec2 buv = (p - baked_origin) / baked_size;
	float bk_edge = min(min(buv.x, 1.0 - buv.x) * baked_size.x, min(buv.y, 1.0 - buv.y) * baked_size.y);
	float bk = use_baked ? smoothstep(0.0, 2.0, bk_edge) : 0.0;
	vec3 cuite = vec3(1.0, 1.0, 0.0);
	if (bk > 0.0) {
		c *= mix(vec3(1.0), texture(baked_tint, buv).rgb * 2.0, bk * (1.0 - on_green) * (1.0 - 0.85 * vif));
		cuite = texture(baked_light, buv).rgb;
	}

	if (vif > 0.0) {
		// Herbe aux couleurs franches et chaudes, grandes nuances douces (comme peintes)
		float gw = grass * vif;
		vec3 vc = mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, 1.05) * vec3(0.93, 0.99, 0.95);
		vc *= 1.0 + ((big - 0.5) * 0.35 + (big2 - 0.5) * 0.12) * mix(1.0, 0.35, fair);
		// Rough : larges plages plus dorées ou plus bleutées, comme des coups de pinceau
		vec3 plage = mix(vec3(0.90, 1.0, 1.10), vec3(1.16, 1.05, 0.80), smoothstep(0.30, 0.70, texture(detail, p / 23.0 + 0.11).a));
		vc *= mix(plage, vec3(1.0), max(max(fair, tee_in), max(on_green, collar)));
		// Velours de l'herbe : elle s'éclaire au ras du regard et sur la crête des bosses
		float ras = cuisson ? 0.0 : 1.0 - max(dot(normalize(wnrm), normalize(CAMERA_POSITION_WORLD - wpos)), 0.0);
		vc *= 1.0 + vec3(0.30, 0.26, 0.10) * pow(ras, 4.0) * (1.0 - smoothstep(60.0, 220.0, dist)) * (green_mode == 0 ? 1.0 : 1.0 - on_green); // couleurs de lecture intactes
		c = mix(c, max(vc, vec3(0.0)), gw);
		// Tapis d'aiguilles sous les grands pins (canal bleu de la lumière cuite, tools/parcours/paille.py)
		c = mix(c, srgb(vec3(0.54, 0.37, 0.22)) * (0.76 + 0.36 * big2 + 0.45 * ph.g), cuite.b * bk);
	}

	// ---- la lumière
	vec3 base = vec3(1.0);
	sun_part = vec3(0.0);
	if (banc != 3) {
	vec2 suv2 = (p - shade_origin) / shade_size;
	vec2 sh = vec2(1.0);
	float sunlit = 1.0;
	if (bk < 1.0) { // (sous la lumière cuite, la carte d'ombre et son motif ne comptent plus)
		if (suv2.x > 0.0 && suv2.y > 0.0 && suv2.x < 1.0 && suv2.y < 1.0) {
			sh = texture(shade_tex, suv2).rg; // déjà flou : le bilinéaire suffit
		}
		sunlit = clamp((sh.r - 0.46) / 0.54, 0.0, 1.0); // la carte garde 46 % dans l'ombre (make_shade.py) : ici, ombre franche
		// (2 janv.) Au bord de la carte d'ombre, l'ombre s'efface sur 12 m au lieu de s'arrêter net (trou 4, vue du dessus)
		vec2 bord_m = min(suv2, 1.0 - suv2) * shade_size;
		float dans_carte = smoothstep(0.0, 12.0, min(bord_m.x, bord_m.y));
		sunlit = mix(1.0, sunlit, dans_carte);
		sh.g = mix(1.0, sh.g, dans_carte);
		// Ombre des arbres découpée par le feuillage : la carte (floue, 1 pixel = plusieurs dizaines de cm)
		// donne la part de soleil ; un motif de feuillage (taches de 0,5 à 2 m) la tranche en taches nettes,
		// avec des trouées de soleil sous les couronnes. Bord franc, comme une vraie ombre d'arbre au soleil.
		float leaf = texture(detail, p / 3.1 + 0.53).a * 0.6 + texture(detail, p / 1.3 + 0.17).a * 0.4;
		sunlit = smoothstep(0.42, 0.58, sunlit + (leaf - 0.5) * 0.9 * (1.0 - abs(sunlit * 2.0 - 1.0) * 0.6));
	}
	if (bk > 0.0) {
		// Trou fini dans Blender : ombres des vrais arbres (feuilles comprises) et part du ciel, cuites
		vec2 lb = cuite.rg;
		sunlit = mix(sunlit, lb.r, bk);
		sh.g = mix(sh.g, lb.g, bk);
	}
	vec3 n = normalize(wnrm);
	// Dans le sable, la pente des faces est accentuée : une face à l'ombre, l'autre au soleil
	n = normalize(mix(n, vec3(n.x * 2.6, n.y, n.z * 2.6), in_sand));
	// Relief photo de l'herbe (gazon ras ou rough), de près seulement : les brins et les mottes
	// accrochent le soleil. Plus doux sur le green, pour ne pas brouiller la lecture des pentes.
	float rough_w = near_play * (1.0 - clamp(cut1 + collar + tee_in + inside(other, 0.05), 0.0, 1.0));
	vec2 gxy = mix(pn.rg, pn.ba, rough_w);
	float nk = (1.0 - smoothstep(12.0, 45.0, dist)) * grass * (1.0 - in_sand) * mix(1.0, 0.35, on_green);
	// Style vif : sur le green et l'allée, les pentes accrochent un peu plus la lumière (on les lit mieux)
	n = normalize(mix(n, vec3(n.x * 1.7, n.y, n.z * 1.7), vif * max(on_green, fair * 0.6) * (1.0 - in_sand)));
	vec3 nu = n + vec3(gxy.x, 0.0, -gxy.y) * mix(1.2, 2.6, vif) * nk;
	n = normalize(nu);
	// Soleil avec la normale non normalisée : en moyenne, le relief n'assombrit pas l'herbe
	float ndl = max(dot(nu, SUN_DIR), 0.0);
	float ao = sh.g;
	// Un peu moins de ciel, un peu plus de soleil : les bosses et les pentes se lisent mieux
	// Ciel plus faible, soleil plus fort : ombres franches (arbres, golfeur) et relief lisible
	// Ombres d'un jour de soleil : le ciel éclaire encore bien l'ombre (environ 1/3 du plein soleil)
	base = sky_light(n) * mix(0.8, 1.0, ao) * 0.92 + SUN_COL * ndl * 1.4 * SHADOW_FLOOR;
	sun_part = SUN_COL * ndl * 1.4 * (1.0 - SHADOW_FLOOR) * sunlit;
	// Style vif : l'ombre reste claire et bleutée (ciel plus fort), jamais un trou noir
	// Style vif : soleil franc et ciel plus faible (ombres nettes, golfeur compris), ombre bleutée
	base *= mix(vec3(1.0), vec3(0.62, 0.68, 0.86), vif);
	// Sable à l'ombre : beige chaud (le sable clair se renvoie la lumière), pas gris
	base *= mix(vec3(1.0), vec3(1.34, 1.16, 0.92), vif * in_sand);
	sun_part *= 1.0 + 0.3 * vif;
	// Ombres de nuages, très douces, qui traversent lentement le trou (presque rien sur le green : on y lit les pentes)
	float nuage = cuisson ? 0.0 : smoothstep(0.50, 0.72, texture(detail, p / 310.0 + vec2(TIME * 0.0035, TIME * 0.0016)).a);
	sun_part *= 1.0 - vif * 0.24 * nuage * (1.0 - 0.75 * on_green);
	}
	// (2 janv.) Relief lisible à toute distance, sans lecture de plus : les pentes un peu plus sombres et plus
	// froides que le plat (les bosses et les cuvettes se dessinent), le sable à part
	float pente = 1.0 - smoothstep(0.965, 0.9985, normalize(wnrm).y);
	c *= mix(vec3(1.0), vec3(0.80, 0.86, 0.97), pente * vif * (1.0 - in_sand) * (1.0 - inside(water, 0.03)));
	ALBEDO = c;
	EMISSION = c * base;
	if (cuisson) {
		// L'image garde la couleur finale (soleil compris), à moitié pour ne pas saturer les 8 bits
		EMISSION = c * (base + sun_part) * 0.5;
		ALBEDO = vec3(0.0);
		sun_part = vec3(0.0);
	}
	}
	// Raccord sans branche (mix) ; au-delà de 62 m, rien du calcul complet ne passe, même une valeur invalide
	float wk = clamp(wl, 0.0, 1.0);
	float vk = wk >= 1.0 ? 0.0 : 1.0 - wk;
	ALBEDO = wk >= 1.0 ? vec3(0.0) : ALBEDO * vk;
	sun_part = wk >= 1.0 ? vec3(0.0) : sun_part * vk;
	EMISSION = wk >= 1.0 ? loin : EMISSION * vk + loin * wk;
	ombre_w = 1.0 - smoothstep(14.0, 18.0, dist);
	if (diag == 4 && !cuisson) {
		vec3 t = tuile_allegee > 0.5 ? vec3(1.0, 0.15, 0.1) : vec3(0.1, 0.3, 1.0);
		EMISSION = mix(EMISSION, t * 0.6, 0.45);
		ALBEDO *= 0.55;
	}
	ROUGHNESS = 1.0;
}

void light() {
	// Seul le soleil éclaire; ATTENUATION porte l'ombre des objets proches (masque d'ombre du soleil)
	DIFFUSE_LIGHT += sun_part * mix(1.0, ATTENUATION, ombre_w);
}
