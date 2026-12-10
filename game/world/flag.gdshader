shader_type spatial;
render_mode cull_disabled;
// Fanion qui flotte : plus on s'éloigne du bâton, plus il bouge.

uniform vec4 color : source_color = vec4(0.85, 0.21, 0.16, 1.0);

void vertex() {
	float x = VERTEX.x;
	VERTEX.z += sin(x * 9.0 - TIME * 3.8) * 0.045 * x / 0.5 + sin(TIME * 1.1) * 0.02 * x;
}

void fragment() {
	ALBEDO = color.rgb;
	ROUGHNESS = 0.8;
}
