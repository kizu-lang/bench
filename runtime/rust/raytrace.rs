#[derive(Clone, Copy, Default)]
struct Vec3 {
    x: f64,
    y: f64,
    z: f64,
}

#[derive(Clone, Copy, Default)]
struct Ray {
    origin: Vec3,
    direction: Vec3,
}

#[derive(Clone, Copy, Default)]
struct Rng {
    state: u64,
}

#[derive(Clone, Copy)]
enum Material {
    Diffuse(Vec3),
    Metal(Vec3, f64),
    Glass(f64),
}

impl Default for Material {
    fn default() -> Self {
        Self::Diffuse(Vec3::default())
    }
}

#[derive(Clone, Copy, Default)]
struct Sphere {
    center: Vec3,
    radius: f64,
    material: Material,
}

#[derive(Clone, Copy, Default)]
struct Box {
    low: Vec3,
    high: Vec3,
}

#[derive(Clone, Copy, Default)]
struct Node {
    bounds: Box,
    left: i64,
    right: i64,
    sphere: i64,
}

#[derive(Clone, Copy, Default)]
struct Scatter {
    outgoing: Vec3,
    tint: Vec3,
    absorbed: bool,
}

#[derive(Clone, Copy, Default)]
struct Hit {
    distance: f64,
    sphere: i64,
}

fn add(a: Vec3, b: Vec3) -> Vec3 {
    return Vec3 {
        x: (a.x + b.x),
        y: (a.y + b.y),
        z: (a.z + b.z),
    };
}

fn sub(a: Vec3, b: Vec3) -> Vec3 {
    return Vec3 {
        x: (a.x - b.x),
        y: (a.y - b.y),
        z: (a.z - b.z),
    };
}

fn scale(a: Vec3, n: f64) -> Vec3 {
    return Vec3 {
        x: (a.x * n),
        y: (a.y * n),
        z: (a.z * n),
    };
}

fn multiply(a: Vec3, b: Vec3) -> Vec3 {
    return Vec3 {
        x: (a.x * b.x),
        y: (a.y * b.y),
        z: (a.z * b.z),
    };
}

fn dot(a: Vec3, b: Vec3) -> f64 {
    return ((a.x * b.x) + (a.y * b.y)) + (a.z * b.z);
}

fn unit(a: Vec3) -> Vec3 {
    return scale(a, 1.0 / (dot(a, a)).sqrt());
}

fn axis(v: Vec3, dimension: i64) -> f64 {
    if dimension == 0 {
        return v.x;
    }
    if dimension == 1 {
        return v.y;
    }
    return v.z;
}

fn minimum(a: f64, b: f64) -> f64 {
    if a < b {
        return a;
    }
    return b;
}

fn maximum(a: f64, b: f64) -> f64 {
    if a > b {
        return a;
    }
    return b;
}

fn random_unit(rng: &mut Rng) -> f64 {
    rng.state = ((rng.state * 1664525) + 1013904223) & 4294967295;
    return ((rng.state >> 8) as f64) / 16777216.0;
}

fn random_ball(rng: &mut Rng) -> Vec3 {
    loop {
        let x: f64 = (2.0 * random_unit(rng)) - 1.0;
        let y: f64 = (2.0 * random_unit(rng)) - 1.0;
        let z: f64 = (2.0 * random_unit(rng)) - 1.0;
        let p: Vec3 = Vec3 { x: x, y: y, z: z };
        let length_squared: f64 = dot(p, p);
        if (length_squared < 1.0) && (length_squared > 1e-07) {
            return p;
        }
    }
}

fn build_scene(spheres: &mut [Sphere]) {
    let mut rng: Rng = Rng { state: 1210362451 };
    spheres[0 as usize] = Sphere {
        center: Vec3 {
            x: 0.0,
            y: (-100.55),
            z: (-6.5),
        },
        radius: 100.0,
        material: Material::Diffuse(Vec3 {
            x: 0.55,
            y: 0.55,
            z: 0.56,
        }),
    };
    let mut index: i64 = 1;
    while index < 145 {
        let cell: i64 = index - 1;
        let kind: i64 = cell % 3;
        let jitter_x: f64 = random_unit(&mut rng);
        let jitter_z: f64 = random_unit(&mut rng);
        let radius: f64 = 0.19 + (0.12 * random_unit(&mut rng));
        let r: f64 = 0.25 + (0.7 * random_unit(&mut rng));
        let g: f64 = 0.25 + (0.7 * random_unit(&mut rng));
        let b: f64 = 0.25 + (0.7 * random_unit(&mut rng));
        let fuzz: f64 = 0.35 * random_unit(&mut rng);
        let mut material: Material = Material::Diffuse(Vec3 { x: r, y: g, z: b });
        if kind == 1 {
            material = Material::Metal(Vec3 { x: r, y: g, z: b }, fuzz);
        }
        if kind == 2 {
            material = Material::Glass(1.5);
        }
        let x: f64 = ((((cell % 12) as f64) - 5.5) * 0.82) + (jitter_x * 0.18);
        let z: f64 = ((-2.2) - (((cell / 12) as f64) * 0.82)) - (jitter_z * 0.18);
        spheres[index as usize] = Sphere {
            center: Vec3 {
                x: x,
                y: (radius - 0.55),
                z: z,
            },
            radius: radius,
            material: material,
        };
        index = index + 1;
    }
}

