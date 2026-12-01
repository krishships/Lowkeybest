extends RefCounted
class_name PropFactory

## Turns the placer's data into meshes. Scattered props use one MultiMesh per
## kind (thousands of instances, one draw call); landmarks, shrines, towers and
## camps are individual nodes because they are unique.

const COLORS := {
	"tree": Color(0.20, 0.42, 0.22),
	"grass": Color(0.34, 0.56, 0.26),
	"bush": Color(0.24, 0.44, 0.24),
	"scrub": Color(0.38, 0.42, 0.24),
	"fern": Color(0.20, 0.38, 0.22),
	"rock": Color(0.44, 0.44, 0.46),
	"boulder": Color(0.40, 0.39, 0.41),
	"cliff_rock": Color(0.35, 0.34, 0.37),
	"ledge": Color(0.46, 0.43, 0.40),
	"ruin": Color(0.55, 0.53, 0.48),
	"mushroom": Color(0.72, 0.42, 0.34),
	"log": Color(0.35, 0.26, 0.18),
	"korok_rock": Color(0.52, 0.50, 0.46),
	"camp": Color(0.55, 0.35, 0.25),
	"shrine": Color(0.55, 0.72, 0.85),
	"tower": Color(0.72, 0.66, 0.52),
	"peak_monolith": Color(0.30, 0.30, 0.34),
	"ridge_outcrop": Color(0.33, 0.32, 0.35),
}

const TEXTURES := {
	"tree": "bark", "log": "bark",
	"bush": "leaf", "scrub": "leaf", "fern": "leaf",
	"grass": "grass",
	"rock": "rock", "boulder": "rock", "ledge": "rock", "korok_rock": "rock",
	"cliff_rock": "cliff", "ruin": "rock",
	"mushroom": "cloth",
}

static var _tex_cache := {}

static func _tex(name: String) -> Texture2D:
	if _tex_cache.has(name):
		return _tex_cache[name]
	var path := "res://assets/textures/%s.png" % name
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex_cache[name] = t
	return t

static func _mat(c: Color, tex_name: String = "") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	var t := _tex(tex_name)
	if t != null:
		m.albedo_texture = t
		m.uv1_scale = Vector3(2, 2, 2)
	m.roughness = 0.95
	return m

static func _mesh_for(kind: String, scale: float) -> Mesh:
	match kind:
		"tree":
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.22 * scale
			cyl.bottom_radius = 0.34 * scale
			cyl.height = 2.6 * scale
			return cyl
		"grass":
			var b := BoxMesh.new()
			b.size = Vector3(0.5, 0.7, 0.5) * scale
			return b
		"bush", "scrub", "fern":
			var s := SphereMesh.new()
			s.radius = 0.55 * scale
			s.height = 0.8 * scale
			s.radial_segments = 6
			s.rings = 3
			return s
		"rock":
			var r := SphereMesh.new()
			r.radius = 0.45 * scale
			r.height = 0.7 * scale
			r.radial_segments = 5
			r.rings = 3
			return r
		"boulder":
			var bo := SphereMesh.new()
			bo.radius = 1.5 * scale
			bo.height = 1.9 * scale
			bo.radial_segments = 6
			bo.rings = 4
			return bo
		"cliff_rock":
			var cr := BoxMesh.new()
			cr.size = Vector3(2.2, 2.6, 1.8) * scale
			return cr
		"ledge":
			var l := BoxMesh.new()
			l.size = Vector3(2.4, 0.5, 1.4) * scale
			return l
		"ruin":
			var ru := BoxMesh.new()
			ru.size = Vector3(1.3, 1.9, 1.3) * scale
			return ru
		"mushroom":
			var mu := CylinderMesh.new()
			mu.top_radius = 0.34 * scale
			mu.bottom_radius = 0.12 * scale
			mu.height = 0.34 * scale
			return mu
		"log":
			var lo := CylinderMesh.new()
			lo.top_radius = 0.22 * scale
			lo.bottom_radius = 0.22 * scale
			lo.height = 1.5 * scale
			return lo
		"korok_rock":
			var k := CylinderMesh.new()
			k.top_radius = 0.30 * scale
			k.bottom_radius = 0.36 * scale
			k.height = 0.45 * scale
			return k
	return BoxMesh.new()

static func _basis_for(normal: Vector3, yaw: float) -> Basis:
	var n := normal.normalized()
	if n.length() < 0.1:
		n = Vector3.UP
	var q := Quaternion(Vector3.UP, n)
	q = Quaternion(n, yaw) * q
	return Basis(q)

