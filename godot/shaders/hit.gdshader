shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
// Trefferblitz als Überlagerung: nur auf dem Körper, nicht auf den (animierten) Flügeln.

void fragment() {
	if (UV.y > 3.5) {
		discard;
	}
	ALBEDO = vec3(1.2);
	ALPHA = 0.85;
}
