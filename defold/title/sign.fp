// The title model stores its material index + 0.5 in UV.x.
varying highp vec3 to_light;
varying mediump vec3 surface_normal;
varying mediump float layer;

vec3 enamel(float index) {
    if (index < 1.0) return vec3(255.,35.,77.);
    if (index < 2.0) return vec3(255.,133.,13.);
    if (index < 3.0) return vec3(255.,220.,26.);
    if (index < 4.0) return vec3(11.,242.,160.);
    return vec3(38.,134.,255.);
}

void main() {
    if (layer < 0.0) {
        gl_FragColor = vec4(vec3(136.0/255.0), 0.5);
        return;
    }
    vec3 base;
    float roughness, metal, glow = 0.0;
    if (layer < 1.0) {
        base = vec3(65.,71.,101.); metal = 0.65; roughness = 0.29;
    } else if (layer < 2.0) {
        base = vec3(190.,205.,234.); metal = 0.65; roughness = 0.22;
    } else if (layer < 3.0) {
        base = vec3(16.,20.,43.); metal = 0.42; roughness = 0.29;
    } else if (layer < 8.0) {
        base = enamel(layer-3.0); metal = 0.18; roughness = 0.42; glow = 0.49;
    } else {
        base = enamel(layer-8.0); metal = 0.15; roughness = 0.24; glow = 1.33;
    }
    base = pow(base/255.0, vec3(2.2));
    vec3 n = normalize(surface_normal);
    vec3 l = normalize(to_light);
    vec3 h = normalize(l + vec3(0.,0.,1.));
    float nl = max(dot(n,l),0.0);
    float nv = max(n.z,0.0);
    float nh = max(dot(n,h),0.0);
    vec3 irradiance = vec3(1.,0.905,0.784) * (5100.0/dot(to_light,to_light));
    vec3 ambient = mix(vec3(.305,.181,1.),vec3(.723,.823,1.),n.y*.5+.5)*.63;
    const float inv_pi = 0.31830989;
    // GGX highlight and Lambert diffuse response under a single point light.
    float a2 = roughness*roughness*roughness*roughness;
    float d = 1.0 + nh*nh*(a2-1.0);
    float vis = 0.5 / max(0.001, nl*sqrt(nv*nv*(1.0-a2)+a2) + nv*sqrt(nl*nl*(1.0-a2)+a2));
    vec3 f0 = mix(vec3(0.04),base,metal);
    vec3 spec = mix(f0,vec3(1.0),pow(max(0.0,1.0-h.z),5.0)) * (vis*a2/(d*d));
    vec3 diffuse = base*(1.0-metal);
    vec3 rgb = base*glow + inv_pi*(ambient*diffuse + irradiance*nl*(diffuse+spec));
    // The lens is separated from its thin bevel by the outline pass.
    float coverage = (layer >= 3.0 && layer < 8.0) ? 1.0 : 0.5;
    gl_FragColor = vec4(pow(rgb,vec3(1.0/2.2)),coverage);
}
