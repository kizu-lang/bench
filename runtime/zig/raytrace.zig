const std = @import("std");

const Vec3 = struct {
    x: f64 = 0.0,
    y: f64 = 0.0,
    z: f64 = 0.0,
};

const Ray = struct {
    origin: Vec3 = .{},
    direction: Vec3 = .{},
};

const Rng = struct {
    state: u64 = 0,
};

const Metal = struct {
    color: Vec3,
    fuzz: f64,
};

const Material = union(enum) {
    diffuse: Vec3,
    metal: Metal,
    glass: f64,
};

const Sphere = struct {
    center: Vec3 = .{},
    radius: f64 = 0.0,
    material: Material = .{ .diffuse = .{} },
};

const Box = struct {
    low: Vec3 = .{},
    high: Vec3 = .{},
};

const Node = struct {
    bounds: Box = .{},
    left: i64 = 0,
    right: i64 = 0,
    sphere: i64 = 0,
};

const Scatter = struct {
    outgoing: Vec3 = .{},
    tint: Vec3 = .{},
    absorbed: bool = false,
};

const Hit = struct {
    distance: f64 = 0.0,
    sphere: i64 = 0,
};

fn add(a: Vec3, b: Vec3) Vec3 {
    return .{ .x = (a.x + b.x), .y = (a.y + b.y), .z = (a.z + b.z) };
}

fn sub(a: Vec3, b: Vec3) Vec3 {
    return .{ .x = (a.x - b.x), .y = (a.y - b.y), .z = (a.z - b.z) };
}

fn scale(a: Vec3, n: f64) Vec3 {
    return .{ .x = (a.x * n), .y = (a.y * n), .z = (a.z * n) };
}

fn multiply(a: Vec3, b: Vec3) Vec3 {
    return .{ .x = (a.x * b.x), .y = (a.y * b.y), .z = (a.z * b.z) };
}

fn dot(a: Vec3, b: Vec3) f64 {
    return ((a.x * b.x) + (a.y * b.y)) + (a.z * b.z);
}

fn unit(a: Vec3) Vec3 {
    return scale(a, 1.0 / @sqrt(dot(a, a)));
}

fn axis(v: Vec3, dimension: i64) f64 {
    if (dimension == 0) {
        return v.x;
    }
    if (dimension == 1) {
        return v.y;
    }
    return v.z;
}

fn minimum(a: f64, b: f64) f64 {
    if (a < b) {
        return a;
    }
    return b;
}

fn maximum(a: f64, b: f64) f64 {
    if (a > b) {
        return a;
    }
    return b;
}

fn random_unit(rng: *Rng) f64 {
    rng.state = ((rng.state * 1664525) + 1013904223) & 4294967295;
    return @as(f64, @floatFromInt((rng.state >> 8))) / 16777216.0;
}

fn random_ball(rng: *Rng) Vec3 {
    while (true) {
        const x: f64 = (2.0 * random_unit(rng)) - 1.0;
        const y: f64 = (2.0 * random_unit(rng)) - 1.0;
        const z: f64 = (2.0 * random_unit(rng)) - 1.0;
        const p: Vec3 = .{ .x = x, .y = y, .z = z };
        const length_squared: f64 = dot(p, p);
        if ((length_squared < 1.0) and (length_squared > 1e-07)) {
            return p;
        }
    }
    return .{};
}

fn build_scene(spheres: []Sphere) void {
    var rng: Rng = .{ .state = 1210362451 };
    spheres[@intCast(0)] = .{ .center = .{ .x = 0.0, .y = (-100.55), .z = (-6.5) }, .radius = 100.0, .material = .{ .diffuse = .{ .x = 0.55, .y = 0.55, .z = 0.56 } } };
    var index: i64 = 1;
    while (index < 145) {
        const cell: i64 = index - 1;
        const kind: i64 = @rem(cell, 3);
        const jitter_x: f64 = random_unit(&rng);
        const jitter_z: f64 = random_unit(&rng);
        const radius: f64 = 0.19 + (0.12 * random_unit(&rng));
        const r: f64 = 0.25 + (0.7 * random_unit(&rng));
        const g: f64 = 0.25 + (0.7 * random_unit(&rng));
        const b: f64 = 0.25 + (0.7 * random_unit(&rng));
        const fuzz: f64 = 0.35 * random_unit(&rng);
        var material: Material = .{ .diffuse = .{ .x = r, .y = g, .z = b } };
        if (kind == 1) {
            material = .{ .metal = .{ .color = .{ .x = r, .y = g, .z = b }, .fuzz = fuzz } };
        }
        if (kind == 2) {
            material = .{ .glass = 1.5 };
        }
        const x: f64 = ((@as(f64, @floatFromInt(@rem(cell, 12))) - 5.5) * 0.82) + (jitter_x * 0.18);
        const z: f64 = ((-2.2) - (@as(f64, @floatFromInt(@divTrunc(cell, 12))) * 0.82)) - (jitter_z * 0.18);
        spheres[@intCast(index)] = .{ .center = .{ .x = x, .y = (radius - 0.55), .z = z }, .radius = radius, .material = material };
        index = index + 1;
    }
}