fn sphere_box(sphere: Sphere) -> Box {
    let radius: f64 = sphere.radius;
    let extent: Vec3 = Vec3 {
        x: radius,
        y: radius,
        z: radius,
    };
    return Box {
        low: sub(sphere.center, extent),
        high: add(sphere.center, extent),
    };
}

fn enclose(a: Box, b: Box) -> Box {
    let low: Vec3 = Vec3 {
        x: minimum(a.low.x, b.low.x),
        y: minimum(a.low.y, b.low.y),
        z: minimum(a.low.z, b.low.z),
    };
    let high: Vec3 = Vec3 {
        x: maximum(a.high.x, b.high.x),
        y: maximum(a.high.y, b.high.y),
        z: maximum(a.high.z, b.high.z),
    };
    return Box {
        low: low,
        high: high,
    };
}

fn split_axis(spheres: &[Sphere], order: &[i64], start: i64, end: i64) -> i64 {
    let point: Vec3 = spheres[order[start as usize] as usize].center;
    let mut bounds: Box = Box {
        low: point,
        high: point,
    };
    let mut i: i64 = start + 1;
    while i < end {
        let p: Vec3 = spheres[order[i as usize] as usize].center;
        bounds = enclose(bounds, Box { low: p, high: p });
        i = i + 1;
    }
    let extent: Vec3 = sub(bounds.high, bounds.low);
    let mut dimension: i64 = 0;
    if extent.y > extent.x {
        dimension = 1;
    }
    if extent.z > axis(extent, dimension) {
        dimension = 2;
    }
    return dimension;
}

fn sort_centers(spheres: &[Sphere], order: &mut [i64], start: i64, end: i64, dimension: i64) {
    let mut i: i64 = start + 1;
    while i < end {
        let sphere: i64 = order[i as usize];
        let coordinate: f64 = axis(spheres[sphere as usize].center, dimension);
        let mut j: i64 = i;
        while (j > start)
            && (axis(spheres[order[(j - 1) as usize] as usize].center, dimension) > coordinate)
        {
            order[j as usize] = order[(j - 1) as usize];
            j = j - 1;
        }
        order[j as usize] = sphere;
        i = i + 1;
    }
}

fn build_bvh(
    spheres: &[Sphere],
    order: &mut [i64],
    nodes: &mut [Node],
    start: i64,
    end: i64,
    node: i64,
) {
    if (end - start) == 1 {
        let sphere: i64 = order[start as usize];
        nodes[node as usize] = Node {
            bounds: sphere_box(spheres[sphere as usize]),
            left: (-1),
            right: (-1),
            sphere: sphere,
        };
        return;
    }
    let dimension: i64 = split_axis(spheres, order, start, end);
    sort_centers(spheres, order, start, end, dimension);
    let middle: i64 = (start + end) / 2;
    let left: i64 = node + 1;
    let right: i64 = node + (2 * (middle - start));
    build_bvh(spheres, order, nodes, start, middle, left);
    build_bvh(spheres, order, nodes, middle, end, right);
    nodes[node as usize] = Node {
        bounds: enclose(nodes[left as usize].bounds, nodes[right as usize].bounds),
        left: left,
        right: right,
        sphere: (-1),
    };
}

fn hits_box(bounds: Box, ray: Ray, inverse: Vec3, limit: f64) -> bool {
    let mut near: f64 = 0.0001;
    let mut far: f64 = limit;
    let mut dimension: i64 = 0;
    while dimension < 3 {
        let origin: f64 = axis(ray.origin, dimension);
        let low: f64 = axis(bounds.low, dimension);
        let high: f64 = axis(bounds.high, dimension);
        let direction: f64 = axis(ray.direction, dimension);
        if direction == 0.0 {
            if (origin < low) || (origin > high) {
                return false;
            }
        } else {
            let inv: f64 = axis(inverse, dimension);
            let a: f64 = (low - origin) * inv;
            let b: f64 = (high - origin) * inv;
            near = maximum(near, minimum(a, b));
            far = minimum(far, maximum(a, b));
            if far < near {
                return false;
            }
        }
        dimension = dimension + 1;
    }
    return true;
}

