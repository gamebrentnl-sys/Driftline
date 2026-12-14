"""Short range diffuse occlusion, with each animated layer baked separately."""
from math import cos, sin, sqrt
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def shade(parts):
    samples = []
    for i in range(12):
        t = (i + .5) / 12
        samples.append((sqrt(t)*cos(i*2.39996), sqrt(t)*sin(i*2.39996), sqrt(1-t)))
    for group in sorted({p["group"] for p in parts}):
        batches = [p for p in parts if p["group"] == group]
        vertices, faces = [], []
        for p in batches:
            start = len(vertices)-1
            vertices.extend(Vector(v) for v in p["v"])
            f = p["f"]
            faces.extend((a+start,b+start,c+start) for a,b,c in zip(f[::3],f[1::3],f[2::3]))
        tree = BVHTree.FromPolygons(vertices, faces, all_triangles=True)
        for p in batches:
            colors, cache = [], {}
            for i, index in enumerate(p["f"]):
                direction = tuple(p["n"][3*i:3*i+3])
                key = (index,direction)
                if key not in cache:
                    normal = Vector(direction).normalized()
                    origin = Vector(p["v"][index-1])+normal*.0012
                    tangent = normal.orthogonal().normalized()
                    cross = normal.cross(tangent)
                    obscured = 0
                    for x,y,z in samples:
                        distance = tree.ray_cast(origin,tangent*x+cross*y+normal*z,.068)[3]
                        if distance is not None:
                            obscured += (1-distance/.068)**2
                    cache[key] = round(31-14*obscured/len(samples))
                colors.append(cache[key])
            p["ao"] = colors
