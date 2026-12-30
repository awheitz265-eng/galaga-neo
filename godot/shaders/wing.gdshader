shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Insektenflügel: durchscheinende Membran mit Adern und Schillern.
// Der Flügelschlag entsteht hier im Vertex-Shader (Drehung um die Flügelwurzel).
// UV.x = Farbindex + Lage entlang der Spannweite, UV.y = 4 + Flügelpaar * 2 + Lage entlang der Tiefe,
// UV2.x = Abstand der Flügelwurzel von der Körperachse, UV2.y = Schlagtempo.

uniform sampler2D palette : source_color, filter_nearest;
uniform float amp = 0.55;
uniform float lift = 0.12;
uniform float hue = 0.0;
varying float beat;

void vertex() {
	float pair = floor((UV.y - 4.0) * 0.5);
	float hx = UV2.x;
	float s = sign(VERTEX.x);
	float d = max(abs(VERTEX.x) - hx, 0.0);
	float ph = TIME * UV2.y + pair * 1.1 + NODE_POSITION_WORLD.x * 3.0 + NODE_POSITION_WORLD.z * 2.0;
	float th = lift + amp * sin(ph);
	beat = cos(ph);
	VERTEX.x = s * (hx + d * cos(th));
	VERTEX.y += d * sin(th);
}

void fragment() {
	float idx = floor(UV.x);
	float u = UV.x - idx;
	float v = UV.y - 4.0 - floor((UV.y - 4.0) * 0.5) * 2.0;
	vec3 tint = texture(palette, vec2((idx + 0.5) / 64.0, 0.5)).rgb;
	// Hauptadern fächern von der Wurzel aus, Queradern bilden Zellen.
	float fan = (v - 0.34) / (u + 0.14);
	float main = smoothstep(0.1, 0.0, abs(fract(fan * 2.2 + 0.5) - 0.5) - 0.03);
	float cells = smoothstep(0.1, 0.0, abs(fract(u * 6.0 + sin(fan * 5.0) * 0.35) - 0.5) - 0.02) * smoothstep(0.1, 0.35, u);
	float vein = clamp(main + cells * 0.7, 0.0, 1.0);
	float edge = smoothstep(0.12, 0.0, v) + smoothstep(0.9, 1.0, v) * 0.5;
	float f = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.6);
	vec3 film = 0.5 + 0.5 * cos(6.2831853 * (u * 0.9 + v * 0.6 + f * 1.2 + hue + vec3(0.0, 0.33, 0.67)));
	ALBEDO = mix(tint, film, 0.35);
	METALLIC = 0.5;
	ROUGHNESS = 0.12;
	EMISSION = (tint * 0.3 + film * 0.5) * (0.35 + vein * 1.5 + edge * 0.8) * (0.85 + 0.15 * beat);
	ALPHA = clamp(0.2 + vein * 0.5 + edge * 0.35 + f * 0.3, 0.0, 0.92);
}
