shader_type spatial;
// Traînée de la balle : ruban au bord doux, cœur clair et bords dorés, qui s'efface vers le départ.
// UV.x : en travers du ruban (0 à 1). COLOR.a : opacité le long du vol.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 core_col : source_color = vec3(1.0, 0.98, 0.9);
uniform vec3 edge_col : source_color = vec3(1.0, 0.78, 0.3);

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.0, 0.45, x);
	float soft = 1.0 - smoothstep(0.25, 1.0, x);
	ALBEDO = mix(edge_col, core_col, core);
	ALPHA = COLOR.a * soft * (0.55 + 0.45 * core);
}
