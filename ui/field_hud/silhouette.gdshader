shader_type canvas_item;
render_mode unshaded;

// Keep the original plate intact. Apply the shadow to a second copy of its alpha.
void vertex() {
    vec2 margin = (UV - vec2(0.5)) * 14.0;
    VERTEX += margin + vec2(0.0, 5.0);
    UV += margin * TEXTURE_PIXEL_SIZE * 2.0;
}

void fragment() {
    float a = 0.0;
    for (int j = -2; j <= 2; j++) {
        for (int i = -2; i <= 2; i++) {
            vec2 t = UV + vec2(float(i), float(j)) * TEXTURE_PIXEL_SIZE * 5.0;
            vec2 edge = step(vec2(0.0), t) * step(t, vec2(1.0));
            float weight = float((3 - abs(i)) * (3 - abs(j)));
            a += edge.x * edge.y * texture(TEXTURE, t).a * weight;
        }
    }
    COLOR = vec4(vec3(6.0, 6.0, 16.0) / 255.0, (0.62 / 81.0) * a);
}
