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
	vec2 r1 = vec2(texture(detail, p / 9.0 + vec2(TIME * 0.012, 0.0)).a, texture(detail, p / 7.0 + vec2(0.0, TIME * 0.015)).a);
	vec2 r2 = vec2(texture(detail, p / 2.3 - vec2(TIME * 0.03, TIME * 0.02)).r, texture(detail, p / 2.9 + vec2(TIME * 0.025, 0.0)).r);
	vec3 n = normalize(vec3((r1.x - 0.5) * 0.25 + (r2.x - 0.5) * 0.35, 1.0, (r1.y - 0.5) * 0.25 + (r2.y - 0.5) * 0.35));
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	float fres = 0.04 + 0.96 * pow(1.0 - max(dot(n, v), 0.0), 5.0);
	vec3 deep = srgb(vec3(0.06, 0.20, 0.30));
	vec3 sky = srgb(mix(vec3(0.62, 0.78, 0.90), vec3(0.36, 0.60, 0.86), clamp(reflect(-v, n).y * 2.0, 0.0, 1.0)));
	vec3 c = mix(deep, sky, clamp(fres * 1.2, 0.0, 0.6));
	float spec = pow(max(dot(reflect(-SUN_DIR, n), v), 0.0), 180.0);
	// Éclats du soleil : de près seulement (au loin, ils fourmillent en points blancs)
	c += SUN_COL * spec * 2.5 * (1.0 - smoothstep(60.0, 220.0, length(CAMERA_POSITION_WORLD - wpos)));
	// Bord net (fondu d'un pixel seulement) : on sait exactement où l'eau commence. Juste à
	// l'intérieur, un liseré clair (le ciel qui se reflète au ras de la berge) souligne la ligne d'eau.
	float e = max(fwidth(d), 0.01);
	float edge = 1.0 - smoothstep(-e, e, d);
	float rim = 1.0 - smoothstep(0.0, 0.3, -d);
	c = mix(c, srgb(vec3(0.78, 0.88, 0.92)), rim * 0.45);
	ALBEDO = c;
	ALPHA = edge * 0.96;
}
