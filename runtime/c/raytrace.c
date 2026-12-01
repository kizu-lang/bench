#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#pragma STDC FP_CONTRACT OFF

typedef struct {
    double x;
    double y;
    double z;
} Vec3;

typedef struct {
    Vec3 origin;
    Vec3 direction;
} Ray;

typedef struct {
    uint64_t state;
} Rng;

typedef enum { DIFFUSE, METAL, GLASS } MaterialKind;

typedef struct {
    Vec3 color;
    double fuzz;
} Metal;

typedef struct {
    MaterialKind kind;
    union {
        Vec3 diffuse;
        Metal metal;
        double glass;
    } payload;
} Material;

typedef struct {
    Vec3 center;
    double radius;
    Material material;
} Sphere;

typedef struct {
    Vec3 low;
    Vec3 high;
} Box;

typedef struct {
    Box bounds;
    int64_t left;
    int64_t right;
    int64_t sphere;
} Node;

typedef struct {
    Vec3 outgoing;
    Vec3 tint;
    bool absorbed;
} Scatter;

typedef struct {
    double distance;
    int64_t sphere;
} Hit;

static Vec3 add(Vec3 a, Vec3 b) {
    return (Vec3){.x = (a.x + b.x), .y = (a.y + b.y), .z = (a.z + b.z)};
}

static Vec3 sub(Vec3 a, Vec3 b) {
    return (Vec3){.x = (a.x - b.x), .y = (a.y - b.y), .z = (a.z - b.z)};
}

static Vec3 scale(Vec3 a, double n) {
    return (Vec3){.x = (a.x * n), .y = (a.y * n), .z = (a.z * n)};
}

static Vec3 multiply(Vec3 a, Vec3 b) {
    return (Vec3){.x = (a.x * b.x), .y = (a.y * b.y), .z = (a.z * b.z)};
}

static double dot(Vec3 a, Vec3 b) {
    return ((a.x * b.x) + (a.y * b.y)) + (a.z * b.z);
}

static Vec3 unit(Vec3 a) {
    return scale(a, 1.0 / sqrt(dot(a, a)));
}

static double axis(Vec3 v, int64_t dimension) {
    if (dimension == 0) {
        return v.x;
    }
    if (dimension == 1) {
        return v.y;
    }
    return v.z;
}

static double minimum(double a, double b) {
    if (a < b) {
        return a;
    }
    return b;
}

static double maximum(double a, double b) {
    if (a > b) {
        return a;
    }
    return b;
}

static double random_unit(Rng * rng) {
    rng->state = ((rng->state * 1664525) + 1013904223) & 4294967295;
    return (double)((rng->state >> 8)) / 16777216.0;
}

static Vec3 random_ball(Rng * rng) {
    while (true) {
        double x = (2.0 * random_unit(rng)) - 1.0;
        double y = (2.0 * random_unit(rng)) - 1.0;
        double z = (2.0 * random_unit(rng)) - 1.0;
        Vec3 p = (Vec3){.x = x, .y = y, .z = z};
        double length_squared = dot(p, p);
        if ((length_squared < 1.0) && (length_squared > 1e-07)) {
            return p;
        }
    }
    return (Vec3){0};
}

static void build_scene(Sphere * spheres) {
    Rng rng = (Rng){.state = 1210362451};
    spheres[0] = (Sphere){.center = (Vec3){.x = 0.0, .y = (-100.55), .z = (-6.5)}, .radius = 100.0, .material = (Material){.kind = DIFFUSE, .payload.diffuse = (Vec3){.x = 0.55, .y = 0.55, .z = 0.56}}};
    int64_t index = 1;
    while (index < 145) {
        int64_t cell = index - 1;
        int64_t kind = cell % 3;
        double jitter_x = random_unit(&rng);
        double jitter_z = random_unit(&rng);
        double radius = 0.19 + (0.12 * random_unit(&rng));
        double r = 0.25 + (0.7 * random_unit(&rng));
        double g = 0.25 + (0.7 * random_unit(&rng));
        double b = 0.25 + (0.7 * random_unit(&rng));
        double fuzz = 0.35 * random_unit(&rng);
        Material material = (Material){.kind = DIFFUSE, .payload.diffuse = (Vec3){.x = r, .y = g, .z = b}};
        if (kind == 1) {
            material = (Material){.kind = METAL, .payload.metal = {(Vec3){.x = r, .y = g, .z = b}, fuzz}};
        }
        if (kind == 2) {
            material = (Material){.kind = GLASS, .payload.glass = 1.5};
        }
        double x = (((double)((cell % 12)) - 5.5) * 0.82) + (jitter_x * 0.18);
        double z = ((-2.2) - ((double)((cell / 12)) * 0.82)) - (jitter_z * 0.18);
        spheres[index] = (Sphere){.center = (Vec3){.x = x, .y = (radius - 0.55), .z = z}, .radius = radius, .material = material};
        index = index + 1;
    }
}

