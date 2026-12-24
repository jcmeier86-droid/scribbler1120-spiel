// Scribbler1120 – gemeinsamer Kern der Tusche-Aquarell-Shader („Living Sketchbook“)
// Gezeichnete Kachel, harte Licht-Schatten-Kante, Schraffur im Schatten, Aquarell-Wolken, Papierkorn.
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool use_texture = false;
uniform float tile_m = 0.0;                // > 0: Kachel liegt in Weltmetern auf (Pflaster, Mauer, Gras)
uniform vec4 ink : source_color = vec4(0.118, 0.118, 0.110, 1.0);
uniform float hatch_strength : hint_range(0.0, 1.0) = 0.3;
uniform float hatch_spacing = 7.0;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.035;
uniform float watercolor : hint_range(0.0, 0.5) = 0.12;
uniform float stripes = 0.0;               // Reihen (Bretter, Treppen)
uniform float shade_floor : hint_range(0.0, 1.0) = 0.5;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = albedo.rgb * COLOR.rgb;
	if (use_texture) {
		vec2 uv = UV;
		if (tile_m > 0.0) {
			vec3 an = abs(wnrm);
			if (an.y > max(an.x, an.z)) { uv = wpos.xz / tile_m; }
			else {
				// entlang der Wand, auch bei schräg stehenden Mauern
				vec2 t = normalize(vec2(-wnrm.z, wnrm.x) + vec2(1e-5));
				uv = vec2(dot(wpos.xz, t), -wpos.y) / tile_m;
			}
		}
		vec4 tx = texture(albedo_tex, uv);
		c *= tx.rgb;
#ifdef CUTOUT
		ALPHA = tx.a;
		ALPHA_SCISSOR_THRESHOLD = 0.5;
#endif
	}
	if (watercolor > 0.0) {
		vec2 q = wpos.xz * 0.11 + vec2(wpos.y * 0.31, -wpos.y * 0.17);
		float w = noise(q) * 0.65 + noise(q * 3.1) * 0.35;
		c *= 1.0 - watercolor + 2.0 * watercolor * w;
	}
	if (stripes > 0.0) {
		float s = fract(wpos.y / stripes);
		if (s < 0.12) { c = mix(c, ink.rgb, 0.55); }
	}
	float gr = hash(floor(FRAGCOORD.xy / 2.0));
	ALBEDO = c * (1.0 - grain_strength + grain_strength * gr);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.05, 0.13, ndl) * smoothstep(0.35, 0.65, ATTENUATION);
	// Schraffur nur im Schatten, zweite Lage auf abgewandten Flächen
	float h1 = step(0.8, fract((FRAGCOORD.x + FRAGCOORD.y) / hatch_spacing));
	float h2 = step(0.84, fract((FRAGCOORD.x - FRAGCOORD.y) / (hatch_spacing * 1.3))) * step(ndl, -0.2);
	float hatch = max(h1, h2) * (1.0 - lit) * hatch_strength;
	vec3 shade = vec3(shade_floor * 0.94, shade_floor * 0.97, shade_floor * 1.1);
	DIFFUSE_LIGHT += mix(shade, vec3(1.0), lit) * (1.0 - hatch) * LIGHT_COLOR / PI;
}
