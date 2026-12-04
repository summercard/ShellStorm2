"""Build the v005 reward chest skeleton and re-author its opening/landing.

Use Blender 5.2: blender -b --python-exit-code 1 --python <this file> -- build
Then run with `export <staging-directory>`; it never replaces the runtime GLBs.
`build [v004-optimized.blend]` also accepts an archived reference explicitly.
"""
from __future__ import annotations

import hashlib
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Vector


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art_source/items_weapons/props/reward_chests/source"
REFERENCE = SOURCE / "export/v004/prp_reward_chest_mimic_optimized_v004.blend"
MODEL = SOURCE / "model/prp_reward_chest_mimic_model_v005.blend"
ANIMATION = SOURCE / "animation/prp_reward_chest_mimic_animation_v005.blend"
OPTIMIZED = SOURCE / "export/v005/prp_reward_chest_mimic_optimized_v005.blend"
RIG_ID = "SKEL-MIMIC-CHEST-001"
FPS = 60
# Existing GLB clock (including the previous integer-frame export lengths).
# The normal opening host holds the final sample for the remainder of 0.97 s.
FRAMES = {
    "land": 24, "open": 58, "mimic_transform": 84, "mimic_idle": 108,
    "mimic_walk": 60, "mimic_shoot_lr": 72, "mimic_pounce": 33,
    "mimic_swallow": 18, "mimic_chew": 48, "mimic_spit": 31,
    "mimic_recover": 21, "mimic_hit": 26, "mimic_death": 75,
}
LOOPS = {"mimic_idle", "mimic_walk", "mimic_chew"}
SOCKETS = {"MouthSocket", "Muzzle_L", "Muzzle_R"}
# Advanced follows the v004 red/gold contract. Neutral roles do not change.
ADVANCED_COLORS = {
    "SS2_Mimic_Shell": "481C32", "SS2_Mimic_Armor": "D8383A",
    "SS2_Mimic_Emitter": "FFB83D", "SS2_Mimic_OpenGlow": "FFB83D",
}
UNIT = Vector((1, 1, 1))
IDENTITY = Matrix.Identity(4)


def source_output():
    roots = bpy.context.scene.collection.children
    return roots["SS2_机械拟态宝箱"].children["02_游戏输出_机械分件"]


def curves(action, slot=None):
    return action.layers[0].strips[0].channelbag(slot or action.slots[0]).fcurves


def local_xform(loc, degrees, scale=UNIT):
    return Matrix.LocRotScale(loc, Euler(tuple(map(math.radians, degrees))), scale)


def matrix_error(a, b):
    return max(abs(a[i][j] - b[i][j]) for i in range(4) for j in range(4))


def eased_keys(t, points):
    for (start, a), (end, b) in zip(points, points[1:]):
        if t <= end:
            u = max(0.0, (t - start) / (end - start))
            return a + (b - a) * (0.5 - 0.5 * math.cos(math.pi * u))
    return points[-1][1]


def opening_pose(t, parts, closed_points):
    # Rigid box: rock around the support edge, then release the latch and load
    # the hinge. The 0.59 s beat still belongs to the gameplay host.
    roll = eased_keys(t, [(0, 0), (.105, -3.8), (.210, 3.8),
                          (.315, -3.8), (.420, 3.8), (.470, 0)])
    lid = eased_keys(t, [(0, 0), (.470, 0), (.590, 3), (.624, -43),
                         (.675, -103), (.730, -122), (.812, -101), (.898, -104)])
    latch = eased_keys(t, [(0, 0), (.470, 0), (.590, -7), (.630, 14), (.755, 0)])
    slide = eased_keys(t, [(0, 0), (.470, 0), (.590, .017), (.630, -.035), (.755, 0)])
    if .59 <= t <= .667:
        hop = .055 * (1 - ((.667 - t) / (.667 - .59)) ** 2)
    elif .667 < t < .835:
        hop = .055 * (1 - ((t - .667) / (.835 - .667)) ** 2)
    else:
        hop = 0.0
    Rock = local_xform((0, 0, 0), (0, roll, 0))
    support = max(0.0, min(v.z for v in closed_points) - min((Rock @ v).z for v in closed_points))
    Rock.translation = (0, 0, support + hop)
    pose = dict(parts)
    pose["ChestVisual"] = Rock
    pose["LidPivot"] = local_xform(parts["LidPivot"].translation, (lid, 0, 0))
    pose["LockLatch"] = local_xform(parts["LockLatch"].translation + Vector((0, slide, 0)), (latch, 0, 0))
    return pose


