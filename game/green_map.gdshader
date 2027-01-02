shader_type canvas_item;
// Carte des pentes du green (game/green_map.gd) : bleu = bas, rouge = haut, un trait fin tous les 2 cm.
// Les couleurs couvrent la partie affichée, pas tout le green : la pente autour du putt se lit mieux.
uniform sampler2D heights : filter_linear, repeat_disable; // altitude (m)
uniform sampler2D edges : filter_linear, repeat_disable; // distance au bord du green (négative dedans)
uniform vec2 green_size; // rectangle couvert par les deux images (m)
uniform vec2 center; // point du green au milieu de la carte
uniform vec2 up; // direction du haut de la carte
uniform float scale = 50.0; // pixels par mètre
uniform vec2 px = vec2(400.0, 300.0); // taille de la carte
uniform float lo = 0.0;
uniform float span = 0.1;

vec3 ramp(float t) { // les mêmes teintes que la vue du dessus (terrain.gdshader)
	t = clamp(t, 0.0, 1.0) * 5.0;
	vec3 c = mix(vec3(0.165, 0.357, 0.843), vec3(0.122, 0.710, 0.788), clamp(t, 0.0, 1.0));
	c = mix(c, vec3(0.235, 0.769, 0.353), clamp(t - 1.0, 0.0, 1.0));
	c = mix(c, vec3(0.949, 0.824, 0.188), clamp(t - 2.0, 0.0, 1.0));
	c = mix(c, vec3(0.949, 0.541, 0.180), clamp(t - 3.0, 0.0, 1.0));
	return mix(c, vec3(0.878, 0.224, 0.243), clamp(t - 4.0, 0.0, 1.0));
}

void fragment() {
	vec2 d = (UV - 0.5) * px / scale;
	vec2 p = center + vec2(-up.y, up.x) * d.x - up * d.y;
	vec2 uv = p / green_size;
	float h = texture(heights, uv).r;
	vec3 c = ramp((h - lo) / span);
	float k = h / 0.02;
	float w = max(fwidth(k), 1e-4);
	float line = 1.0 - smoothstep(0.3, 1.3, abs(fract(k - 0.5) - 0.5) / w);
	c *= 1.0 - 0.13 * line * (1.0 - smoothstep(0.2, 0.5, w)); // traits trop serrés : effacés
	float e = texture(edges, uv).r;
	float inside = step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
	float aa = max(fwidth(e), 1e-4);
	c = mix(vec3(0.11, 0.29, 0.13), c, (1.0 - smoothstep(-aa, aa, e)) * inside);
	// Coins ronds
	vec2 q = abs(UV - 0.5) * px - px * 0.5 + 30.0;
	float r = length(max(q, 0.0)) - 30.0;
	COLOR = vec4(c, 1.0 - smoothstep(-1.0, 1.0, r));
}
