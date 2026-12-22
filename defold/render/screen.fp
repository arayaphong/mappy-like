// The picture on the window, looking like an old game monitor (divergence D005, chosen by the owner
// 2026-12-22): that monitor lies on its side, so its lines run from top to bottom, one for
// each column of the picture, and the edges are a little soft. mappy.render_script draws with this
// only when a picture pixel is at least three window pixels wide; smaller lines would shimmer.
// tests/check_defold_screen.py holds the same sums: change both together.
//   scale.xy = window pixels per picture pixel;  scale.z = mean of the wave over one window pixel
varying highp vec2 var_texcoord0;

uniform highp sampler2D texture0; // linear filtering
uniform highp vec4 scale;

const highp vec2 SIZE = vec2(224.0, 288.0);
const highp float DEPTH = 0.75; // how dark it gets between two lines
const highp float GAIN = 1.4;   // makes up for the light the dark parts take

void main()
{
    highp vec2 at = var_texcoord0 * SIZE;
    highp vec2 left = floor(at - 0.5);
    highp vec2 part = at - 0.5 - left;
    // Halfway between even, sharp pixels and a soft picture.
    highp vec2 sharp = clamp((part - 0.5) * scale.xy + 0.5, 0.0, 1.0);
    highp vec2 soft = part * part * (3.0 - 2.0 * part);
    highp vec3 color = 0.5 * (texture2D(texture0, (left + 0.5 + sharp) / SIZE).rgb
                            + texture2D(texture0, (left + 0.5 + soft) / SIZE).rgb);
    // Bright in the middle of a column, dark where two meet; in light, not in colour values.
    highp float line = 1.0 - DEPTH * (0.5 + 0.5 * scale.z * cos(6.2831853 * fract(at.x)));
    gl_FragColor = vec4(pow(min(pow(color, vec3(2.2)) * line * GAIN, vec3(1.0)), vec3(1.0 / 2.2)), 1.0);
}