fn sphere_box(sphere: Sphere) Box {
    const radius: f64 = sphere.radius;
    const extent: Vec3 = .{ .x = radius, .y = radius, .z = radius };
    return .{ .low = sub(sphere.center, extent), .high = add(sphere.center, extent) };
}

fn enclose(a: Box, b: Box) Box {
    const low: Vec3 = .{ .x = minimum(a.low.x, b.low.x), .y = minimum(a.low.y, b.low.y), .z = minimum(a.low.z, b.low.z) };
    const high: Vec3 = .{ .x = maximum(a.high.x, b.high.x), .y = maximum(a.high.y, b.high.y), .z = maximum(a.high.z, b.high.z) };
    return .{ .low = low, .high = high };
}

fn split_axis(spheres: []const Sphere, order: []const i64, start: i64, end: i64) i64 {
    const point: Vec3 = spheres[@intCast(order[@intCast(start)])].center;
    var bounds: Box = .{ .low = point, .high = point };
    var i: i64 = start + 1;
    while (i < end) {
        const p: Vec3 = spheres[@intCast(order[@intCast(i)])].center;
        bounds = enclose(bounds, .{ .low = p, .high = p });
        i = i + 1;
    }
    const extent: Vec3 = sub(bounds.high, bounds.low);
    var dimension: i64 = 0;
    if (extent.y > extent.x) {
        dimension = 1;
    }
    if (extent.z > axis(extent, dimension)) {
        dimension = 2;
    }
    return dimension;
}

fn sort_centers(spheres: []const Sphere, order: []i64, start: i64, end: i64, dimension: i64) void {
    var i: i64 = start + 1;
    while (i < end) {
        const sphere: i64 = order[@intCast(i)];
        const coordinate: f64 = axis(spheres[@intCast(sphere)].center, dimension);
        var j: i64 = i;
        while ((j > start) and (axis(spheres[@intCast(order[@intCast((j - 1))])].center, dimension) > coordinate)) {
            order[@intCast(j)] = order[@intCast((j - 1))];
            j = j - 1;
        }
        order[@intCast(j)] = sphere;
        i = i + 1;
    }
}

fn build_bvh(spheres: []const Sphere, order: []i64, nodes: []Node, start: i64, end: i64, node: i64) void {
    if ((end - start) == 1) {
        const sphere: i64 = order[@intCast(start)];
        nodes[@intCast(node)] = .{ .bounds = sphere_box(spheres[@intCast(sphere)]), .left = (-1), .right = (-1), .sphere = sphere };
        return;
    }
    const dimension: i64 = split_axis(spheres, order, start, end);
    sort_centers(spheres, order, start, end, dimension);
    const middle: i64 = @divTrunc((start + end), 2);
    const left: i64 = node + 1;
    const right: i64 = node + (2 * (middle - start));
    build_bvh(spheres, order, nodes, start, middle, left);
    build_bvh(spheres, order, nodes, middle, end, right);
    nodes[@intCast(node)] = .{ .bounds = enclose(nodes[@intCast(left)].bounds, nodes[@intCast(right)].bounds), .left = left, .right = right, .sphere = (-1) };
}

fn hits_box(bounds: Box, ray: Ray, inverse: Vec3, limit: f64) bool {
    var near: f64 = 0.0001;
    var far: f64 = limit;
    var dimension: i64 = 0;
    while (dimension < 3) {
        const origin: f64 = axis(ray.origin, dimension);
        const low: f64 = axis(bounds.low, dimension);
        const high: f64 = axis(bounds.high, dimension);
        const direction: f64 = axis(ray.direction, dimension);
        if (direction == 0.0) {
            if ((origin < low) or (origin > high)) {
                return false;
            }
        } else {
            const inv: f64 = axis(inverse, dimension);
            const a: f64 = (low - origin) * inv;
            const b: f64 = (high - origin) * inv;
            near = maximum(near, minimum(a, b));
            far = minimum(far, maximum(a, b));
            if (far < near) {
                return false;
            }
        }
        dimension = dimension + 1;
    }
    return true;
}

