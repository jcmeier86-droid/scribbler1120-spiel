// Scribbler1120 – Tuschekontur (Inverted Hull)
// Wird als „next_pass“ an ein Material gehängt: dunkle, leicht unruhige Kontur,
// die in der Ferne nicht verschwindet.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.118, 0.118, 0.11, 1.0);
uniform float width = 0.034;
uniform float wobble = 0.35;

float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }

void vertex() {
	float dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float w = width * (1.0 - wobble * 0.5 + wobble * hash(floor(VERTEX * 3.0)));
	VERTEX += NORMAL * w * clamp(dist / 14.0, 0.6, 4.0);
}

void fragment() {
	ALBEDO = ink.rgb;
}
