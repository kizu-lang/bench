package main

import (
	"fmt"
	"math"
	"os"
)

type Vec3 struct {
	x float64
	y float64
	z float64
}

type Ray struct {
	origin    Vec3
	direction Vec3
}

type Rng struct {
	state uint64
}

type materialKind uint8

const (
	diffuseKind materialKind = iota
	metalKind
	glassKind
)

type Material struct {
	kind      materialKind
	color     Vec3
	parameter float64
}

type Sphere struct {
	center   Vec3
	radius   float64
	material Material
}

type Box struct {
	low  Vec3
	high Vec3
}

type Node struct {
	bounds Box
	left   int64
	right  int64
	sphere int64
}

type Scatter struct {
	outgoing Vec3
	tint     Vec3
	absorbed bool
}

type Hit struct {
	distance float64
	sphere   int64
}

func add(a Vec3, b Vec3) Vec3 {
	return Vec3{(a.x + b.x), (a.y + b.y), (a.z + b.z)}
}

func sub(a Vec3, b Vec3) Vec3 {
	return Vec3{(a.x - b.x), (a.y - b.y), (a.z - b.z)}
}

func scale(a Vec3, n float64) Vec3 {
	return Vec3{float64(a.x * n), float64(a.y * n), float64(a.z * n)}
}

func multiply(a Vec3, b Vec3) Vec3 {
	return Vec3{float64(a.x * b.x), float64(a.y * b.y), float64(a.z * b.z)}
}

func dot(a Vec3, b Vec3) float64 {
	return (float64(a.x*b.x) + float64(a.y*b.y)) + float64(a.z*b.z)
}

func unit(a Vec3) Vec3 {
	return scale(a, 1.0/math.Sqrt(dot(a, a)))
}

func axis(v Vec3, dimension int64) float64 {
	if dimension == 0 {
		return v.x
	}
	if dimension == 1 {
		return v.y
	}
	return v.z
}

func minimum(a float64, b float64) float64 {
	if a < b {
		return a
	}
	return b
}

func maximum(a float64, b float64) float64 {
	if a > b {
		return a
	}
	return b
}

func random_unit(rng *Rng) float64 {
	rng.state = ((rng.state * 1664525) + 1013904223) & 4294967295
	return float64((rng.state >> 8)) / 16777216.0
}

func random_ball(rng *Rng) Vec3 {
	for {
		var x float64 = float64(2.0*random_unit(rng)) - 1.0
		var y float64 = float64(2.0*random_unit(rng)) - 1.0
		var z float64 = float64(2.0*random_unit(rng)) - 1.0
		var p Vec3 = Vec3{x, y, z}
		var length_squared float64 = dot(p, p)
		if (length_squared < 1.0) && (length_squared > 1e-07) {
			return p
		}
	}
}

func build_scene(spheres []Sphere) {
	var rng Rng = Rng{1210362451}
	spheres[0] = Sphere{Vec3{0.0, (-100.55), (-6.5)}, 100.0, Material{kind: diffuseKind, color: Vec3{0.55, 0.55, 0.56}}}
	var index int64 = 1
	for index < 145 {
		var cell int64 = index - 1
		var kind int64 = cell % 3
		var jitter_x float64 = random_unit(&rng)
		var jitter_z float64 = random_unit(&rng)
		var radius float64 = 0.19 + float64(0.12*random_unit(&rng))
		var r float64 = 0.25 + float64(0.7*random_unit(&rng))
		var g float64 = 0.25 + float64(0.7*random_unit(&rng))
		var b float64 = 0.25 + float64(0.7*random_unit(&rng))
		var fuzz float64 = float64(0.35 * random_unit(&rng))
		var material Material = Material{kind: diffuseKind, color: Vec3{r, g, b}}
		if kind == 1 {
			material = Material{kind: metalKind, color: Vec3{r, g, b}, parameter: fuzz}
		}
		if kind == 2 {
			material = Material{kind: glassKind, parameter: 1.5}
		}
		var x float64 = float64((float64((cell%12))-5.5)*0.82) + float64(jitter_x*0.18)
		var z float64 = ((-2.2) - float64(float64((cell/12))*0.82)) - float64(jitter_z*0.18)
		spheres[index] = Sphere{Vec3{x, (radius - 0.55), z}, radius, material}
		index = index + 1
	}
}