fn hit_sphere(sphere: Sphere, ray: Ray, limit: f64) f64 {
    const relative: Vec3 = sub(ray.origin, sphere.center);
    const a: f64 = dot(ray.direction, ray.direction);
    const half_b: f64 = dot(relative, ray.direction);
    const c: f64 = dot(relative, relative) - (sphere.radius * sphere.radius);
    const discriminant: f64 = (half_b * half_b) - (a * c);
    if (discriminant < 0.0) {
        return limit;
    }
    const root: f64 = @sqrt(discriminant);
    const nearest: f64 = ((-half_b) - root) / a;
    if ((nearest > 0.0001) and (nearest < limit)) {
        return nearest;
    }
    const farthest: f64 = ((-half_b) + root) / a;
    if ((farthest > 0.0001) and (farthest < limit)) {
        return farthest;
    }
    return limit;
}

fn traverse(spheres: []const Sphere, nodes: []const Node, index: i64, ray: Ray, inverse: Vec3, limit: f64) Hit {
    const node: Node = nodes[@intCast(index)];
    if (!hits_box(node.bounds, ray, inverse, limit)) {
        return .{ .distance = limit, .sphere = (-1) };
    }
    if (node.sphere >= 0) {
        const distance: f64 = hit_sphere(spheres[@intCast(node.sphere)], ray, limit);
        if (distance < limit) {
            return .{ .distance = distance, .sphere = node.sphere };
        }
        return .{ .distance = limit, .sphere = (-1) };
    }
    const left: Hit = traverse(spheres, nodes, node.left, ray, inverse, limit);
    const right: Hit = traverse(spheres, nodes, node.right, ray, inverse, left.distance);
    if (right.sphere >= 0) {
        return right;
    }
    return left;
}

fn inverse_component(n: f64) f64 {
    if (n == 0.0) {
        return 0.0;
    }
    return 1.0 / n;
}

fn reflection(direction: Vec3, normal: Vec3) Vec3 {
    return sub(direction, scale(normal, 2.0 * dot(direction, normal)));
}

fn reflectance(cosine: f64, ratio: f64) f64 {
    const base: f64 = (1.0 - ratio) / (1.0 + ratio);
    const squared: f64 = base * base;
    const rest: f64 = 1.0 - cosine;
    const rest2: f64 = rest * rest;
    return squared + ((1.0 - squared) * ((rest2 * rest2) * rest));
}

fn refraction(direction: Vec3, normal: Vec3, ratio: f64, random: f64) Vec3 {
    const cosine: f64 = minimum(dot(scale(direction, -1.0), normal), 1.0);
    const perpendicular: Vec3 = scale(add(direction, scale(normal, cosine)), ratio);
    const parallel_squared: f64 = 1.0 - dot(perpendicular, perpendicular);
    if ((parallel_squared < 0.0) or (random < reflectance(cosine, ratio))) {
        return reflection(direction, normal);
    }
    return sub(perpendicular, scale(normal, @sqrt(parallel_squared)));
}

fn sky(direction: Vec3) Vec3 {
    const tint: f64 = 0.5 * (direction.y + 1.0);
    return add(scale(.{ .x = 1.0, .y = 1.0, .z = 1.0 }, 1.0 - tint), scale(.{ .x = 0.5, .y = 0.7, .z = 1.0 }, tint));
}

fn scatter_diffuse(color: Vec3, normal: Vec3, rng: *Rng) Scatter {
    const random: Vec3 = unit(random_ball(rng));
    var outgoing: Vec3 = add(normal, random);
    if (dot(outgoing, outgoing) < 1e-07) {
        outgoing = normal;
    }
    return .{ .outgoing = outgoing, .tint = color, .absorbed = false };
}

fn scatter_metal(color: Vec3, fuzz: f64, direction: Vec3, normal: Vec3, rng: *Rng) Scatter {
    const reflected: Vec3 = reflection(direction, normal);
    const outgoing: Vec3 = add(reflected, scale(random_ball(rng), fuzz));
    return .{ .outgoing = outgoing, .tint = color, .absorbed = (dot(outgoing, normal) <= 0.0) };
}

fn scatter_glass(index: f64, direction: Vec3, normal: Vec3, front: bool, rng: *Rng) Scatter {
    var ratio: f64 = index;
    if (front) {
        ratio = 1.0 / ratio;
    }
    const outgoing: Vec3 = refraction(direction, normal, ratio, random_unit(rng));
    return .{ .outgoing = outgoing, .tint = .{ .x = 1.0, .y = 1.0, .z = 1.0 }, .absorbed = false };
}

fn scatter_material(material: Material, direction: Vec3, normal: Vec3, front: bool, rng: *Rng) Scatter {
    return switch (material) {
        .diffuse => |color| scatter_diffuse(color, normal, rng),
        .metal => |metal| scatter_metal(metal.color, metal.fuzz, direction, normal, rng),
        .glass => |index| scatter_glass(index, direction, normal, front, rng),
    };
}