fn hit_sphere(sphere: Sphere, ray: Ray, limit: f64) -> f64 {
    let relative: Vec3 = sub(ray.origin, sphere.center);
    let a: f64 = dot(ray.direction, ray.direction);
    let half_b: f64 = dot(relative, ray.direction);
    let c: f64 = dot(relative, relative) - (sphere.radius * sphere.radius);
    let discriminant: f64 = (half_b * half_b) - (a * c);
    if discriminant < 0.0 {
        return limit;
    }
    let root: f64 = (discriminant).sqrt();
    let nearest: f64 = ((-half_b) - root) / a;
    if (nearest > 0.0001) && (nearest < limit) {
        return nearest;
    }
    let farthest: f64 = ((-half_b) + root) / a;
    if (farthest > 0.0001) && (farthest < limit) {
        return farthest;
    }
    return limit;
}

fn traverse(
    spheres: &[Sphere],
    nodes: &[Node],
    index: i64,
    ray: Ray,
    inverse: Vec3,
    limit: f64,
) -> Hit {
    let node: Node = nodes[index as usize];
    if !hits_box(node.bounds, ray, inverse, limit) {
        return Hit {
            distance: limit,
            sphere: (-1),
        };
    }
    if node.sphere >= 0 {
        let distance: f64 = hit_sphere(spheres[node.sphere as usize], ray, limit);
        if distance < limit {
            return Hit {
                distance: distance,
                sphere: node.sphere,
            };
        }
        return Hit {
            distance: limit,
            sphere: (-1),
        };
    }
    let left: Hit = traverse(spheres, nodes, node.left, ray, inverse, limit);
    let right: Hit = traverse(spheres, nodes, node.right, ray, inverse, left.distance);
    if right.sphere >= 0 {
        return right;
    }
    return left;
}

fn inverse_component(n: f64) -> f64 {
    if n == 0.0 {
        return 0.0;
    }
    return 1.0 / n;
}

fn reflection(direction: Vec3, normal: Vec3) -> Vec3 {
    return sub(direction, scale(normal, 2.0 * dot(direction, normal)));
}

fn reflectance(cosine: f64, ratio: f64) -> f64 {
    let base: f64 = (1.0 - ratio) / (1.0 + ratio);
    let squared: f64 = base * base;
    let rest: f64 = 1.0 - cosine;
    let rest2: f64 = rest * rest;
    return squared + ((1.0 - squared) * ((rest2 * rest2) * rest));
}

fn refraction(direction: Vec3, normal: Vec3, ratio: f64, random: f64) -> Vec3 {
    let cosine: f64 = minimum(dot(scale(direction, -1.0), normal), 1.0);
    let perpendicular: Vec3 = scale(add(direction, scale(normal, cosine)), ratio);
    let parallel_squared: f64 = 1.0 - dot(perpendicular, perpendicular);
    if (parallel_squared < 0.0) || (random < reflectance(cosine, ratio)) {
        return reflection(direction, normal);
    }
    return sub(perpendicular, scale(normal, (parallel_squared).sqrt()));
}

fn sky(direction: Vec3) -> Vec3 {
    let tint: f64 = 0.5 * (direction.y + 1.0);
    return add(
        scale(
            Vec3 {
                x: 1.0,
                y: 1.0,
                z: 1.0,
            },
            1.0 - tint,
        ),
        scale(
            Vec3 {
                x: 0.5,
                y: 0.7,
                z: 1.0,
            },
            tint,
        ),
    );
}

fn scatter_diffuse(color: Vec3, normal: Vec3, rng: &mut Rng) -> Scatter {
    let random: Vec3 = unit(random_ball(rng));
    let mut outgoing: Vec3 = add(normal, random);
    if dot(outgoing, outgoing) < 1e-07 {
        outgoing = normal;
    }
    return Scatter {
        outgoing: outgoing,
        tint: color,
        absorbed: false,
    };
}

fn scatter_metal(color: Vec3, fuzz: f64, direction: Vec3, normal: Vec3, rng: &mut Rng) -> Scatter {
    let reflected: Vec3 = reflection(direction, normal);
    let outgoing: Vec3 = add(reflected, scale(random_ball(rng), fuzz));
    return Scatter {
        outgoing: outgoing,
        tint: color,
        absorbed: (dot(outgoing, normal) <= 0.0),
    };
}

fn scatter_glass(index: f64, direction: Vec3, normal: Vec3, front: bool, rng: &mut Rng) -> Scatter {
    let mut ratio: f64 = index;
    if front {
        ratio = 1.0 / ratio;
    }
    let outgoing: Vec3 = refraction(direction, normal, ratio, random_unit(rng));
    return Scatter {
        outgoing: outgoing,
        tint: Vec3 {
            x: 1.0,
            y: 1.0,
            z: 1.0,
        },
        absorbed: false,
    };
}

