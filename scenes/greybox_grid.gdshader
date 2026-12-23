// Greybox floor: flat grey with 1 m grid lines, so movement is easy to read.
shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.45, 0.46, 0.48);
uniform vec3 line_color : source_color = vec3(0.30, 0.31, 0.33);
uniform float cell_size = 1.0;
uniform float line_width = 0.02;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 to_line = abs(fract(world_pos.xz / cell_size + 0.5) - 0.5) * cell_size;
	float dist = min(to_line.x, to_line.y);
	float aa = fwidth(dist);
	float line = 1.0 - smoothstep(line_width, line_width + aa, dist);
	ALBEDO = mix(base_color, line_color, line);
	ROUGHNESS = 0.9;
}
