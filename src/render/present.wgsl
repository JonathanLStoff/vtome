// Draw one frame into an arbitrary convex quadrilateral.
//
// The whole trick is in the fragment stage: instead of moving vertices to the
// quad's corners and hoping the texture coordinates interpolate sensibly, this
// covers the entire target with one triangle and asks, for each pixel, "which
// texel of the picture belongs here?" — by pushing the pixel back through the
// quad's inverse homography.
//
// The divide by w below is the perspective correction. Doing it per pixel is
// what a two-triangle mesh cannot do, and its absence is the crease that shows
// up down the diagonal of every keystoned projection.
//
// A clip's look rides in the same pass: a 2×3 transform of the texture
// coordinates (crop, zoom, turn, flip), a chroma key on the alpha, and a 4×4
// colour matrix with a gamma. Each costs a few multiplies per pixel, and each
// is the identity for a clip with no look.

struct Uniforms {
    // Rows of the inverse homography: target pixels -> the unit square.
    inverse0: vec4<f32>,
    inverse1: vec4<f32>,
    inverse2: vec4<f32>,
    // Rows of the YUV -> RGB matrix. The w component is the offset, which
    // carries both the limited-range pedestal and chroma's neutral point.
    color0: vec4<f32>,
    color1: vec4<f32>,
    color2: vec4<f32>,
    target_size: vec2<f32>,
    opacity: f32,
    mode: u32,
    // Rows of the 2×3 map from the unit square to texture coordinates. The
    // translation is in w.
    transform: array<vec4<f32>, 2>,
    // Rows of the colour matrix, applied to (r, g, b, 1).
    grade: array<vec4<f32>, 4>,
    // Chroma of the key colour (Cb, Cr), tolerance, softness.
    key: vec4<f32>,
    // Exponent for the picture after the colour matrix: 1 / gamma.
    gamma: f32,
    keyed: u32,
    look_pad: vec2<f32>,
    // Transition kind (0 none, 1 wipe, 2 slide, 3 zoom), its progress, the
    // vignette strength, unused.
    effects: vec4<f32>,
    // The background behind the picture, straight RGBA; alpha 0 is none.
    background: vec4<f32>,
    // Blur radius (source pixels), sharpen amount, pixelate block, edges mix.
    filters: vec4<f32>,
    // Shadows, highlights, tone map mix, deinterlace (0 or 1).
    tone: vec4<f32>,
    // The mask's area in the box: left, top, right, bottom.
    mask_area: vec4<f32>,
    // The mask's shape (0 none, 1 rectangle, 2 ellipse), feather, invert, unused.
    mask_shape: vec4<f32>,
    // Tile counts across and down, unused, unused.
    extra: vec4<f32>,
}

const MODE_RGBA: u32 = 0u;
const MODE_PLANAR: u32 = 1u;
const MODE_BIPLANAR: u32 = 2u;

@group(0) @binding(0) var<uniform> settings: Uniforms;
@group(0) @binding(1) var plane0: texture_2d<f32>;
@group(0) @binding(2) var plane1: texture_2d<f32>;
@group(0) @binding(3) var plane2: texture_2d<f32>;
@group(0) @binding(4) var texture_sampler: sampler;

// One oversized triangle rather than two triangles making a quad: fewer
// vertices, no shared edge, and no vertex buffer to bind.
@vertex
fn vertex(@builtin(vertex_index) index: u32) -> @builtin(position) vec4<f32> {
    let x = f32(i32(index) / 2) * 4.0 - 1.0;
    let y = f32(i32(index) & 1) * 4.0 - 1.0;

    return vec4<f32>(x, y, 0.0, 1.0);
}

// Transparent where the pixel is close to the key colour, opaque where it is
// not. Chroma (Cb, Cr) rather than RGB, so a shadow on a green screen still keys.
fn chroma_key(rgb: vec3<f32>) -> f32 {
    let luma = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
    let chroma = vec2<f32>((rgb.b - luma) / 1.8556, (rgb.r - luma) / 1.5748);
    let distance = length(chroma - settings.key.xy);
    return smoothstep(settings.key.z, settings.key.z + max(settings.key.w, 0.0001), distance);
}