def topological(controllers, parents):
    def depth(n):
        return 1 + depth(parents[n]) if parents[n] else 0
    return sorted(controllers, key=lambda n: (depth(n), n))


def read_reference(output):
    ctrls = {o.name: o for o in output.all_objects if o.type == "EMPTY"}
    parents = {name: (o.parent.name if o.parent else "Root") for name, o in ctrls.items()}
    parents["Root"] = None
    order = ["Root", *topological(ctrls, parents)]
    assert len(ctrls) == 22 and parents["ChestVisual"] == "Root" and SOCKETS <= ctrls.keys()
    keyed = {}
    for name, obj in ctrls.items():
        for clip in FRAMES:
            strip = obj.animation_data.nla_tracks[clip].strips[0]
            keyed[clip, name] = {(c.data_path, c.array_index): c for c in curves(strip.action, strip.action_slot)}

    def old_local(clip, name, frame):
        channels = keyed[clip, name]
        loc, rot, scale = (tuple(channels[prop, axis].evaluate(frame) for axis in range(3))
                           for prop in ("location", "rotation_euler", "scale"))
        return Matrix.LocRotScale(Vector(loc), Euler(rot), Vector(scale))

    def compose(parts):
        world = {"Root": IDENTITY}
        for name in order[1:]:
            world[name] = world[parents[name]] @ parts[name]
        return world

    closed_parts = {name: old_local("mimic_transform", name, 1) for name in ctrls}
    closed = compose(closed_parts)
    meshes = [o for o in output.all_objects if o.type == "MESH"]
    assert len(meshes) == 98 and all(o.parent.name in closed and not o.modifiers for o in meshes)
    points = []
    for obj in meshes:
        xform = closed[obj.parent.name] @ obj.matrix_basis
        points.extend(p for v in obj.data.vertices if (p := xform @ v.co).z < .15)
    assert points, "missing floor supports"
    takes = {}
    for clip, intervals in FRAMES.items():
        samples = []
        for step in range(intervals + 1):
            if clip == "open":
                parts = opening_pose(step / FPS, closed_parts, points)
            elif clip == "land":
                parts = dict(closed_parts)
                height = eased_keys(step / FPS, [(0, .24), (.15, 0), (.22, .04), (.34, 0)])
                parts["ChestVisual"] = Matrix.Translation(Vector((0, 0, height)))
            else:
                parts = {n: old_local(clip, n, 1 + step) for n in ctrls}
                # Short fractional source tails share the last authored pose,
                # without lengthening the production clip to the next frame.
                if step == intervals and clip in {"mimic_spit", "mimic_recover", "mimic_hit"}:
                    parts = {n: old_local(clip, n, 1 + {"mimic_spit":31.2, "mimic_recover":21.6,
                                                      "mimic_hit":26.4}[clip]) for n in ctrls}
            samples.append(compose(parts))
        takes[clip] = samples
    return ctrls, parents, order, closed, takes


def make_skeleton(output, ctrls, parents, order, closed):
    arm = bpy.data.armatures.new(RIG_ID)
    rig = bpy.data.objects.new("MimicRig", arm)
    rig["skeleton_id"] = RIG_ID
    arm["skeleton_id"] = RIG_ID
    rig.show_in_front = True
    output.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name in order:
        frame = Matrix.LocRotScale(closed[name].translation, closed[name].to_quaternion(), UNIT)
        bone = arm.edit_bones.new(name)
        if parents[name]:
            bone.parent = arm.edit_bones[parents[name]]
        # Choose a visible length, but use the true mechanical pivot/orientation.
        bone.head = frame.translation
        bone.tail = frame @ Vector((0, .18 if name in {"Root", "BodyServo", "LidPivot"} else .09, 0))
        bone.matrix = frame
        bone.use_deform = name not in SOCKETS | {"Root", "ChestVisual"}
    bpy.ops.object.mode_set(mode="OBJECT")
    for bone in rig.pose.bones:
        bone.rotation_mode = "QUATERNION"
    model_mesh_count = 0
    for obj in list(output.all_objects):
        if obj.type != "MESH":
            continue
        parent = obj.parent.name
        obj.data.transform(closed[parent] @ obj.matrix_basis)
        obj.parent = rig
        obj.matrix_parent_inverse = IDENTITY
        obj.matrix_basis = IDENTITY
        group = obj.vertex_groups.new(name=parent)
        group.add(range(len(obj.data.vertices)), 1.0, "REPLACE")
        obj.modifiers.new("RigidSkin", "ARMATURE").object = rig
        obj["skin_bone"] = parent
        model_mesh_count += 1
    assert model_mesh_count == 98
    for obj in ctrls.values():
        bpy.data.objects.remove(obj, do_unlink=True)
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    for text in list(bpy.data.texts):
        if text.name.startswith("SS2_Clip_Preview"):
            bpy.data.texts.remove(text)
    return rig


