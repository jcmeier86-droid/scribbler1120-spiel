// Scribbler1120 – der gezeichnete Schreiberling als Legetrick-Figur: steht immer aufrecht zur Kamera
// (Rück-, Vorder- oder Seitenansicht wählt schreiberling_figur.gd),
// die ausgeschnittenen Teile der Originalzeichnung bewegen sich um ihre Gelenke.
// UV2.x = Nummer des Teils, UV2.y = Ebene (hinten nach vorn)
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D figur : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 haltung[8];       // je Teil: Verschiebung x/y (m), Drehung, Streckung in der Höhe (0 = unsichtbar)
uniform vec2 gelenk[8];        // Drehpunkt je Teil (m)
uniform float schwung = 0.0;   // Rocksaum schwingt seitlich (m)
uniform float flip = 1.0;
uniform vec3 jacke : source_color = vec3(0.1, 0.18, 0.38);
uniform float umfaerben = 0.0; // 1: Rock in der Farbe „jacke“ (Mitspieler)

void vertex() {
	int teil = int(UV2.x + 0.5);
	vec4 h = haltung[teil];
	vec2 p = VERTEX.xy - gelenk[teil];
	p.y *= h.w;
	if (h.w <= 0.0) { p = vec2(0.0); }
	p = vec2(p.x * cos(h.z) - p.y * sin(h.z), p.x * sin(h.z) + p.y * cos(h.z)) + gelenk[teil] + h.xy;
	if (teil == 4) {
		float tief = clamp((1.1 - VERTEX.y) / 0.6, 0.0, 1.0);
		p.x += schwung * tief * tief;
	}
	p.x *= flip;
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 vorn = normalize(cross(right, vec3(0.0, 1.0, 0.0)));
	VERTEX = vec3(p, -UV2.y * 0.012);
	mat4 m = mat4(vec4(right, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(-vorn, 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
}

void fragment() {
	vec4 t = texture(figur, UV);
	float blau = smoothstep(0.03, 0.12, t.b - max(t.r, t.g)) * umfaerben;
	ALBEDO = COLOR.rgb * mix(t.rgb, jacke * (t.b / 0.38), blau);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
