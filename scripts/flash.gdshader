shader_type canvas_item;
// Hit flash: blends the sprite toward a solid color while keeping its alpha.
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	vec4 c = COLOR; // already texture * modulate in Godot 4
	c.rgb = mix(c.rgb, flash_color.rgb, flash);
	COLOR = c;
}