// The picture at `coordinates`, as straight RGB and alpha. Level 0 explicitly,
// so it can be called from the neighbour reads without uniformity rules.
fn picture(coordinates: vec2<f32>) -> vec4<f32> {
    if settings.mode == MODE_RGBA {
        let premultiplied = textureSampleLevel(plane0, texture_sampler, coordinates, 0.0);
        return vec4<f32>(premultiplied.rgb / max(premultiplied.a, 0.0001), premultiplied.a);
    }
    var yuv: vec3<f32>;
    if settings.mode == MODE_PLANAR {
        yuv = vec3<f32>(
            textureSampleLevel(plane0, texture_sampler, coordinates, 0.0).r,
            textureSampleLevel(plane1, texture_sampler, coordinates, 0.0).r,
            textureSampleLevel(plane2, texture_sampler, coordinates, 0.0).r,
        );
    } else {
        // NV12 and friends: chroma is interleaved in one two-channel plane.
        let chroma = textureSampleLevel(plane1, texture_sampler, coordinates, 0.0).rg;
        yuv = vec3<f32>(textureSampleLevel(plane0, texture_sampler, coordinates, 0.0).r, chroma.r, chroma.g);
    }
    let sample = vec4<f32>(yuv, 1.0);
    return vec4<f32>(dot(settings.color0, sample), dot(settings.color1, sample), dot(settings.color2, sample), 1.0);
}

fn luma_of(rgb: vec3<f32>) -> f32 {
    return dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
}

