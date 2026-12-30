shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// Nebelhintergrund: zwei Lagen der in Blender gerenderten Textur, unterschiedlich schnell.

uniform sampler2D tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float scroll = 0.0;
uniform float aspect = 1.0;
uniform float brightness = 0.85;
uniform float hue = 0.0;   // Farbdrehung je Zone

vec3 hue_rot(vec3 c, float h) {
	float a = h * 6.2831853;
	vec3 k = vec3(0.57735);
	return c * cos(a) + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - cos(a));
}

void fragment() {
	vec2 uv = vec2((UV.x - 0.5) * aspect, UV.y) * 0.62;
	vec3 far = texture(tex, uv + vec2(0.0, -scroll)).rgb;
	vec3 near = texture(tex, uv * 1.9 + vec2(0.37, -scroll * 2.3)).rgb;
	ALBEDO = max(hue_rot(far * 0.85 + near * near * 1.6, hue), vec3(0.0)) * brightness;
}