func sphere_box(sphere Sphere) Box {
	var radius float64 = sphere.radius
	var extent Vec3 = Vec3{radius, radius, radius}
	return Box{sub(sphere.center, extent), add(sphere.center, extent)}
}

func enclose(a Box, b Box) Box {
	var low Vec3 = Vec3{minimum(a.low.x, b.low.x), minimum(a.low.y, b.low.y), minimum(a.low.z, b.low.z)}
	var high Vec3 = Vec3{maximum(a.high.x, b.high.x), maximum(a.high.y, b.high.y), maximum(a.high.z, b.high.z)}
	return Box{low, high}
}

func split_axis(spheres []Sphere, order []int64, start int64, end int64) int64 {
	var point Vec3 = spheres[order[start]].center
	var bounds Box = Box{point, point}
	var i int64 = start + 1
	for i < end {
		var p Vec3 = spheres[order[i]].center
		bounds = enclose(bounds, Box{p, p})
		i = i + 1
	}
	var extent Vec3 = sub(bounds.high, bounds.low)
	var dimension int64 = 0
	if extent.y > extent.x {
		dimension = 1
	}
	if extent.z > axis(extent, dimension) {
		dimension = 2
	}
	return dimension
}

func sort_centers(spheres []Sphere, order []int64, start int64, end int64, dimension int64) {
	var i int64 = start + 1
	for i < end {
		var sphere int64 = order[i]
		var coordinate float64 = axis(spheres[sphere].center, dimension)
		var j int64 = i
		for (j > start) && (axis(spheres[order[(j-1)]].center, dimension) > coordinate) {
			order[j] = order[(j - 1)]
			j = j - 1
		}
		order[j] = sphere
		i = i + 1
	}
}

func build_bvh(spheres []Sphere, order []int64, nodes []Node, start int64, end int64, node int64) {
	if (end - start) == 1 {
		var sphere int64 = order[start]
		nodes[node] = Node{sphere_box(spheres[sphere]), (-1), (-1), sphere}
		return
	}
	var dimension int64 = split_axis(spheres, order, start, end)
	sort_centers(spheres, order, start, end, dimension)
	var middle int64 = (start + end) / 2
	var left int64 = node + 1
	var right int64 = node + (2 * (middle - start))
	build_bvh(spheres, order, nodes, start, middle, left)
	build_bvh(spheres, order, nodes, middle, end, right)
	nodes[node] = Node{enclose(nodes[left].bounds, nodes[right].bounds), left, right, (-1)}
}

func hits_box(bounds Box, ray Ray, inverse Vec3, limit float64) bool {
	var near float64 = float64(0.0001)
	var far float64 = limit
	var dimension int64 = 0
	for dimension < 3 {
		var origin float64 = axis(ray.origin, dimension)
		var low float64 = axis(bounds.low, dimension)
		var high float64 = axis(bounds.high, dimension)
		var direction float64 = axis(ray.direction, dimension)
		if direction == 0.0 {
			if (origin < low) || (origin > high) {
				return false
			}
		} else {
			var inv float64 = axis(inverse, dimension)
			var a float64 = float64((low - origin) * inv)
			var b float64 = float64((high - origin) * inv)
			near = maximum(near, minimum(a, b))
			far = minimum(far, maximum(a, b))
			if far < near {
				return false
			}
		}
		dimension = dimension + 1
	}
	return true
}

