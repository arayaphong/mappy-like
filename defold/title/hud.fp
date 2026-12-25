// Title text and the NAMCO mark on black. Keep one black pixel around each glyph.
varying mediump vec2 var_texcoord0;
uniform lowp sampler2D texture0;
void main() {
    vec2 uv = var_texcoord0;
    vec2 dx = vec2(1.0/224.0, 0.0);
    vec2 dy = vec2(0.0, 1.0/288.0);
    vec3 glyph = texture2D(texture0, uv).rgb;
    vec3 ink = glyph + texture2D(texture0, uv+dx).rgb + texture2D(texture0, uv-dx).rgb
                     + texture2D(texture0, uv+dy).rgb + texture2D(texture0, uv-dy).rgb;
    if (dot(ink, vec3(1.0)) < 0.001) discard;
    gl_FragColor = vec4(glyph, 1.0);
}