fn scatter_material(
    material: Material,
    direction: Vec3,
    normal: Vec3,
    front: bool,
    rng: &mut Rng,
) -> Scatter {
    match material {
        Material::Diffuse(color) => scatter_diffuse(color, normal, rng),
        Material::Metal(color, fuzz) => scatter_metal(color, fuzz, direction, normal, rng),
        Material::Glass(index) => scatter_glass(index, direction, normal, front, rng),
    }
}

fn trace_ray(spheres: &[Sphere], nodes: &[Node], initial: Ray, rng: &mut Rng) -> Vec3 {
    let mut ray: Ray = initial;
    let mut attenuation: Vec3 = Vec3 {
        x: 1.0,
        y: 1.0,
        z: 1.0,
    };
    let mut bounce: i64 = 0;
    while bounce < 6 {
        let direction: Vec3 = ray.direction;
        let inverse: Vec3 = Vec3 {
            x: inverse_component(direction.x),
            y: inverse_component(direction.y),
            z: inverse_component(direction.z),
        };
        let hit: Hit = traverse(spheres, nodes, 0, ray, inverse, 1000000.0);
        if hit.sphere < 0 {
            return multiply(attenuation, sky(direction));
        }
        let sphere: Sphere = spheres[hit.sphere as usize];
        let point: Vec3 = add(ray.origin, scale(direction, hit.distance));
        let mut normal: Vec3 = scale(sub(point, sphere.center), 1.0 / sphere.radius);
        let front: bool = dot(direction, normal) < 0.0;
        if !front {
            normal = scale(normal, -1.0);
        }
        let scatter: Scatter = scatter_material(sphere.material, direction, normal, front, rng);
        if scatter.absorbed {
            return Vec3::default();
        }
        attenuation = multiply(attenuation, scatter.tint);
        ray = Ray {
            origin: point,
            direction: unit(scatter.outgoing),
        };
        bounce = bounce + 1;
    }
    return Vec3::default();
}

fn quantize(linear: f64) -> u8 {
    return ((256.0 * minimum((linear).sqrt(), 0.999)) as i64) as u8;
}

fn hash_byte(hash: u64, byte: u8) -> u64 {
    return (hash ^ (byte as u64)).wrapping_mul(1099511628211);
}

fn render(spheres: &[Sphere], nodes: &[Node], width: i64, height: i64, samples: i64) -> u64 {
    let mut hash: u64 = ((0xcbf29ce4 as u64) << 32) | (0x84222325 as u64);
    let eye: Vec3 = Vec3 {
        x: 0.0,
        y: 1.5,
        z: 2.5,
    };
    let mut y: i64 = 0;
    while y < height {
        let mut x: i64 = 0;
        while x < width {
            let mut rng: Rng = Rng {
                state: (1851936439 + (((y * width) + x) as u64)),
            };
            let mut color: Vec3 = Vec3::default();
            let mut sample: i64 = 0;
            while sample < samples {
                let u: f64 = ((x as f64) + random_unit(&mut rng)) / (width as f64);
                let v: f64 = ((y as f64) + random_unit(&mut rng)) / (height as f64);
                let direction: Vec3 = unit(Vec3 {
                    x: ((2.4 * u) - 1.2),
                    y: (0.52 - (1.8 * v)),
                    z: (-1.6),
                });
                color = add(
                    color,
                    trace_ray(
                        spheres,
                        nodes,
                        Ray {
                            origin: eye,
                            direction: direction,
                        },
                        &mut rng,
                    ),
                );
                sample = sample + 1;
            }
            let average: Vec3 = scale(color, 1.0 / (samples as f64));
            hash = hash_byte(hash, quantize(average.x));
            hash = hash_byte(hash, quantize(average.y));
            hash = hash_byte(hash, quantize(average.z));
            x = x + 1;
        }
        y = y + 1;
    }
    return hash;
}

fn main() {
    let mut spheres = vec![Sphere::default(); (145) as usize];
    let mut nodes = vec![Node::default(); (289) as usize];
    let mut order = vec![i64::default(); (145) as usize];
    build_scene(&mut spheres);
    let mut i: i64 = 0;
    while i < 145 {
        order[i as usize] = i;
        i = i + 1;
    }
    build_bvh(&spheres, &mut order, &mut nodes, 0, 145, 0);
    println!(
        "{}",
        render(
            &spheres,
            &nodes,
            160,
            120,
            16 + (std::env::args_os().count() as i64 - 1)
        )
    );
}