static Box sphere_box(Sphere sphere) {
    double radius = sphere.radius;
    Vec3 extent = (Vec3){.x = radius, .y = radius, .z = radius};
    return (Box){.low = sub(sphere.center, extent), .high = add(sphere.center, extent)};
}

static Box enclose(Box a, Box b) {
    Vec3 low = (Vec3){.x = minimum(a.low.x, b.low.x), .y = minimum(a.low.y, b.low.y), .z = minimum(a.low.z, b.low.z)};
    Vec3 high = (Vec3){.x = maximum(a.high.x, b.high.x), .y = maximum(a.high.y, b.high.y), .z = maximum(a.high.z, b.high.z)};
    return (Box){.low = low, .high = high};
}

static int64_t split_axis(const Sphere * spheres, const int64_t * order, int64_t start, int64_t end) {
    Vec3 point = spheres[order[start]].center;
    Box bounds = (Box){.low = point, .high = point};
    int64_t i = start + 1;
    while (i < end) {
        Vec3 p = spheres[order[i]].center;
        bounds = enclose(bounds, (Box){.low = p, .high = p});
        i = i + 1;
    }
    Vec3 extent = sub(bounds.high, bounds.low);
    int64_t dimension = 0;
    if (extent.y > extent.x) {
        dimension = 1;
    }
    if (extent.z > axis(extent, dimension)) {
        dimension = 2;
    }
    return dimension;
}

static void sort_centers(const Sphere * spheres, int64_t * order, int64_t start, int64_t end, int64_t dimension) {
    int64_t i = start + 1;
    while (i < end) {
        int64_t sphere = order[i];
        double coordinate = axis(spheres[sphere].center, dimension);
        int64_t j = i;
        while ((j > start) && (axis(spheres[order[(j - 1)]].center, dimension) > coordinate)) {
            order[j] = order[(j - 1)];
            j = j - 1;
        }
        order[j] = sphere;
        i = i + 1;
    }
}

static void build_bvh(const Sphere * spheres, int64_t * order, Node * nodes, int64_t start, int64_t end, int64_t node) {
    if ((end - start) == 1) {
        int64_t sphere = order[start];
        nodes[node] = (Node){.bounds = sphere_box(spheres[sphere]), .left = (-1), .right = (-1), .sphere = sphere};
        return;
    }
    int64_t dimension = split_axis(spheres, order, start, end);
    sort_centers(spheres, order, start, end, dimension);
    int64_t middle = (start + end) / 2;
    int64_t left = node + 1;
    int64_t right = node + (2 * (middle - start));
    build_bvh(spheres, order, nodes, start, middle, left);
    build_bvh(spheres, order, nodes, middle, end, right);
    nodes[node] = (Node){.bounds = enclose(nodes[left].bounds, nodes[right].bounds), .left = left, .right = right, .sphere = (-1)};
}

