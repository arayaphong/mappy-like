#version 140
// A fading shadow of the running player: his own colors, brighter and bluer.
in mediump vec3 lit;
out lowp vec4 frag_color;
uniform fs_uniforms {
    mediump vec4 ghost;
};
void main() {
    vec3 rgb = mix(12.92 * lit, 1.055 * pow(lit, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), lit));
    float grey = dot(rgb, vec3(0.299, 0.587, 0.114));
    frag_color = vec4(clamp(mix(vec3(grey), rgb, 1.5) * ghost.rgb, 0.0, 1.0), ghost.a);
}
