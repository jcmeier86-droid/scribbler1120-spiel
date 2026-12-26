// Tuschekontur: die Rückseiten ein Stück nach außen geschoben.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform float breite = 0.013;

void vertex() {
	VERTEX += NORMAL * breite;
}

void fragment() {
	ALBEDO = vec3(0.013, 0.013, 0.012);
}
