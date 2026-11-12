float tributary_x(float z, vec3 tributary_shape) {
	float trunk = 336.0 + sin(z * (0.016 / 3.0)) * 81.0 + sin(z * (0.033 / 3.0) + 0.7) * 27.0;
	float local_x = tributary_shape.x + tributary_shape.y * sin(z * tributary_shape.z);
	return mix(local_x, trunk, smoothstep(290.0, 565.0, abs(z)));
}