fn trace_ray(spheres: []const Sphere, nodes: []const Node, initial: Ray, rng: *Rng) Vec3 {
    var ray: Ray = initial;
    var attenuation: Vec3 = .{ .x = 1.0, .y = 1.0, .z = 1.0 };
    var bounce: i64 = 0;
    while (bounce < 6) {
        const direction: Vec3 = ray.direction;
        const inverse: Vec3 = .{ .x = inverse_component(direction.x), .y = inverse_component(direction.y), .z = inverse_component(direction.z) };
        const hit: Hit = traverse(spheres, nodes, 0, ray, inverse, 1000000.0);
        if (hit.sphere < 0) {
            return multiply(attenuation, sky(direction));
        }
        const sphere: Sphere = spheres[@intCast(hit.sphere)];
        const point: Vec3 = add(ray.origin, scale(direction, hit.distance));
        var normal: Vec3 = scale(sub(point, sphere.center), 1.0 / sphere.radius);
        const front: bool = dot(direction, normal) < 0.0;
        if (!front) {
            normal = scale(normal, -1.0);
        }
        const scatter: Scatter = scatter_material(sphere.material, direction, normal, front, rng);
        if (scatter.absorbed) {
            return .{};
        }
        attenuation = multiply(attenuation, scatter.tint);
        ray = .{ .origin = point, .direction = unit(scatter.outgoing) };
        bounce = bounce + 1;
    }
    return .{};
}

fn quantize(linear: f64) u8 {
    return @as(u8, @intCast(@as(i64, @intFromFloat((256.0 * minimum(@sqrt(linear), 0.999))))));
}

fn hash_byte(hash: u64, byte: u8) u64 {
    return (hash ^ @as(u64, @intCast(byte))) *% 1099511628211;
}

fn render(spheres: []const Sphere, nodes: []const Node, width: i64, height: i64, samples: i64) u64 {
    var hash: u64 = (@as(u64, @intCast(0xcbf29ce4)) << 32) | @as(u64, @intCast(0x84222325));
    const eye: Vec3 = .{ .x = 0.0, .y = 1.5, .z = 2.5 };
    var y: i64 = 0;
    while (y < height) {
        var x: i64 = 0;
        while (x < width) {
            var rng: Rng = .{ .state = (1851936439 + @as(u64, @intCast(((y * width) + x)))) };
            var color: Vec3 = .{};
            var sample: i64 = 0;
            while (sample < samples) {
                const u: f64 = (@as(f64, @floatFromInt(x)) + random_unit(&rng)) / @as(f64, @floatFromInt(width));
                const v: f64 = (@as(f64, @floatFromInt(y)) + random_unit(&rng)) / @as(f64, @floatFromInt(height));
                const direction: Vec3 = unit(.{ .x = ((2.4 * u) - 1.2), .y = (0.52 - (1.8 * v)), .z = (-1.6) });
                color = add(color, trace_ray(spheres, nodes, .{ .origin = eye, .direction = direction }, &rng));
                sample = sample + 1;
            }
            const average: Vec3 = scale(color, 1.0 / @as(f64, @floatFromInt(samples)));
            hash = hash_byte(hash, quantize(average.x));
            hash = hash_byte(hash, quantize(average.y));
            hash = hash_byte(hash, quantize(average.z));
            x = x + 1;
        }
        y = y + 1;
    }
    return hash;
}

pub fn main(init: std.process.Init.Minimal) !void {
    const spheres = std.heap.page_allocator.alloc(Sphere, @intCast(145)) catch @panic("out of memory");
    defer std.heap.page_allocator.free(spheres);
    @memset(spheres, .{});
    const nodes = std.heap.page_allocator.alloc(Node, @intCast(289)) catch @panic("out of memory");
    defer std.heap.page_allocator.free(nodes);
    @memset(nodes, .{});
    const order = std.heap.page_allocator.alloc(i64, @intCast(145)) catch @panic("out of memory");
    defer std.heap.page_allocator.free(order);
    @memset(order, 0);
    build_scene(spheres);
    var i: i64 = 0;
    while (i < 145) {
        order[@intCast(i)] = i;
        i = i + 1;
    }
    build_bvh(spheres, order, nodes, 0, 145, 0);
    var output_buffer: [64]u8 = undefined;
    const io = std.Io.Threaded.global_single_threaded.io();
    var output = std.Io.File.stdout().writerStreaming(io, &output_buffer);
    try output.interface.print("{d}\n", .{render(spheres, nodes, 160, 120, 16 + (@as(i64, @intCast(init.args.vector.len)) - 1))});
    try output.interface.flush();
}
