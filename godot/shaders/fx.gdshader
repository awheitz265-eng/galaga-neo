shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// Alle Leuchtpunkte in einem MultiMesh: Geschosse, Funken, Glutwolken, Auren.
// Instanzfarbe: rgb = Farbton, a = Helligkeit. INSTANCE_CUSTOM: x = weisser Kern, y = Form (0 Punkt, 1 Ring)

varying float core;
varying float shape;

void vertex() {
	core = INSTANCE_CUSTOM.x;
	shape = INSTANCE_CUSTOM.y;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	float halo = exp(-d * d * 3.4) * smoothstep(1.0, 0.72, d);
	float c = smoothstep(0.46, 0.12, d) * core;
	if (shape > 0.5) {
		halo = smoothstep(0.14, 0.0, abs(d - 0.8)) + 0.15 * smoothstep(0.8, 0.0, d);
		c = 0.0;
	}
	ALBEDO = (COLOR.rgb * halo + vec3(c)) * COLOR.a;
	ALPHA = 1.0;
}