func hit_sphere(sphere Sphere, ray Ray, limit float64) float64 {
	var relative Vec3 = sub(ray.origin, sphere.center)
	var a float64 = dot(ray.direction, ray.direction)
	var half_b float64 = dot(relative, ray.direction)
	var c float64 = dot(relative, relative) - float64(sphere.radius*sphere.radius)
	var discriminant float64 = float64(half_b*half_b) - float64(a*c)
	if discriminant < 0.0 {
		return limit
	}
	var root float64 = math.Sqrt(discriminant)
	var nearest float64 = ((-half_b) - root) / a
	if (nearest > 0.0001) && (nearest < limit) {
		return nearest
	}
	var farthest float64 = ((-half_b) + root) / a
	if (farthest > 0.0001) && (farthest < limit) {
		return farthest
	}
	return limit
}

func traverse(spheres []Sphere, nodes []Node, index int64, ray Ray, inverse Vec3, limit float64) Hit {
	var node Node = nodes[index]
	if !hits_box(node.bounds, ray, inverse, limit) {
		return Hit{limit, (-1)}
	}
	if node.sphere >= 0 {
		var distance float64 = hit_sphere(spheres[node.sphere], ray, limit)
		if distance < limit {
			return Hit{distance, node.sphere}
		}
		return Hit{limit, (-1)}
	}
	var left Hit = traverse(spheres, nodes, node.left, ray, inverse, limit)
	var right Hit = traverse(spheres, nodes, node.right, ray, inverse, left.distance)
	if right.sphere >= 0 {
		return right
	}
	return left
}

func inverse_component(n float64) float64 {
	if n == 0.0 {
		return 0.0
	}
	return 1.0 / n
}

func reflection(direction Vec3, normal Vec3) Vec3 {
	return sub(direction, scale(normal, float64(2.0*dot(direction, normal))))
}

func reflectance(cosine float64, ratio float64) float64 {
	var base float64 = (1.0 - ratio) / (1.0 + ratio)
	var squared float64 = float64(base * base)
	var rest float64 = 1.0 - cosine
	var rest2 float64 = float64(rest * rest)
	return squared + float64((1.0-squared)*float64(float64(rest2*rest2)*rest))
}

func refraction(direction Vec3, normal Vec3, ratio float64, random float64) Vec3 {
	var cosine float64 = minimum(dot(scale(direction, -1.0), normal), 1.0)
	var perpendicular Vec3 = scale(add(direction, scale(normal, cosine)), ratio)
	var parallel_squared float64 = 1.0 - dot(perpendicular, perpendicular)
	if (parallel_squared < 0.0) || (random < reflectance(cosine, ratio)) {
		return reflection(direction, normal)
	}
	return sub(perpendicular, scale(normal, math.Sqrt(parallel_squared)))
}

func sky(direction Vec3) Vec3 {
	var tint float64 = float64(0.5 * (direction.y + 1.0))
	return add(scale(Vec3{1.0, 1.0, 1.0}, 1.0-tint), scale(Vec3{0.5, 0.7, 1.0}, tint))
}

func scatter_diffuse(color Vec3, normal Vec3, rng *Rng) Scatter {
	var random Vec3 = unit(random_ball(rng))
	var outgoing Vec3 = add(normal, random)
	if dot(outgoing, outgoing) < 1e-07 {
		outgoing = normal
	}
	return Scatter{outgoing, color, false}
}

func scatter_metal(color Vec3, fuzz float64, direction Vec3, normal Vec3, rng *Rng) Scatter {
	var reflected Vec3 = reflection(direction, normal)
	var outgoing Vec3 = add(reflected, scale(random_ball(rng), fuzz))
	return Scatter{outgoing, color, (dot(outgoing, normal) <= 0.0)}
}

