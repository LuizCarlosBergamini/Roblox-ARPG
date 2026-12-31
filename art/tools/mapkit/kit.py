"""Map kit pipeline (docs/plans/map-3d-pipeline.md).

    python art/tools/mapkit/kit.py <theme> <check|render|export> [output-dir]

Needs Blender as a module (`pip install bpy==5.3.1`), or run it with
`blender -b --factory-startup -P art/tools/mapkit/kit.py -- <theme> <mode> [output-dir]`.
`check` fails on any problem; `render` and `export` run the checks first.
"""

import importlib.util
import json
import math
import os
import sys

import bpy  # must come before bmesh
import bmesh
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.join(ROOT, "art", "kit")]

import palette  # noqa: E402

OUTLINE_SLACK = 0.45  # how far the inverted hull may reach past the brief's size
LOW_LIMIT = 4.0
PITCH, YAW, FOV = 55, 35, 30  # game camera (docs/art/act1-style-guide.md §2)


def load_theme(theme):
    path = os.path.join(ROOT, "art", "kit", theme.lower(), "pieces.py")
    spec = importlib.util.spec_from_file_location("pieces", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


# ---------------------------------------------------------------- checks


def check_piece(name, brief, piece):
    problems = []
    count = piece.triangles()
    if count > brief["triangles"]:
        problems.append(f"{count} triangles, budget {brief['triangles']}")
    open_edges = sum(1 for edge in piece.bm.edges if len(edge.link_faces) != 2)
    if open_edges:
        problems.append(f"{open_edges} edges not shared by exactly 2 faces (not watertight)")
    low = [min(v.co[i] for v in piece.bm.verts) for i in range(3)]
    high = [max(v.co[i] for v in piece.bm.verts) for i in range(3)]
    for axis, wanted, a, b in zip("XYZ", brief["size"], low, high):
        if not wanted - 0.05 <= b - a <= wanted + OUTLINE_SLACK:
            problems.append(f"size {axis} is {b - a:.2f}, brief says {wanted}")
    for axis, a, b in zip("XY", low, high):
        if abs(a + b) > 0.5:
            problems.append(f"not centred on {axis} (offset {(a + b) / 2:.2f})")
    if abs(low[2]) > OUTLINE_SLACK:
        problems.append(f"bottom is at {low[2]:.2f}, origin must be at the bottom")
    if brief["low"] and high[2] >= LOW_LIMIT:
        problems.append(f"low piece is {high[2]:.2f} tall, limit {LOW_LIMIT}")
    uvs = {tuple(round(c, 4) for c in loop[piece.uv].uv) for face in piece.bm.faces for loop in face.loops}
    swatches = {tuple(round(c, 4) for c in palette.uv(n, s)) for n in palette.NAMES for s in (False, True)}
    if not uvs <= swatches:
        problems.append("UVs outside the palette swatches")
    return problems


def build_all(theme):
    module = load_theme(theme)
    pieces, failed = {}, 0
    print(f"{'piece':<20}{'tris':>6}  problems")
    for name, brief in module.SPEC.items():
        piece = module.BUILDERS[name]()
        problems = check_piece(name, brief, piece)
        failed += len(problems)
        print(f"{name:<20}{piece.triangles():>6}  {'; '.join(problems) or 'ok'}")
        pieces[name] = piece
    for label, pair in palette.COLORS.items():
        if set(pair) & set(palette.RESERVED):
            print(f"palette colour {label} is reserved for gameplay")
            failed += 1
    print(f"{failed} problem(s)")
    if failed:
        sys.exit(1)
    return module, pieces


# ---------------------------------------------------------------- scene and render


def flat_material(name, image=None, color=None):
    """Unlit, single-sided (like a Roblox MeshPart with DoubleSided off), so the outline hull works."""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    emission = nodes.new("ShaderNodeEmission")
    if image:
        texture = nodes.new("ShaderNodeTexImage")
        texture.image, texture.interpolation = image, "Closest"
        links.new(texture.outputs["Color"], emission.inputs["Color"])
    else:
        # Scene colours are authored in sRGB; the shader wants linear.
        linear = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in palette.rgb(color)]
        emission.inputs["Color"].default_value = (*linear, 1)
    geometry = nodes.new("ShaderNodeNewGeometry")
    mix = nodes.new("ShaderNodeMixShader")
    links.new(geometry.outputs["Backfacing"], mix.inputs["Fac"])
    links.new(emission.outputs[0], mix.inputs[1])
    links.new(nodes.new("ShaderNodeBsdfTransparent").outputs[0], mix.inputs[2])
    output = nodes.new("ShaderNodeOutputMaterial")
    links.new(mix.outputs[0], output.inputs["Surface"])
    return material


def new_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.transparent_max_bounces = 32
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("world")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.012, 0.011, 0.022, 1)
    scene.world = world
    return scene


def place(scene, mesh_object, location, rot_z=0.0):
    copy = mesh_object.copy()
    copy.location = location
    copy.rotation_euler = (0, 0, rot_z)
    scene.collection.objects.link(copy)
    return copy


def marker(scene, kind, location):
    """Scale references that are not part of the kit: player, monster, attack warning."""
    size, color = {"player": ((2, 2, 5.7), "#F4F1FF"), "monster": ((4, 4, 5), "#7B4FB0")}.get(
        kind, ((10, 10, 0.05), "#FF3B4A")
    )
    mesh = bpy.data.meshes.new(kind)
    bm = bmesh.new()
    if kind == "warning":
        bmesh.ops.create_circle(bm, cap_ends=True, radius=size[0] / 2, segments=40)
    else:
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(flat_material(kind, color=color))
    item = bpy.data.objects.new(kind, mesh)
    item.location = Vector(location) + Vector((0, 0, size[2] / 2))
    scene.collection.objects.link(item)


