// A continuous one-pixel trim around the lit front plates at game resolution.
// Alpha in the temporary target tags the front plates, backing and shadow.
varying mediump vec2 var_texcoord0;
uniform lowp sampler2D texture0;
void main() {
    const vec2 dx = vec2(1.0/224.0, 0.0);
    const vec2 dy = vec2(0.0, 1.0/288.0);
    // The stage ends two pixels below STARRING and above CREDIT.
    // The entire sign, including its shadow, travels behind these edges.
    float y = 288.0 - gl_FragCoord.y;
    if (y < 34.0 || y >= 278.0) discard;
    vec2 uv = var_texcoord0;
    vec4 s = texture2D(texture0, uv);
    if (s.a < 0.75) {
        float near_x = max(texture2D(texture0, uv-dx).a, texture2D(texture0, uv+dx).a);
        float near_y = max(texture2D(texture0, uv-dy).a, texture2D(texture0, uv+dy).a);
        float near_d1 = max(texture2D(texture0, uv-dx-dy).a, texture2D(texture0, uv+dx+dy).a);
        float near_d2 = max(texture2D(texture0, uv+dx-dy).a, texture2D(texture0, uv-dx+dy).a);
        if (max(max(near_x, near_y), max(near_d1, near_d2)) > 0.75) {
            gl_FragColor = vec4(0.015, 0.02, 0.05, 1.0);
            return;
        }
        if (s.a < 0.1) discard;
    }
    gl_FragColor = vec4(s.rgb, 1.0);
}
