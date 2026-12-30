shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// Fangkegel der Mantis: durchscheinender Kegel mit dünnen, nach unten laufenden Ringen.

uniform float on = 0.0;
uniform float fade = 1.0;
uniform float len = 20.0;
uniform float apex = 0.1;   // halbe Breite an der Spitze, relativ zur halben Breite unten

void fragment() {
	float v = UV.y;
	float x = abs(UV.x - 0.5) * 2.0 / mix(apex, 1.0, v);
	float inside = smoothstep(1.0, 0.92, x);
	float fall = 1.0 - v;
	float body = mix(0.10, 0.30, on) * fall;
	float edge = smoothstep(0.7, 1.0, x) * fall * mix(0.25, 0.8, on);
	// Ringe sind in der Mitte leicht durchgebogen, damit der Kegel rund wirkt
	float s = (v + (1.0 - x * x) * 0.012) * len * 0.3 - TIME * 2.2;
	float ring = smoothstep(0.09, 0.0, abs(fract(s) - 0.5)) * on * fall;
	vec3 pink = vec3(0.9, 0.1, 0.62);
	vec3 gold = vec3(0.95, 0.72, 0.08);
	vec3 violet = vec3(0.22, 0.03, 0.3);
	vec3 col = violet * body * 2.4 + pink * edge + mix(pink, gold, step(1.0, mod(floor(s), 2.0))) * ring * 1.1;
	ALBEDO = col * inside * fade * 1.6;
	ALPHA = 1.0;
}