## One MultiMeshInstance3D per prop kind.
static func build_scatter(parent: Node3D, props: Array) -> Dictionary:
	var by_kind := {}
	for p in props:
		var k: String = p["kind"]
		if not by_kind.has(k):
			by_kind[k] = []
		by_kind[k].append(p)

	var counts := {}
	for k in by_kind.keys():
		var list: Array = by_kind[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _mesh_for(k, 1.0)
		mm.instance_count = list.size()
		var i := 0
		for p in list:
			var pos: Vector3 = p["pos"]
			var nrm: Vector3 = p["normal"]
			var sc: float = p["scale"]
			var yaw: float = p["rot"]
			var basis := _basis_for(nrm, yaw).scaled(Vector3(sc, sc, sc))
			var lift := Vector3(0.0, 0.0, 0.0)
			if k == "tree":
				lift = nrm * 1.2 * sc
			elif k in ["log"]:
				basis = basis * Basis(Vector3.RIGHT, PI * 0.5)
				lift = nrm * 0.2
			elif k in ["ruin", "cliff_rock"]:
				lift = nrm * 0.5 * sc
			mm.set_instance_transform(i, Transform3D(basis, pos + lift))
			i += 1

		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mat(COLORS.get(k, Color(0.5, 0.5, 0.5)), TEXTURES.get(k, ""))
		mmi.name = "scatter_" + k
		parent.add_child(mmi)
		counts[k] = list.size()

		# trees get a leaf canopy as a second instanced mesh
		if k == "tree":
			var canopy := MultiMesh.new()
			canopy.transform_format = MultiMesh.TRANSFORM_3D
			var sphere := SphereMesh.new()
			sphere.radius = 1.7
			sphere.height = 2.6
			sphere.radial_segments = 8
			sphere.rings = 5
			canopy.mesh = sphere
			canopy.instance_count = list.size()
			var ci := 0
			for p in list:
				var pos: Vector3 = p["pos"]
				var nrm: Vector3 = p["normal"]
				var sc: float = p["scale"]
				canopy.set_instance_transform(ci,
					Transform3D(Basis().scaled(Vector3(sc, sc * 0.85, sc)), pos + nrm * 3.1 * sc))
				ci += 1
			var cmi := MultiMeshInstance3D.new()
			cmi.multimesh = canopy
			cmi.material_override = _mat(Color(0.26, 0.46, 0.22), "leaf")
			cmi.name = "scatter_tree_canopy"
			parent.add_child(cmi)
	return counts

## Hero props: shrines, towers, camps, landmark monoliths.
static func build_hero(parent: Node3D, placer: Placer) -> void:
	for l in placer.landmarks:
		var p := Vector3(l["pos"].x, l["height"], l["pos"].y)
		_marker(parent, p, 3.2, 16.0, COLORS["peak_monolith"], "landmark")
		_pyramid(parent, p, 6.0, 12.0, Color(0.26, 0.26, 0.30))
	for s in placer.shrines:
		var p := Vector3(s["pos"].x, s["height"], s["pos"].y)
		_cylinder(parent, p, 1.6, 0.6, 3.2, COLORS["shrine"])
		_pyramid(parent, p + Vector3(0, 3.2, 0), 2.2, 2.4, Color(0.85, 0.93, 1.0))
	for t in placer.towers:
		var p := Vector3(t["pos"].x, t["height"], t["pos"].y)
		_cylinder(parent, p, 1.1, 1.4, 11.0, COLORS["tower"])
		_pyramid(parent, p + Vector3(0, 11.0, 0), 2.0, 2.6, Color(0.62, 0.55, 0.42))
	for c in placer.camps:
		var p := Vector3(c["pos"].x, c["height"], c["pos"].y)
		_cylinder(parent, p, 1.8, 1.8, 0.3, Color(0.30, 0.25, 0.20))
		_pyramid(parent, p + Vector3(1.6, 0, 0), 1.3, 1.5, COLORS["camp"])
	for b in placer.blockers:
		var p := Vector3(b["pos"].x, b["height"], b["pos"].y)
		_pyramid(parent, p, 3.0, 5.0, COLORS["ridge_outcrop"])

static func _cylinder(parent: Node3D, pos: Vector3, top: float, bottom: float, h: float, c: Color) -> void:
	var m := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = h
	m.mesh = mesh
	m.material_override = _mat(c)
	m.position = pos + Vector3(0, h * 0.5, 0)
	parent.add_child(m)

static func _pyramid(parent: Node3D, pos: Vector3, r: float, h: float, c: Color) -> void:
	var m := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.05
	mesh.bottom_radius = r
	mesh.height = h
	mesh.radial_segments = 4
	m.mesh = mesh
	m.material_override = _mat(c)
	m.position = pos + Vector3(0, h * 0.5, 0)
	m.rotation.y = PI * 0.25
	parent.add_child(m)

static func _marker(parent: Node3D, pos: Vector3, r: float, h: float, c: Color, nm: String) -> void:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(r * 2.0, h, r * 2.0)
	m.mesh = mesh
	m.material_override = _mat(c)
	m.position = pos + Vector3(0, h * 0.5, 0)
	m.name = nm
	parent.add_child(m)