def skeleton_signature(rig):
    s = bpy.context.scene.unit_settings
    seq = [RIG_ID, s.system, s.scale_length, s.length_unit, list(rig.matrix_world)]
    seq[-1] = [list(row) for row in seq[-1]]
    for bone in sorted(rig.data.bones, key=lambda b: b.name):
        seq.append([bone.name, bone.parent.name if bone.parent else "", bone.use_deform,
                    [round(v, 7) for row in bone.matrix_local for v in row], round(bone.length, 7)])
    return hashlib.sha256(json.dumps(seq, separators=(",", ":")).encode()).hexdigest()


def set_action(rig, action):
    data = rig.animation_data_create()
    data.action = action
    if action is not None:
        data.action_slot = action.slots[0]


def animate(rig, order, parents, closed, takes):
    rests = {b.name: b.matrix_local.copy() for b in rig.data.bones}
    corrections = {n: closed[n].inverted() @ rests[n] for n in order}
    rest_local_inv = {n: rests[n].inverted() @ rests[parents[n]] if parents[n] else rests[n].inverted()
                     for n in order}
    max_error = 0.0
    for name, samples in takes.items():
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        action.use_frame_range = True
        action.frame_start, action.frame_end = 1, len(samples)
        action.use_cyclic = name in LOOPS
        slot = action.slots.new(id_type="OBJECT", name=rig.name)
        set_action(rig, action)
        previous = {}
        for frame, sample in enumerate(samples, 1):
            desired = {n: sample[n] @ corrections[n] for n in order}
            for n in order:
                parent = parents[n]
                relative = desired[parent].inverted() @ desired[n] if parent else desired[n]
                basis = rest_local_inv[n] @ relative
                p, q, s = basis.decompose()
                if n in previous and previous[n].dot(q) < 0.0:
                    q.negate()
                previous[n] = q.copy()
                error = matrix_error(basis, Matrix.LocRotScale(p, q, s))
                max_error = max(max_error, error)
                bone = rig.pose.bones[n]
                bone.location, bone.rotation_quaternion, bone.scale = p, q, s
                for prop in ("location", "rotation_quaternion", "scale"):
                    assert bone.keyframe_insert(prop, frame=frame, group=n), (name, n, prop)
        for curve in curves(action, slot):
            for key in curve.keyframe_points:
                key.interpolation = "LINEAR"
            curve.update()
    assert max_error < 2e-5, max_error
    # Verify evaluated armature space, not only the algebra used to author keys.
    error = 0.0
    for name, samples in takes.items():
        set_action(rig, bpy.data.actions[name])
        for index, sample in enumerate(samples):
            bpy.context.scene.frame_set(index + 1)
            for n in order:
                error = max(error, matrix_error(rig.pose.bones[n].matrix, sample[n] @ corrections[n]))
    assert error < 2e-5, error
    print("MIMIC_V005_BONE_MATRIX_MAX_ERROR", error)
    preview_action(rig)


def preview_action(rig):
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = 1, FRAMES["mimic_transform"] + 1
    scene.timeline_markers.clear()
    for frame, name in [(28, "侧舱锁止"), (54, "站起锁止"), (70, "张口锁止")]:
        scene.timeline_markers.new(name, frame=frame)
    set_action(rig, bpy.data.actions["mimic_transform"])
    scene.frame_set(1)


