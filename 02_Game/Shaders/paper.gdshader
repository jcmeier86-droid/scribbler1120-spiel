// Scribbler1120 – Papierwirkung über dem ganzen Bild
shader_type canvas_item;
uniform float strength : hint_range(0.0, 0.4) = 0.2;
uniform vec4 paper : source_color = vec4(0.98, 0.976, 0.965, 1.0);

uniform sampler2D korn : repeat_enable, filter_nearest;      // fertig gezeichnetes Papierkorn (papier.png)

void fragment() {
	COLOR = vec4(paper.rgb * texture(korn, FRAGCOORD.xy / 512.0).r, strength);
}
