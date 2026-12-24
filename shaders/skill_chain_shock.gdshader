shader_type spatial;
// 라이트닝 체인에 맞은 몸: 하얗게 번쩍(생김새는 비쳐 보임) → 테두리에 푸른빛이 돌다 보라로 꺼진다. material_overlay로 덧씌운다.
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled, shadows_disabled;

instance uniform float shock : instance_index(7) = 0.0;

void fragment() {
	float face = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float lit = 0.45 + 0.55 * clamp(dot(normalize(NORMAL), normalize(vec3(0.35, 0.8, 0.5))), 0.0, 1.0);
	float flash = smoothstep(0.62, 0.95, shock);
	float rim = pow(1.0 - face, 1.8);
	ALBEDO = vec3(0.62, 0.74, 1.0) * flash * lit
			+ mix(vec3(0.34, 0.10, 0.95), vec3(0.45, 0.62, 1.0) * 1.5, smoothstep(0.25, 0.8, shock)) * rim * shock * 1.5
			+ vec3(0.10, 0.05, 0.34) * shock * (1.0 - flash);
}
