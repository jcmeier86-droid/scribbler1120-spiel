// Scribbler1120 – Figur aus der Werkstatt: flache Aquarellfarbe mit zwei Tönen und Schraffur im Schatten.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

varying vec3 welt_normal;

void vertex() {
	welt_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(welt_normal) * (FRONT_FACING ? 1.0 : -1.0);
	float licht = dot(n, normalize(vec3(0.45, 0.75, 0.4)));
	vec3 farbe = COLOR.rgb;
	float schatten = 1.0 - smoothstep(-0.15, 0.15, licht);
	float strich = step(0.72, fract((FRAGCOORD.x + FRAGCOORD.y) / 7.0));
	ALBEDO = farbe * mix(1.12, 0.62, schatten) * (1.0 - 0.35 * schatten * strich);
}