def verify(static=False, optimized=False):
    output = source_output()
    arms = [o for o in output.all_objects if o.type == "ARMATURE"]
    meshes = [o for o in output.all_objects if o.type == "MESH"]
    assert len(arms) == 1 and len(meshes) == (2 if optimized else 98)
    rig = arms[0]
    assert rig.get("skeleton_id") == RIG_ID and len(rig.data.bones) == 23
    assert rig.matrix_world == IDENTITY and rig.data.bones["Root"].parent is None
    assert all(o.type in {"ARMATURE", "MESH"} and (o == rig or not o.animation_data) for o in output.all_objects)
    count = triangles = 0
    for obj in meshes:
        assert obj.parent == rig and obj.matrix_basis == IDENTITY and obj.data.shape_keys is None
        assert len(obj.modifiers) == 1 and obj.modifiers[0].type == "ARMATURE" and obj.modifiers[0].object == rig
        names = [g.name for g in obj.vertex_groups]
        for vertex in obj.data.vertices:
            assert len(vertex.groups) == 1 and vertex.groups[0].weight == 1.0
            assert rig.data.bones[names[vertex.groups[0].group]].use_deform
            count += 1
        obj.data.calc_loop_triangles()
        triangles += len(obj.data.loop_triangles)
    assert triangles == 51988, triangles
    assert set(a.name for a in bpy.data.actions) == (set() if static else set(FRAMES))
    if not static:
        for a in bpy.data.actions:
            assert a.frame_range[:] == (1.0, 1.0 + FRAMES[a.name])
            assert curves(a) and all(c.data_path.startswith('pose.bones[') for c in curves(a))
            for c in curves(a):
                if c.data_path.startswith('pose.bones["Root"]'):
                    target = 1.0 if c.data_path.endswith("scale") or (c.data_path.endswith("quaternion") and c.array_index == 0) else 0.0
                    assert all(abs(k.co.y - target) < 1e-6 for k in c.keyframe_points)
    return rig, {"skeleton_signature": skeleton_signature(rig), "bones": len(rig.data.bones),
                 "deform_bones": sum(b.use_deform for b in rig.data.bones), "meshes": len(meshes),
                 "weighted_vertices": count, "triangles": triangles}


def load(path):
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)


def save(path, role):
    path.parent.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene["asset_version"] = "v005"
    scene["source_role"] = role
    scene["skeleton_id"] = RIG_ID
    scene["forward_contract"] = "Blender -Y / Godot +Z"
    scene["skeleton_signature"] = skeleton_signature(bpy.data.objects["MimicRig"])
    scene["clip_frames_60fps"] = json.dumps(FRAMES)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(path), compress=True)


def build(reference):
    original_hash = hashlib.sha256(reference.read_bytes()).hexdigest()
    assert original_hash == "dc2dbfdc8f257e346ad2b658e697823c7881a34b3dde3e26cef3a20de93a49a0", original_hash
    load(reference)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1
    scene.unit_settings.length_unit = "METERS"
    output = source_output()
    ctrls, parents, order, closed, takes = read_reference(output)
    bpy.ops.object.select_all(action="DESELECT")
    rig = make_skeleton(output, ctrls, parents, order, closed)
    # The static master opens on the disguised closure with no active action.
    scene.timeline_markers.clear()
    scene.frame_set(1)
    for key in ["preview_help", "clip_durations_json", "optimization_json", "clip_events_json"]:
        if key in scene:
            del scene[key]
    _, model_report = verify(static=True)
    save(MODEL, "model_static_skeleton_skin")
    animate(rig, order, parents, closed, takes)
    save(ANIMATION, "pose_actions_and_model_preview")
    load(ANIMATION)
    rig, animation_report = verify()
    assert model_report["skeleton_signature"] == animation_report["skeleton_signature"]
    # Only the export derivative is collapsed, by shared material. Keep the
    # reward glow separate for the host's existing visibility and tint channel.
    body = [o for o in source_output().all_objects if o.type == "MESH" and o.name != "ChestGlow"]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in body:
        obj.select_set(True)
    active = bpy.data.objects["ChestBody_Bowl"]
    bpy.context.view_layer.objects.active = active
    bpy.ops.object.join()
    active.name = "ChestBody"
    active.data.name = "ChestBody"
    if "skin_bone" in active:
        del active["skin_bone"]
    for obj in list(bpy.context.scene.objects):
        if obj not in source_output().all_objects.values():
            bpy.data.objects.remove(obj, do_unlink=True)
    bpy.context.scene.camera = None
    _, optimized_report = verify(optimized=True)
    assert optimized_report["skeleton_signature"] == model_report["skeleton_signature"]
    assert optimized_report["weighted_vertices"] == model_report["weighted_vertices"]
    save(OPTIMIZED, "optimized_export_surface_batches")
    assert hashlib.sha256(reference.read_bytes()).hexdigest() == original_hash
    print("MIMIC_V005_BUILD_OK", json.dumps({"model": model_report, "animation": animation_report,
                                               "optimized": optimized_report}))


