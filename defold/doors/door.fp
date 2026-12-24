varying mediump vec2 uv;
varying lowp vec4 tint;
uniform lowp sampler2D tex0;
void main(){
 gl_FragColor=vec4(mix(vec3(1.0),texture2D(tex0,uv).rgb,tint.a)*tint.rgb,1.0);
}
