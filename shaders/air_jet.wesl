//!@capability lunco.medium.v1
import lunco::shaders::lunco_noise::vnoise;
import lunco::shaders::medium::MediumSample;
import lunco::shaders::sun_direction::scene_sun;
import lunco::shaders::volume::{VolumeLight, VolumeRay, no_light};
import lunco::shaders::volume_resolution::volume_march_start;

//! Shared Roadster jet visibility: 2.2x length, 1.6x far-field width and enhanced opacity.
//! Not a calibrated plume or CFD prediction. The live force still gates emission.
//! Cold-air mixing envelope: translucent mist inside a Cylinder on Y of radius `bound_radius`
//! and height `bound_height`. The nozzle is the middle of its lower face, and the jet goes
//! along +Y. Modelica supplies nozzle radius, pressure expansion, length and velocity, in the
//! Cylinder's own lengths, which its scale (1.6, 2.2, 1.6) enlarges. The jet ends at the
//! opaque scene.
//!
//! `extinction_per_m` is the light lost in each metre of the densest mist at the reference force.
//! `light_along` shows the mist as bright as a white surface that faces the Sun, without
//! shadows. `lamps_lux` stands for the light of lamps and sky, which the rasterizer does not
//! have in a volume. The path tracer reads the mist through `medium_at` and lights it with
//! the lights of the scene.
//!
//! `clock_s` moves the pattern of the mist: the simulated time.
//!@default force 0.0
//!@default direction 1.0
//!@default reference_force 30000.0
//!@default radius_start 0.04
//!@default radius_expanded 0.06
//!@default expansion_length 0.3
//!@default mixing_length 1.5
//!@default radius_end 0.16
//!@default exit_velocity 600.0
//!@default clock_s 0.0
//!@default bound_radius 0.35
//!@default bound_height 2.4
//!@default extinction_per_m 8.75
//!@default lamps_lux 440.0
//!@default steps 48.0
struct Material {
    force: f32,
    direction: f32,
    reference_force: f32,
    radius_start: f32,
    radius_expanded: f32,
    expansion_length: f32,
    mixing_length: f32,
    radius_end: f32,
    exit_velocity: f32,
    clock_s: f32,
    bound_radius: f32,
    bound_height: f32,
    extinction_per_m: f32,
    lamps_lux: f32,
    steps: f32,
}
@group(constants::MATERIAL_BIND_GROUP) @binding(0)
var<uniform> mat: Material;

const PI = 3.14159265359;
/// Share of the light that the mist scatters.
const ALBEDO = vec3<f32>(0.82, 0.87, 0.92);

/// Light lost in each metre of the densest mist: more force, more mist.
fn densest(m: Material) -> f32 {
    let delivered = max(0.0, m.force*m.direction);
    if delivered < 1.0 { return 0.0; }
    return max(0.0, m.extinction_per_m)*sqrt(clamp(delivered/max(m.reference_force, 1.0), 0.0, 1.0));
}

/// Light lost in each metre at a point, in the Cylinder's lengths from the nozzle.
fn mist(p: vec3<f32>, m: Material) -> f32 {
    if p.y < 0.0 || p.y > m.mixing_length { return 0.0; }
    let near = clamp(p.y/max(0.001, m.expansion_length), 0.0, 1.0);
    let far = clamp((p.y - m.expansion_length)/max(0.001, m.mixing_length - m.expansion_length), 0.0, 1.0);
    // The Cylinder's scale widens the far field and leaves the nozzle its true radius.
    let radius = mix(m.radius_start/1.6, m.radius_expanded, near) + (m.radius_end - m.radius_expanded)*far;
    let across = length(p.xz)/max(0.001, radius);
    if across > 1.8 { return 0.0; }
    let grain = vnoise(vec3<f32>(p.x*24.0, p.z*24.0, p.y*16.0 - m.clock_s*m.exit_velocity*0.04));
    let dilution = m.radius_start/max(0.001, max(m.radius_start, radius));
    let fade = 1.0 - smoothstep(0.65, 1.0, p.y/max(0.01, m.mixing_length));
    return densest(m)*exp(-2.0*across*across)*dilution*fade*(0.4 + 0.6*grain);
}

/// The nozzle, seen from the middle of the bound.
fn nozzle(m: Material) -> vec3<f32> { return vec3<f32>(0.0, -0.5*m.bound_height, 0.0); }

fn medium_at(position: vec3<f32>, m: Material) -> MediumSample {
    return MediumSample(mist(position - nozzle(m), m), 0.0, ALBEDO, vec3<f32>(0.0));
}

fn medium_majorant(m: Material) -> f32 { return densest(m); }

fn jitter(p: vec2<f32>) -> f32 { return fract(52.9829189*fract(dot(p, vec2<f32>(0.06711056, 0.00583715)))); }

fn light_along(ray: VolumeRay) -> VolumeLight {
    if densest(mat) <= 0.0 { return no_light(); }
    let eye = ray.start - nozzle(mat); let toward = ray.direction;
    // Where the ray is inside the cylinder that holds the jet as it is now. Along the ray
    // counts in metres; the points are in the Cylinder's lengths.
    let reach = min(mat.bound_radius, 1.8*max(mat.radius_expanded, max(mat.radius_end, mat.radius_start/1.6)));
    let a = max(dot(toward.xz, toward.xz), 1.0e-9); let b = dot(eye.xz, toward.xz); let c = dot(eye.xz, eye.xz) - reach*reach;
    let h = b*b - a*c;
    if h <= 0.0 { return no_light(); }
    let y = select(-1.0, 1.0, toward.y >= 0.0)*max(abs(toward.y), 1.0e-6);
    let y0 = -eye.y/y; let y1 = (min(mat.mixing_length, mat.bound_height) - eye.y)/y;
    let from_m = max(0.0, max((-b - sqrt(h))/a, min(y0, y1)));
    let to_m = min(ray.solid_m, min((-b + sqrt(h))/a, max(y0, y1)));
    if to_m <= from_m { return no_light(); }
    let n = clamp(mat.steps, 8.0, 128.0); let d = (to_m - from_m)/n;
    let start = volume_march_start(ray.pixel, jitter(ray.pixel), mat.clock_s);
    var depth = 0.0;
    for (var i = 0.0; i < n; i += 1.0) { depth += mist(eye + toward*(from_m + (i + start)*d), mat)*d; }
    let cover = 1.0 - exp(-depth);
    let light = ALBEDO/PI*(scene_sun().illuminance + vec3<f32>(mat.lamps_lux));
    return VolumeLight(light*cover, cover, 0.5*(from_m + to_m));
}