def shoot(scene, path, target, distance, resolution):
    camera = scene.camera
    if camera is None:
        data = bpy.data.cameras.new("camera")
        data.sensor_fit = "VERTICAL"  # Roblox FieldOfView is vertical
        data.angle = math.radians(FOV)
        camera = bpy.data.objects.new("camera", data)
        scene.collection.objects.link(camera)
        scene.camera = camera
    pitch, yaw = math.radians(PITCH), math.radians(YAW)
    offset = Vector((math.cos(pitch) * math.sin(yaw), -math.cos(pitch) * math.cos(yaw), math.sin(pitch)))
    camera.location = Vector(target) + offset * distance
    camera.rotation_euler = (math.radians(90) - pitch, 0, yaw)
    scene.render.resolution_x, scene.render.resolution_y = resolution
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def make_objects(module, pieces, palette_path):
    image = palette.write_png(palette_path)
    material = flat_material("palette", image=image)
    return {name: piece.to_object(material) for name, piece in pieces.items()}


def sheet(objects, out):
    """Every prop side by side, close enough to judge the shapes."""
    scene = bpy.context.scene
    names = [n for n in objects if not n.startswith("Floor_Planks")]
    place(scene, objects["Floor_Planks_A"], (0, 0, -1))
    spots = [(-14, 9), (6, 9), (-20, -3), (-13, -3), (-5, -4), (5, -4), (13, -4), (-14, -13), (0, -13)]
    for name, spot in zip(names, spots):
        place(scene, objects[name], (*spot, 0))
    marker(scene, "player", (19, -10, 0))
    shoot(scene, os.path.join(out, "pieces.png"), (-1, -1, 2), 95, (1600, 900))


def room(scene, objects):
    """One 64 x 64 room as the generator would dress it: entered from the south, doorway to the east."""
    place(scene, objects["Floor_Planks_A"], (0, 0, -1))
    modules = (-24, -8, 8, 24)
    for at in modules:  # north (far): tall
        place(scene, objects["Wall_Screen_Tall"], (at, 31.2, 0))
    for at in modules:  # west (far): tall
        place(scene, objects["Wall_Screen_Tall"], (-31.2, at, 0), math.pi / 2)
    for at in (-24, 24):  # south (camera): low, 32-stud doorway in the middle
        place(scene, objects["Wall_Rail_Low"], (at, -31.2, 0))
    for at in (-24, 24):  # east (camera): low, doorway
        place(scene, objects["Wall_Rail_Low"], (31.2, at, 0), -math.pi / 2)
    place(scene, objects["Post_Wood_Tall"], (-31.2, 31.2, 0))
    for spot in ((31.2, 31.2), (-31.2, -31.2), (31.2, -31.2), (-16, -31.2), (16, -31.2), (31.2, 16), (31.2, -16)):
        place(scene, objects["Post_Wood_Low"], (*spot, 0))
    place(scene, objects["Staff_Rack"], (-18, 27, 0))
    for spot in ((-24, 14), (-24, 4)):
        place(scene, objects["Training_Post"], (*spot, 0))
    for spot in ((-27, 27), (27, 27), (-27, -27)):
        place(scene, objects["Floor_Lamp"], (*spot, 0))


def render(module, pieces, out):
    for label, resolution, distance in (("room_100", (1600, 900), 100), ("room_70", (1600, 900), 70),
                                        ("room_phone", (844, 390), 70)):
        scene = new_scene()
        objects = make_objects(module, pieces, os.path.join(out, "palette.png"))
        room(scene, objects)
        marker(scene, "player", (2, -4, 0))
        marker(scene, "monster", (-10, 10, 0))
        marker(scene, "warning", (9, 6, 0.06))
        shoot(scene, os.path.join(out, label + ".png"), (0, 0, 2), distance, resolution)
    new_scene()
    sheet(make_objects(module, pieces, os.path.join(out, "palette.png")), out)


def export(module, pieces, out):
    new_scene()
    objects = make_objects(module, pieces, os.path.join(out, "palette.png"))
    manifest = []
    for name, item in objects.items():
        bpy.context.scene.collection.objects.link(item)
        bpy.ops.object.select_all(action="DESELECT")
        item.select_set(True)
        bpy.context.view_layer.objects.active = item
        bpy.ops.export_scene.fbx(
            filepath=os.path.join(out, name + ".fbx"),
            use_selection=True,
            path_mode="COPY",
            embed_textures=True,
            apply_scale_options="FBX_SCALE_UNITS",
        )
        manifest.append(
            {
                "name": name,
                "triangles": pieces[name].triangles(),
                # Size in Roblox axes (X, Y up, Z), to confirm the import scale in Studio.
                "robloxSize": [round(item.dimensions[i], 2) for i in (0, 2, 1)],
                "collision": module.SPEC[name]["collide"],
            }
        )
    with open(os.path.join(out, "manifest.json"), "w", encoding="utf-8") as handle:
        json.dump(manifest, handle, indent=2)


def main():
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    if len(arguments) < 2 or arguments[1] not in ("check", "render", "export"):
        sys.exit(__doc__)
    theme, mode = arguments[0], arguments[1]
    module, pieces = build_all(theme)
    if mode == "check":
        return
    folder = "review" if mode == "render" else "export"
    out = os.path.abspath(arguments[2]) if len(arguments) > 2 else os.path.join(
        ROOT, "art", folder, "kit", theme.lower()
    )
    os.makedirs(out, exist_ok=True)
    (render if mode == "render" else export)(module, pieces, out)
    print("written to", out)


main()
