shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform int pixel_size : hint_range(1, 16) = 4;
uniform float color_levels : hint_range(2.0, 64.0) = 14.0;
uniform float dither_strength : hint_range(0.0, 1.0) = 0.35;

const float bayer[16] = float[16](
   0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
  12.0/16.0,  4.0/16.0, 14.0/16.0,  6.0/16.0,
   3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
  15.0/16.0,  7.0/16.0, 13.0/16.0,  5.0/16.0);

void fragment() {
  vec2 cell = floor(FRAGCOORD.xy / float(pixel_size));
  vec2 uv = (cell * float(pixel_size) + 0.5) * SCREEN_PIXEL_SIZE;
  vec3 col = texture(screen_texture, uv).rgb;
  int bx = int(mod(cell.x, 4.0));
  int by = int(mod(cell.y, 4.0));
  float d = (bayer[by * 4 + bx] - 0.5) * (dither_strength / color_levels);
  col = floor((col + d) * color_levels + 0.5) / color_levels;
  COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
