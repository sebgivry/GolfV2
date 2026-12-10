shader_type spatial;
// Arbre lointain : une seule image (assets/arbres/lointains.png, précalculée avec les vrais bouquets,
// tools/make_impostors.gd), tournée vers la caméra autour de l'axe vertical. Près de lod0..lod1, fondu
// pointilliste avec l'arbre en bouquets (foliage.gdshader) : jamais d'arbre qui « saute ».
// INSTANCE_CUSTOM.y : hauteur du centre de la couronne ; .w : case de l'atlas.
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float lod0 = 130.0;
uniform float lod1 = 160.0;

varying float lod_f;

void vertex() {
	vec3 foot = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 cc = (VIEW_MATRIX * vec4(foot + vec3(0.0, INSTANCE_CUSTOM.y, 0.0), 1.0)).xyz;
	lod_f = smoothstep(lod0, lod1, length(cc));
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	// Face à la caméra, debout (rotation autour de la verticale seulement)
	vec3 to_cam = CAMERA_POSITION_WORLD - foot;
	vec3 side = normalize(vec3(to_cam.z, 0.0, -to_cam.x) + vec3(1e-4, 0.0, 0.0));
	vec3 w = foot + side * VERTEX.x * sx + vec3(0.0, VERTEX.y * sy, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	if (lod_f <= 0.0) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	}
	float cell = INSTANCE_CUSTOM.w;
	UV = (vec2(mod(cell, 4.0), floor(cell / 4.0)) + UV) / vec2(4.0, 2.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	if (fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) >= lod_f) {
		discard;
	}
	vec4 col = texture(atlas, UV);
	float lod = textureQueryLod(atlas, UV * vec2(textureSize(atlas, 0))).y;
	col.a = clamp(col.a * (1.0 + max(lod - 1.0, 0.0) * 0.3), 0.0, 1.0);
	ALBEDO = col.rgb;
	ALPHA = col.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(atlas, 0));
}