func scatter_glass(index float64, direction Vec3, normal Vec3, front bool, rng *Rng) Scatter {
	var ratio float64 = index
	if front {
		ratio = 1.0 / ratio
	}
	var outgoing Vec3 = refraction(direction, normal, ratio, random_unit(rng))
	return Scatter{outgoing, Vec3{1.0, 1.0, 1.0}, false}
}

func scatter_material(material Material, direction Vec3, normal Vec3, front bool, rng *Rng) Scatter {
	switch material.kind {
	case diffuseKind:
		return scatter_diffuse(material.color, normal, rng)
	case metalKind:
		return scatter_metal(material.color, material.parameter, direction, normal, rng)
	case glassKind:
		return scatter_glass(material.parameter, direction, normal, front, rng)
	}
	panic("invalid material")
}

func trace_ray(spheres []Sphere, nodes []Node, initial Ray, rng *Rng) Vec3 {
	var ray Ray = initial
	var attenuation Vec3 = Vec3{1.0, 1.0, 1.0}
	var bounce int64 = 0
	for bounce < 6 {
		var direction Vec3 = ray.direction
		var inverse Vec3 = Vec3{inverse_component(direction.x), inverse_component(direction.y), inverse_component(direction.z)}
		var hit Hit = traverse(spheres, nodes, 0, ray, inverse, 1000000.0)
		if hit.sphere < 0 {
			return multiply(attenuation, sky(direction))
		}
		var sphere Sphere = spheres[hit.sphere]
		var point Vec3 = add(ray.origin, scale(direction, hit.distance))
		var normal Vec3 = scale(sub(point, sphere.center), 1.0/sphere.radius)
		var front bool = dot(direction, normal) < 0.0
		if !front {
			normal = scale(normal, -1.0)
		}
		var scatter Scatter = scatter_material(sphere.material, direction, normal, front, rng)
		if scatter.absorbed {
			return Vec3{}
		}
		attenuation = multiply(attenuation, scatter.tint)
		ray = Ray{point, unit(scatter.outgoing)}
		bounce = bounce + 1
	}
	return Vec3{}
}

func quantize(linear float64) byte {
	return byte(int64(float64(256.0 * minimum(math.Sqrt(linear), 0.999))))
}

func hash_byte(hash uint64, byte byte) uint64 {
	return (hash ^ uint64(byte)) * 1099511628211
}

func render(spheres []Sphere, nodes []Node, width int64, height int64, samples int64) uint64 {
	var hash uint64 = (uint64(0xcbf29ce4) << 32) | uint64(0x84222325)
	var eye Vec3 = Vec3{0.0, 1.5, 2.5}
	var y int64 = 0
	for y < height {
		var x int64 = 0
		for x < width {
			var rng Rng = Rng{(1851936439 + uint64(((y * width) + x)))}
			var color Vec3 = Vec3{}
			var sample int64 = 0
			for sample < samples {
				var u float64 = (float64(x) + random_unit(&rng)) / float64(width)
				var v float64 = (float64(y) + random_unit(&rng)) / float64(height)
				var direction Vec3 = unit(Vec3{(float64(2.4*u) - 1.2), (0.52 - float64(1.8*v)), (-1.6)})
				color = add(color, trace_ray(spheres, nodes, Ray{eye, direction}, &rng))
				sample = sample + 1
			}
			var average Vec3 = scale(color, 1.0/float64(samples))
			hash = hash_byte(hash, quantize(average.x))
			hash = hash_byte(hash, quantize(average.y))
			hash = hash_byte(hash, quantize(average.z))
			x = x + 1
		}
		y = y + 1
	}
	return hash
}

func main() {
	spheres := make([]Sphere, 145)
	nodes := make([]Node, 289)
	order := make([]int64, 145)
	build_scene(spheres)
	var i int64 = 0
	for i < 145 {
		order[i] = i
		i = i + 1
	}
	build_bvh(spheres, order, nodes, 0, 145, 0)
	fmt.Println(render(spheres, nodes, 160, 120, 16+int64(len(os.Args)-1)))
}