def apply_advanced(rig, output):
    factor = 1.2
    for obj in output.all_objects:
        if obj.type == "MESH":
            obj.data.transform(Matrix.Scale(factor, 4))
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for bone in rig.data.edit_bones:
        bone.head *= factor
        bone.tail *= factor
    bpy.ops.object.mode_set(mode="OBJECT")
    for action in bpy.data.actions:
        for curve in curves(action):
            if not curve.data_path.endswith(".location"):
                continue
            for key in curve.keyframe_points:
                key.co.y *= factor
                key.handle_left.y *= factor
                key.handle_right.y *= factor
            curve.update()
        action.update_tag()
    for name, rgb in ADVANCED_COLORS.items():
        material = bpy.data.materials[name]
        channels = [int(rgb[i:i + 2], 16) / 255 for i in (0, 2, 4)]
        color = tuple(v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in channels) + (1,)
        material.diffuse_color = color
        shader = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        shader.inputs["Base Color"].default_value = color
        if name in {"SS2_Mimic_Emitter", "SS2_Mimic_OpenGlow"}:
            shader.inputs["Emission Color"].default_value = color
    bpy.context.scene.frame_set(1)


def export(staging):
    staging = staging.resolve()
    assert not staging.is_relative_to(ROOT) and staging.is_dir(), staging
    load(MODEL)
    _, expected = verify(static=True)
    load(ANIMATION)
    _, report = verify()
    assert expected["skeleton_signature"] == report["skeleton_signature"]
    for tier in ("normal", "advanced"):
        load(OPTIMIZED)
        rig, report = verify(optimized=True)
        assert report["skeleton_signature"] == expected["skeleton_signature"]
        output = source_output()
        if tier == "advanced":
            apply_advanced(rig, output)
        set_action(rig, None)
        for bone in rig.pose.bones:
            bone.matrix_basis = IDENTITY
        bpy.context.scene.frame_set(1)
        bpy.ops.object.select_all(action="DESELECT")
        for obj in output.all_objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = rig
        path = staging / f"prp_reward_chest_{tier}_visual_top3d.glb"
        bpy.ops.export_scene.gltf(
            filepath=str(path), export_format="GLB", use_selection=True, use_active_scene=True,
            export_yup=True, export_animations=True, export_animation_mode="ACTIONS",
            export_skins=True, export_image_format="NONE", export_lights=False,
            export_cameras=False, export_force_sampling=True, export_optimize_animation_size=True,
            export_anim_slide_to_zero=True,
            export_optimize_animation_keep_anim_armature=True,
        )
        # Check the actual binary boundary: no object-targeted or morph animation.
        binary = path.read_bytes()
        size = int.from_bytes(binary[12:16], "little")
        doc = json.loads(binary[20:20 + size])
        skins = doc.get("skins", [])
        assert len(skins) >= 1
        joints = set(skins[0]["joints"])
        assert len(joints) == 23 and all(set(s["joints"]) == joints for s in skins)
        assert sorted(a["name"] for a in doc["animations"]) == sorted(FRAMES)
        assert len(doc["meshes"]) == 2 and not doc.get("images")
        for anim in doc["animations"]:
            assert anim["channels"] and all(c["target"]["node"] in joints and c["target"]["path"] in
                                           {"translation", "rotation", "scale"} for c in anim["channels"])
        for node in doc["nodes"]:
            if "mesh" in node:
                assert "skin" in node
                for primitive in doc["meshes"][node["mesh"]]["primitives"]:
                    assert {"JOINTS_0", "WEIGHTS_0"} <= primitive["attributes"].keys()
        print("MIMIC_V005_EXPORT_OK", tier, report, hashlib.sha256(binary).hexdigest(), len(binary))


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    if args[0] == "build":
        build(Path(args[1]).resolve() if len(args) > 1 else REFERENCE)
    elif args[0] == "export" and len(args) == 2:
        export(Path(args[1]))
    else:
        raise SystemExit("use build [v004.blend] or export <external-staging-directory>")
