#version 140
in mediump vec3 lit;
out lowp vec4 frag_color;
void main() {
    vec3 rgb = mix(12.92 * lit, 1.055 * pow(lit, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), lit));
    frag_color = vec4(rgb, 1.0);
}
