shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// آب موج‌دار — موج‌ها کاملاً در شیدر با ریاضی ساخته می‌شوند.
uniform vec3 shallow_color : source_color = vec3(0.28, 0.78, 0.86);
uniform vec3 deep_color : source_color = vec3(0.04, 0.32, 0.55);
uniform float wave_speed = 1.0;
uniform float wave_height : hint_range(0.0, 1.0) = 1.0;

varying float v_height;

float wave(vec2 p, float t) {
	return sin(p.x * 0.55 + t * 1.6) * 0.14
		+ sin(p.y * 0.47 - t * 1.15) * 0.11
		+ sin((p.x + p.y) * 0.31 + t * 0.85) * 0.08;
}

void vertex() {
	float t = TIME * wave_speed;
	float h = wave(VERTEX.xz, t) * wave_height;
	VERTEX.y += h;
	v_height = h;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	float crest = clamp(v_height * 3.0 + 0.5, 0.0, 1.0);
	vec3 col = mix(deep_color, shallow_color, crest);
	col = mix(col, vec3(0.92, 0.98, 1.0), fres * 0.75);
	ALBEDO = col;
	ROUGHNESS = 0.1;
	METALLIC = 0.06;
	ALPHA = 0.84;
}
