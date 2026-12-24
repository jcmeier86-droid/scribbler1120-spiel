// Scribbler1120 – der gezeichnete Schreiberling: steht immer aufrecht zur Kamera
// und geht als Legetrick-Figur (Beine heben sich abwechselnd, Rock und Arme schwingen).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D figur : source_color, filter_linear_mipmap, repeat_disable;
uniform float phase = 0.0;
uniform float gang = 0.0;      // 0 steht, 1 geht
uniform float sprung = 0.0;    // 0 am Boden, 1 in der Luft
uniform float flip = 1.0;

void vertex() {
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 fwd = normalize(cross(right, vec3(0.0, 1.0, 0.0)));
	mat4 m = mat4(vec4(right, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(-fwd, 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
}

void fragment() {
	vec2 uv = UV;
	if (flip < 0.0) { uv.x = 1.0 - uv.x; }
	float s = sin(phase) * gang;
	float below = smoothstep(0.70, 0.82, uv.y);
	bool left = uv.x < 0.45;
	float lift = max(0.0, left ? s : -s) * 0.055;
	lift = max(lift, sprung * (left ? 0.05 : 0.02));
	uv.y += lift * below;
	uv.x += s * 0.014 * smoothstep(0.38, 0.70, uv.y) * (1.0 - below);
	vec4 t = texture(figur, uv);
	if (uv.y > 1.0) { discard; }
	ALBEDO = t.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
