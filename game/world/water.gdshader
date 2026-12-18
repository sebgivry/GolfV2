shader_type spatial;
// Plan d'eau : bleu-vert profond, reflet du ciel plus fort en rasant (Fresnel), petites rides qui
// bougent, éclat du soleil. Le bord suit la carte de l'eau (la même que la physique) et se fond dans la berge.
render_mode unshaded, shadows_disabled, depth_draw_always, blend_mix;

#include "res://game/world/look.gdshaderinc"

uniform sampler2D map_tex : filter_linear, repeat_disable; // carte précise (demi-flottants)
uniform vec2 map_origin;
uniform vec2 map_size;
uniform float map_scale = 8.0;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	// Même bord que le sol (même lissage de la carte) : la ligne d'eau tombe exactement sur la berge
	float d = (bspline(map_tex, (p - map_origin) / map_size, vec2(textureSize(map_tex, 0))).b * 255.0 - 128.0) / map_scale;
	float dist = length(CAMERA_POSITION_WORLD - wpos);
	// Rides en trois échelles, tournées l'une par rapport à l'autre (pas de motif qui se répète), plus
	// calmes au loin
	vec2 q = vec2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8);
	vec2 r1 = vec2(texture(detail, p / 13.0 + vec2(TIME * 0.010, 0.0)).a, texture(detail, q / 9.5 + vec2(0.0, TIME * 0.012)).a);
	vec2 r2 = vec2(texture(detail, q / 3.1 - vec2(TIME * 0.026, TIME * 0.017)).r, texture(detail, p / 2.2 + vec2(TIME * 0.021, 0.0)).r);
	vec2 r3 = vec2(texture(detail, p / 0.9 + vec2(0.0, TIME * 0.05)).r, texture(detail, q / 0.7 - vec2(TIME * 0.04, 0.0)).r);
	float calm = 1.0 - 0.6 * smoothstep(30.0, 200.0, dist);
	vec2 slope = ((r1 - 0.5) * 0.20 + (r2 - 0.5) * 0.22 + (r3 - 0.5) * 0.08 * (1.0 - smoothstep(10.0, 40.0, dist))) * calm;
	vec3 n = normalize(vec3(slope.x, 1.0, slope.y));
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	vec3 r = reflect(-v, n);
	// Eau d'étang : un peu de reflet même vue d'en haut (0,12), le ciel au complet en rasant
	float fres = 0.12 + 0.88 * pow(1.0 - max(dot(n, v), 0.0), 4.0);
	vec3 deep = srgb(vec3(0.07, 0.19, 0.19));
	// Ce qui se reflète : le ciel (nuages compris), et la lisière d'arbres au ras de l'horizon
	float ry = max(r.y, 0.0);
	vec3 sky = srgb(mix(vec3(0.70, 0.82, 0.92), vec3(0.36, 0.58, 0.86), clamp(ry * 2.2, 0.0, 1.0)));
	vec2 cuv = r.xz / max(ry, 0.12) * 0.09 + vec2(TIME * 0.002, 0.0);
	float cloud = smoothstep(0.55, 0.8, texture(detail, cuv).a);
	sky = mix(sky, srgb(vec3(0.86, 0.90, 0.94)), cloud * 0.25 * smoothstep(0.08, 0.3, ry));
	float trees = 1.0 - smoothstep(0.03, 0.16, ry);
	sky = mix(sky, srgb(vec3(0.16, 0.27, 0.12)), trees * 0.85);
	vec3 c = mix(deep, sky, clamp(fres, 0.0, 0.85));
	float spec = pow(max(dot(reflect(-SUN_DIR, n), v), 0.0), 220.0);
	// Éclats du soleil : de près seulement (au loin, ils fourmillent en points blancs)
	c += SUN_COL * spec * 2.5 * (1.0 - smoothstep(60.0, 220.0, dist));
	// Bord net (fondu d'un pixel seulement) : on sait exactement où l'eau commence. Juste à
	// l'intérieur, un liseré clair (le ciel qui se reflète au ras de la berge) souligne la ligne d'eau.
	float e = max(fwidth(d), 0.01);
	float edge = 1.0 - smoothstep(-e, e, d);
	float rim = 1.0 - smoothstep(0.0, 0.8, -d);
	// Berge : l'eau se fonce au ras du bord (ombre de la rive, fond vaseux), pas de liseré blanc
	c = mix(c, srgb(vec3(0.16, 0.22, 0.15)), rim * 0.55);
	ALBEDO = c;
	// Près de la berge, l'eau est peu profonde : on devine le fond
	ALPHA = edge * mix(0.62, 0.97, smoothstep(0.0, 2.5, -d));
}
