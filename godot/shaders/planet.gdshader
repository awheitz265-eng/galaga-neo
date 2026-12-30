shader_type spatial;
render_mode specular_disabled;
// Gasplanet: Textur aus Blender, Farbton je Zone gedreht.

uniform sampler2D tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float hue = 0.0;

vec3 hue_rot(vec3 c, float h) {
	float a = h * 6.2831853;
	vec3 k = vec3(0.57735);
	return c * cos(a) + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - cos(a));
}

void fragment() {
	vec3 c = max(hue_rot(texture(tex, UV).rgb, hue), vec3(0.0));
	ALBEDO = c * 0.085;   // bewusst gedämpft: der Planet soll das Spielgeschehen nicht überstrahlen
	ROUGHNESS = 0.9;
	EMISSION = c * 0.02;
}