// A filmic curve (the Narkowicz ACES fit), for tone mapping.
fn filmic(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@fragment
fn fragment(@builtin(position) position: vec4<f32>) -> @location(0) vec4<f32> {
    // The pixel's centre, in the same coordinates the quad was given in.
    let pixel = vec3<f32>(position.x, position.y, 1.0);

    let mapped = vec3<f32>(
        dot(settings.inverse0.xyz, pixel),
        dot(settings.inverse1.xyz, pixel),
        dot(settings.inverse2.xyz, pixel),
    );

    // Behind the horizon of the projective map: there is no texel there.
    let visible_w = step(0.00001, mapped.z);
    let quad_coordinates = mapped.xy / max(mapped.z, 0.00001);

    // A transition moves the picture within its box before the look's transform:
    // a wipe reveals it from the left, a slide brings it in from the right, a zoom
    // grows it from the centre. Outside the picture stays transparent.
    let kind = settings.effects.x;
    let progress = settings.effects.y;
    var moved = quad_coordinates;
    var revealed = 1.0;
    if kind == 1.0 {
        revealed = step(moved.x, progress);
    }
    if kind == 2.0 {
        moved.x = moved.x - (1.0 - progress);
    }
    if kind == 3.0 {
        moved = vec2<f32>(0.5) + (moved - vec2<f32>(0.5)) / max(progress, 0.01);
    }

    let boxed = step(0.0, moved.x) * step(moved.x, 1.0) * step(0.0, moved.y) * step(moved.y, 1.0);

    // Tiling repeats the picture within its box before the transform.
    if settings.extra.x > 1.0 || settings.extra.y > 1.0 {
        moved = fract(moved * settings.extra.xy);
    }

    // The look's transform: crop, zoom, turn and flip, from the quad's unit
    // square to the picture's own texture coordinates.
    let quad_point = vec3<f32>(moved, 1.0);
    let coordinates = vec2<f32>(
        dot(settings.transform[0].xyz, quad_point),
        dot(settings.transform[1].xyz, quad_point),
    );

    // Outside the picture is transparent rather than clamped, so a quad smaller
    // than the target leaves the rest of the surface alone, and a crop or zoom
    // never shows the picture's edge repeated. Computed as a factor rather than
    // a `discard` so that sampling stays in uniform control flow — a discarded
    // fragment must not change what its neighbours may do.
    let inside = step(0.0, coordinates.x)
        * step(coordinates.x, 1.0)
        * step(0.0, coordinates.y)
        * step(coordinates.y, 1.0)
        * boxed
        * visible_w;

    // One source pixel, in texture coordinates.
    let texel = 1.0 / vec2<f32>(textureDimensions(plane0));

    // Pixelate moves where the picture is read.
    var at = coordinates;
    let block = settings.filters.z;
    if block > 1.0 {
        let size = texel * block;
        at = (floor(at / size) + vec2<f32>(0.5)) * size;
    }

    let first = picture(at);
    var color = first.rgb;
    let alpha = first.a;

    // Deinterlace: each line blended with the one above.
    if settings.tone.w > 0.5 {
        color = (color + picture(at - vec2<f32>(0.0, texel.y)).rgb) * 0.5;
    }

    // Blur: a 3x3 tent around the pixel, spread over the radius.
    let radius = settings.filters.x;
    if radius > 0.0 {
        let spread = texel * max(radius * 0.5, 0.5);
        var sum = color * 4.0;
        sum += (picture(at + vec2<f32>(spread.x, 0.0)).rgb + picture(at - vec2<f32>(spread.x, 0.0)).rgb
            + picture(at + vec2<f32>(0.0, spread.y)).rgb + picture(at - vec2<f32>(0.0, spread.y)).rgb) * 2.0;
        sum += picture(at + spread).rgb + picture(at - spread).rgb
            + picture(at + vec2<f32>(spread.x, -spread.y)).rgb + picture(at + vec2<f32>(-spread.x, spread.y)).rgb;
        color = sum / 16.0;
    }

    // Sharpen and edges read the four neighbours one source pixel away.
    let sharpen = settings.filters.y;
    let edges = settings.filters.w;
    if sharpen > 0.0 || edges > 0.0 {
        let left = picture(at - vec2<f32>(texel.x, 0.0)).rgb;
        let right = picture(at + vec2<f32>(texel.x, 0.0)).rgb;
        let up = picture(at - vec2<f32>(0.0, texel.y)).rgb;
        let down = picture(at + vec2<f32>(0.0, texel.y)).rgb;
        if sharpen > 0.0 {
            color = color + (color - (left + right + up + down) * 0.25) * sharpen;
        }
        if edges > 0.0 {
            let gx = luma_of(right) - luma_of(left);
            let gy = luma_of(down) - luma_of(up);
            let edge = clamp(length(vec2<f32>(gx, gy)) * 2.0, 0.0, 1.0);
            color = mix(color, vec3<f32>(edge), edges);
        }
    }

    // The key tests the picture as it came in, before any colour control.
    var key_alpha = 1.0;
    if settings.keyed == 1u {
        key_alpha = chroma_key(clamp(color, vec3<f32>(0.0), vec3<f32>(1.0)));
    }

    // Colour controls: one matrix with its offset, then gamma. The matrix can
    // push a channel below zero, which a power cannot take, so it is floored first.
    let lit = vec4<f32>(color, 1.0);
    var graded = vec3<f32>(
        dot(settings.grade[0], lit),
        dot(settings.grade[1], lit),
        dot(settings.grade[2], lit),
    );
    graded = pow(max(graded, vec3<f32>(0.0)), vec3<f32>(settings.gamma));

    // Shadows and highlights, weighted by how dark or bright the pixel is; then
    // a filmic tone curve mixed in.
    let level = clamp(luma_of(graded), 0.0, 1.0);
    graded = graded + vec3<f32>(settings.tone.x * (1.0 - level) * (1.0 - level) * 0.5 + settings.tone.y * level * level * 0.5);
    if settings.tone.z > 0.0 {
        graded = mix(graded, filmic(max(graded, vec3<f32>(0.0)) * 1.6), settings.tone.z);
    }

    // Vignette: darkens towards the corners of the box, the same pass.
    let corner = length((quad_coordinates - vec2<f32>(0.5)) * 2.0);
    graded = graded * (1.0 - settings.effects.z * smoothstep(0.4, 1.4, corner));

    // The mask, in the box's coordinates: inside the area keeps the picture.
    var kept = 1.0;
    let shape = settings.mask_shape.x;
    if shape > 0.5 {
        let area = settings.mask_area;
        let feather = max(settings.mask_shape.y, 0.0001);
        if shape < 1.5 {
            let inside_x = smoothstep(area.x - feather, area.x + feather, quad_coordinates.x) * (1.0 - smoothstep(area.z - feather, area.z + feather, quad_coordinates.x));
            let inside_y = smoothstep(area.y - feather, area.y + feather, quad_coordinates.y) * (1.0 - smoothstep(area.w - feather, area.w + feather, quad_coordinates.y));
            kept = inside_x * inside_y;
        } else {
            let center = (area.xy + area.zw) * 0.5;
            let half = max((area.zw - area.xy) * 0.5, vec2<f32>(0.0001));
            let distance = length((quad_coordinates - center) / half);
            kept = 1.0 - smoothstep(1.0 - feather * 2.0, 1.0 + feather * 2.0, distance);
        }
        if settings.mask_shape.z > 0.5 {
            kept = 1.0 - kept;
        }
    }

    let final_alpha = alpha * settings.opacity * inside * key_alpha * revealed * kept;

    // The background fills the box behind the picture, so a faded picture shows
    // it. Composed premultiplied, as the blend state expects.
    let box_inside = step(0.0, quad_coordinates.x)
        * step(quad_coordinates.x, 1.0)
        * step(0.0, quad_coordinates.y)
        * step(quad_coordinates.y, 1.0)
        * visible_w;
    let background_alpha = settings.background.a * box_inside;
    let picture = clamp(graded, vec3<f32>(0.0), vec3<f32>(1.0)) * final_alpha;
    let behind = settings.background.rgb * background_alpha * (1.0 - final_alpha);
    return vec4<f32>(picture + behind, final_alpha + background_alpha * (1.0 - final_alpha));
}
