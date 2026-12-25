shader_type canvas_item;
render_mode unshaded;
// separable 5-tap gaussian (same weights as the web version)
uniform sampler2D t : filter_linear, repeat_disable;
uniform vec2 d;

void fragment() {
    vec2 v = UV;
    vec3 c = texture(t, v).rgb * 0.227;
    c += (texture(t, v + d * 1.384).rgb + texture(t, v - d * 1.384).rgb) * 0.316;
    c += (texture(t, v + d * 3.23).rgb + texture(t, v - d * 3.23).rgb) * 0.07;
    COLOR = vec4(c, 1.0);
}
