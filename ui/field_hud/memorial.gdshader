shader_type canvas_item;
render_mode unshaded;

void fragment() {
    float luma = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
    COLOR.rgb = vec3(luma * 0.74);
}
