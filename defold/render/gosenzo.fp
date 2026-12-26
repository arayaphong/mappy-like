// Brass, enamel and the fine grooves on the rim from tools/gosenzo-3d.
varying mediump vec2 uv;
varying mediump vec3 n, p, local_pos;
uniform lowp sampler2D enamel;

float strip(float x, float center, float width) {
    float a = (x - center) / width;
    return exp(-a*a);
}
void main() {
    vec3 N = normalize(n);
    vec3 V = vec3(0.0, 0.0, 1.0);
    vec3 L = normalize(vec3(-.55, .7, 1.0));
    vec3 R = reflect(-V, N);
    vec3 ink = texture2D(enamel, uv, -2.0).rgb;
    float lambert = max(dot(N, L), 0.0);
    float rim = pow(1.0 - clamp(N.z, 0.0, 1.0), 3.0);
    float f = R.x - .28 * R.y + .25 * p.x + .08 * p.y;
    vec3 color;
    if (uv.x < .05) {
        float box = strip(f, -.62, .23) + .7 * strip(f, .83, .13);
        float t = R.y + .27 * R.x + .2 * p.y;
        float light = .53 + .39 * lambert + .13 * R.y + .36 * box + .34 * strip(t, .46, .25)
                    - .29 * strip(t, -.49, .15) + .27 * strip(t, -.87, .14);
        float high = strip(t, .53, .11) + .65 * strip(f, -.73, .072) + .42 * strip(f, .8, .06);
        if (abs(local_pos.z) < .063 && length(local_pos.xy) > .962) {
            float flute = cos(96.0 * atan(local_pos.y, local_pos.x));
            light += .14 * flute - .05;
            high += .18 * max(flute, 0.0);
        }
        color = ink * light + vec3(1.0, .92, .62) * (.39 * high + .1 * rim);
    } else {
        float gloss = pow(max(dot(N, normalize(L + V)), 0.0), 55.0);
        float sheen = strip(f + .32 * p.y, -.80, .115);
        color = ink * (.79 + .26 * lambert) + vec3(.91, 1.0, 1.0) * (.16 * gloss + .06 * sheen + .09 * rim);
    }
    gl_FragColor = vec4(color, 1.0);
}
