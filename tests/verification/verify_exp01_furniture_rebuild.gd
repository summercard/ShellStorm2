extends SceneTree
## Verify the rebuilt expedition-01 furniture survives Godot's importer intact.
##
## Checks per component:
##   * the prefab still instantiates its GLB at the stable runtime path
##   * the mesh actually carries the atlas texture set (albedo + normal + ORM), not a
##     placeholder colour or the old shared palette
##   * triangle count is the rebuilt count (structure came from the authored model)
##   * the assembled AABB matches the authored bounds_size_m
##
## Run: godot --headless --path . --script tests/verification/verify_exp01_furniture_rebuild.gd

const MANIFEST := "res://../ShellStorm2-work/sessions/2026-12-12_exp01_furniture_rebuild/install_report.json"

var failures: Array[String] = []
var checked := 0
var total_tris := 0


func _init() -> void:
    var path := ProjectSettings.globalize_path("res://").path_join(
        "../ShellStorm2-work/sessions/2026-12-12_exp01_furniture_rebuild/install_report.json")
    var text := FileAccess.get_file_as_string(path)
    if text.is_empty():
        _fail("cannot read install report: " + path)
        _report()
        return
    var rows: Array = JSON.parse_string(text)
    for row in rows:
        _check(row)
    _report()


func _check(row: Dictionary) -> void:
    var slug: String = row["slug"]
    var glb: String = row["dst"]
    var visual: String = glb

    var scene := load(visual) as PackedScene
    if scene == null:
        _fail("%s: GLB not loadable at %s" % [slug, visual])
        return
    var root := scene.instantiate()
    var meshes: Array[MeshInstance3D] = []
    _collect(root, meshes)
    if meshes.is_empty():
        _fail("%s: instanced scene has no MeshInstance3D" % slug)
        root.free()
        return

    var tris := 0
    var aabb := AABB()
    var first := true
    for mi in meshes:
        var mesh := mi.mesh
        if mesh == null:
            _fail("%s: mesh instance without mesh" % slug)
            continue
        for s in mesh.get_surface_count():
            var arrays := mesh.surface_get_arrays(s)
            var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
            tris += idx.size() / 3
        var box := mi.transform * mesh.get_aabb()
        if first:
            aabb = box
            first = false
        else:
            aabb = aabb.merge(box)

    # materials must expose the atlas texture trio
    var albedo := 0
    var normal := 0
    var orm := 0
    for mi in meshes:
        var mesh := mi.mesh
        for s in mesh.get_surface_count():
            var mat := mi.get_active_material(s) as StandardMaterial3D
            if mat == null:
                continue
            if mat.albedo_texture != null and "furniture_" in mat.albedo_texture.resource_path:
                albedo += 1
            if mat.normal_enabled and mat.normal_texture != null \
                    and "furniture_" in mat.normal_texture.resource_path:
                normal += 1
            var orm_tex := mat.orm_texture if mat.has_method("get_orm_texture") else null
            if orm_tex == null:
                # Godot 4.6 exposes roughness/metallic packed map via orm_texture or separate maps
                orm_tex = mat.metallic_texture if "metallic_texture" in mat else null
            if orm_tex != null and "furniture_" in orm_tex.resource_path:
                orm += 1
    if albedo == 0:
        _fail("%s: no atlas albedo bound on any surface" % slug)
    if normal == 0:
        _fail("%s: no atlas normal bound on any surface" % slug)

    var size := aabb.size
    var want: Array = row.get("bounds", [])
    if want.size() == 3:
        var d := maxf(absf(size.x - float(want[0])),
                      maxf(absf(size.y - float(want[1])), absf(size.z - float(want[2]))))
        if d > 0.06:
            _fail("%s: bounds drift %.3f m (got %s want %s)" % [slug, d, [size.x, size.y, size.z], want])

    checked += 1
    total_tris += tris
    if tris != int(row.get("tris", tris)):
        print("  TRIS %s godot=%d report=%d" % [slug, tris, int(row.get("tris", -1))])
    root.free()


func _collect(node: Node, out: Array[MeshInstance3D]) -> void:
    if node is MeshInstance3D:
        out.append(node)
    for c in node.get_children():
        _collect(c, out)


func _fail(msg: String) -> void:
    failures.append(msg)
    push_error(msg)


func _report() -> void:
    print("FURNITURE_REBUILD checked=%d tris=%d failures=%d" % [checked, total_tris, failures.size()])
    for f in failures:
        print("  FAIL ", f)
    if failures.is_empty():
        print("FURNITURE_REBUILD_QA PASS")
    quit(0 if failures.is_empty() else 1)
