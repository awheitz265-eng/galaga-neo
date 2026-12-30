shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// Sternenstaub als MultiMesh: bewegt sich komplett im Vertex-Shader (keine CPU-Last).
// INSTANCE_CUSTOM: x = Tempo, y = Funkelphase, z = Grösse, w = Startlage auf der Flugachse

uniform float scroll = 0.0;
uniform float warp = 0.0;
uniform float range = 70.0;
varying float tw;

void vertex() {
	float speed = INSTANCE_CUSTOM.x;
	float z = mod(INSTANCE_CUSTOM.w + scroll * speed + range, range * 2.0) - range;
	float stretch = 1.0 + warp * speed * 22.0;
	VERTEX.x *= INSTANCE_CUSTOM.z;
	VERTEX.z = VERTEX.z * INSTANCE_CUSTOM.z * stretch + z;
	tw = 0.7 + 0.3 * sin(TIME * 3.0 + INSTANCE_CUSTOM.y * 6.283);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float a = exp(-dot(p, p) * 5.0);
	ALBEDO = COLOR.rgb * a * tw * 1.8;
	ALPHA = 1.0;
}
