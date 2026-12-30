shader_type spatial;
// Insektenkörper. Farbe und Oberflächenart stecken in den UV-Koordinaten (siehe tools/insects.py):
// UV.x -> Farbe aus der Palette, UV.y -> 0 Chitin (schillerndes Metall), 1 Chrom, 2 Leuchten, 3 matt.

uniform sampler2D palette : source_color, filter_nearest;
uniform float hue = 0.0;            // Farbdrehung (Boss-Varianten), 0..1
uniform float glow = 2.6;
uniform float sheen = 1.0;

vec3 hue_rot(vec3 c, float h) {
	float a = h * 6.2831853;
	vec3 k = vec3(0.57735);
	return c * cos(a) + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - cos(a));
}

void fragment() {
	vec3 base = texture(palette, vec2(UV.x, 0.5)).rgb;
	float cls = floor(UV.y * 4.0);
	float grey = step(max(base.r, max(base.g, base.b)) - min(base.r, min(base.g, base.b)), 0.06);
	if (hue != 0.0 && grey < 0.5) {
		base = max(hue_rot(base, hue), vec3(0.0));
	}
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	// Dünnschicht-Schimmer wie auf Chitin oder Öl: Farbe wandert mit dem Blickwinkel.
	vec3 film = 0.5 + 0.5 * cos(6.2831853 * (f * 1.3 + hue + vec3(0.0, 0.33, 0.67)));
	if (cls < 0.5) {
		ALBEDO = mix(base, base.gbr, f * 0.55);
		METALLIC = 0.72;
		ROUGHNESS = 0.26;
		EMISSION = base * 0.16 + film * f * 0.42 * sheen;
		CLEARCOAT = 0.7;
		CLEARCOAT_ROUGHNESS = 0.12;
	} else if (cls < 1.5) {
		ALBEDO = base;
		METALLIC = 1.0;
		ROUGHNESS = 0.14;
		EMISSION = film * f * 0.3 * sheen;
	} else if (cls < 2.5) {
		ALBEDO = base * 0.35;
		METALLIC = 0.0;
		ROUGHNESS = 0.3;
		EMISSION = base * glow * (0.82 + 0.18 * sin(TIME * 5.0 + NODE_POSITION_WORLD.x * 2.0));
	} else {
		ALBEDO = base;
		METALLIC = 0.0;
		ROUGHNESS = 0.9;
	}
}