static bool hits_box(Box bounds, Ray ray, Vec3 inverse, double limit) {
    double near = 0.0001;
    double far = limit;
    int64_t dimension = 0;
    while (dimension < 3) {
        double origin = axis(ray.origin, dimension);
        double low = axis(bounds.low, dimension);
        double high = axis(bounds.high, dimension);
        double direction = axis(ray.direction, dimension);
        if (direction == 0.0) {
            if ((origin < low) || (origin > high)) {
                return false;
            }
        } else {
            double inv = axis(inverse, dimension);
            double a = (low - origin) * inv;
            double b = (high - origin) * inv;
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

static double hit_sphere(Sphere sphere, Ray ray, double limit) {
    Vec3 relative = sub(ray.origin, sphere.center);
    double a = dot(ray.direction, ray.direction);
    double half_b = dot(relative, ray.direction);
    double c = dot(relative, relative) - (sphere.radius * sphere.radius);
    double discriminant = (half_b * half_b) - (a * c);
    if (discriminant < 0.0) {
        return limit;
    }
    double root = sqrt(discriminant);
    double nearest = ((-half_b) - root) / a;
    if ((nearest > 0.0001) && (nearest < limit)) {
        return nearest;
    }
    double farthest = ((-half_b) + root) / a;
    if ((farthest > 0.0001) && (farthest < limit)) {
        return farthest;
    }
    return limit;
}

static Hit traverse(const Sphere * spheres, const Node * nodes, int64_t index, Ray ray, Vec3 inverse, double limit) {
    Node node = nodes[index];
    if (!hits_box(node.bounds, ray, inverse, limit)) {
        return (Hit){.distance = limit, .sphere = (-1)};
    }
    if (node.sphere >= 0) {
        double distance = hit_sphere(spheres[node.sphere], ray, limit);
        if (distance < limit) {
            return (Hit){.distance = distance, .sphere = node.sphere};
        }
        return (Hit){.distance = limit, .sphere = (-1)};
    }
    Hit left = traverse(spheres, nodes, node.left, ray, inverse, limit);
    Hit right = traverse(spheres, nodes, node.right, ray, inverse, left.distance);
    if (right.sphere >= 0) {
        return right;
    }
    return left;
}

static double inverse_component(double n) {
    if (n == 0.0) {
        return 0.0;
    }
    return 1.0 / n;
}

static Vec3 reflection(Vec3 direction, Vec3 normal) {
    return sub(direction, scale(normal, 2.0 * dot(direction, normal)));
}

static double reflectance(double cosine, double ratio) {
    double base = (1.0 - ratio) / (1.0 + ratio);
    double squared = base * base;
    double rest = 1.0 - cosine;
    double rest2 = rest * rest;
    return squared + ((1.0 - squared) * ((rest2 * rest2) * rest));
}

static Vec3 refraction(Vec3 direction, Vec3 normal, double ratio, double random) {
    double cosine = minimum(dot(scale(direction, -1.0), normal), 1.0);
    Vec3 perpendicular = scale(add(direction, scale(normal, cosine)), ratio);
    double parallel_squared = 1.0 - dot(perpendicular, perpendicular);
    if ((parallel_squared < 0.0) || (random < reflectance(cosine, ratio))) {
        return reflection(direction, normal);
    }
    return sub(perpendicular, scale(normal, sqrt(parallel_squared)));
}

static Vec3 sky(Vec3 direction) {
    double tint = 0.5 * (direction.y + 1.0);
    return add(scale((Vec3){.x = 1.0, .y = 1.0, .z = 1.0}, 1.0 - tint), scale((Vec3){.x = 0.5, .y = 0.7, .z = 1.0}, tint));
}

static Scatter scatter_diffuse(Vec3 color, Vec3 normal, Rng * rng) {
    Vec3 random = unit(random_ball(rng));
    Vec3 outgoing = add(normal, random);
    if (dot(outgoing, outgoing) < 1e-07) {
        outgoing = normal;
    }
    return (Scatter){.outgoing = outgoing, .tint = color, .absorbed = false};
}

static Scatter scatter_metal(Vec3 color, double fuzz, Vec3 direction, Vec3 normal, Rng * rng) {
    Vec3 reflected = reflection(direction, normal);
    Vec3 outgoing = add(reflected, scale(random_ball(rng), fuzz));
    return (Scatter){.outgoing = outgoing, .tint = color, .absorbed = (dot(outgoing, normal) <= 0.0)};
}

static Scatter scatter_glass(double index, Vec3 direction, Vec3 normal, bool front, Rng * rng) {
    double ratio = index;
    if (front) {
        ratio = 1.0 / ratio;
    }
    Vec3 outgoing = refraction(direction, normal, ratio, random_unit(rng));
    return (Scatter){.outgoing = outgoing, .tint = (Vec3){.x = 1.0, .y = 1.0, .z = 1.0}, .absorbed = false};
}

static Scatter scatter_material(Material material, Vec3 direction, Vec3 normal, bool front, Rng * rng) {
    switch (material.kind) {
    case DIFFUSE:
        return scatter_diffuse(material.payload.diffuse, normal, rng);
    case METAL:
        return scatter_metal(material.payload.metal.color, material.payload.metal.fuzz, direction, normal, rng);
    case GLASS:
        return scatter_glass(material.payload.glass, direction, normal, front, rng);
    }
    abort();
}

static Vec3 trace_ray(const Sphere * spheres, const Node * nodes, Ray initial, Rng * rng) {
    Ray ray = initial;
    Vec3 attenuation = (Vec3){.x = 1.0, .y = 1.0, .z = 1.0};
    int64_t bounce = 0;
    while (bounce < 6) {
        Vec3 direction = ray.direction;
        Vec3 inverse = (Vec3){.x = inverse_component(direction.x), .y = inverse_component(direction.y), .z = inverse_component(direction.z)};
        Hit hit = traverse(spheres, nodes, 0, ray, inverse, 1000000.0);
        if (hit.sphere < 0) {
            return multiply(attenuation, sky(direction));
        }
        Sphere sphere = spheres[hit.sphere];
        Vec3 point = add(ray.origin, scale(direction, hit.distance));
        Vec3 normal = scale(sub(point, sphere.center), 1.0 / sphere.radius);
        bool front = dot(direction, normal) < 0.0;
        if (!front) {
            normal = scale(normal, -1.0);
        }
        Scatter scatter = scatter_material(sphere.material, direction, normal, front, rng);
        if (scatter.absorbed) {
            return (Vec3){0};
        }
        attenuation = multiply(attenuation, scatter.tint);
        ray = (Ray){.origin = point, .direction = unit(scatter.outgoing)};
        bounce = bounce + 1;
    }
    return (Vec3){0};
}

static uint8_t quantize(double linear) {
    return (uint8_t)((int64_t)((256.0 * minimum(sqrt(linear), 0.999))));
}

static uint64_t hash_byte(uint64_t hash, uint8_t byte) {
    return (hash ^ (uint64_t)(byte)) * 1099511628211;
}

static uint64_t render(const Sphere * spheres, const Node * nodes, int64_t width, int64_t height, int64_t samples) {
    uint64_t hash = ((uint64_t)(0xcbf29ce4) << 32) | (uint64_t)(0x84222325);
    Vec3 eye = (Vec3){.x = 0.0, .y = 1.5, .z = 2.5};
    int64_t y = 0;
    while (y < height) {
        int64_t x = 0;
        while (x < width) {
            Rng rng = (Rng){.state = (1851936439 + (uint64_t)(((y * width) + x)))};
            Vec3 color = (Vec3){0};
            int64_t sample = 0;
            while (sample < samples) {
                double u = ((double)(x) + random_unit(&rng)) / (double)(width);
                double v = ((double)(y) + random_unit(&rng)) / (double)(height);
                Vec3 direction = unit((Vec3){.x = ((2.4 * u) - 1.2), .y = (0.52 - (1.8 * v)), .z = (-1.6)});
                color = add(color, trace_ray(spheres, nodes, (Ray){.origin = eye, .direction = direction}, &rng));
                sample = sample + 1;
            }
            Vec3 average = scale(color, 1.0 / (double)(samples));
            hash = hash_byte(hash, quantize(average.x));
            hash = hash_byte(hash, quantize(average.y));
            hash = hash_byte(hash, quantize(average.z));
            x = x + 1;
        }
        y = y + 1;
    }
    return hash;
}

int main(int argc, char **argv) {
    Sphere *spheres = calloc((size_t)(145), sizeof(*spheres));
    if (spheres == NULL) abort();
    Node *nodes = calloc((size_t)(289), sizeof(*nodes));
    if (nodes == NULL) abort();
    int64_t *order = calloc((size_t)(145), sizeof(*order));
    if (order == NULL) abort();
    build_scene(spheres);
    int64_t i = 0;
    while (i < 145) {
        order[i] = i;
        i = i + 1;
    }
    build_bvh(spheres, order, nodes, 0, 145, 0);
    printf("%llu\n", (unsigned long long)(render(spheres, nodes, 160, 120, 16 + (argc - 1))));
    free(order);
    free(nodes);
    free(spheres);
    return 0;
}
