import bpy
import bmesh
import json
import math
import random
from pathlib import Path
from mathutils import Vector

ROOT = Path('D:/game-art/building_damage_20261104')
EXPORT = Path('D:/game-wt/integration-v3/assets/production/damage_states')
EXPORT.mkdir(parents=True, exist_ok=True)
(ROOT / 'blend').mkdir(exist_ok=True)
STATES = (100, 70, 30, 0)
manifest = {'tool': 'Blender ' + bpy.app.version_string, 'states': list(STATES), 'models': {}}

def material(name, color):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = (*color, 1)
    shader.inputs['Roughness'].default_value = .95
    return mat

def cube(name, location, dimensions, mat, rotation=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dimensions
    obj.rotation_euler.z = rotation
    obj.data.materials.append(mat)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return obj

def clear():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.orphans_purge(do_recursive=True)

def join(objects, name):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    return obj

def rubble(width, depth, height, seed, count=26):
    rng = random.Random(seed)
    stone = material('Weathered slate', (.105, .095, .125))
    wood = material('Splintered oak', (.25, .14, .09))
    objects = []
    for i in range(count):
        size = rng.uniform(.035, .085) * min(width, depth + width * .2)
        x, y = rng.uniform(-.45, .45) * width, rng.uniform(-.45, .45) * depth
        z = size * .22 + height * .012
        dims = (size * 1.5, size, size * .42)
        objects.append(cube('Rubble_%02d' % i, (x, y, z), dims, stone, rng.random() * math.pi))
    for i in range(5):
        objects.append(cube('Broken_beam_%02d' % i,
                            (rng.uniform(-.25, .25) * width, rng.uniform(-.3, .3) * depth, height * .04),
                            (width * rng.uniform(.18, .45), depth * .045, height * .025), wood,
                            rng.uniform(-1, 1)))
    return objects

def export_state(objects, family, state):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    path = EXPORT / ('%s_%d.glb' % (family, state))
    bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', use_selection=True,
                              export_cameras=False, export_lights=False, export_animations=False)
    return path.name

def building(family, source):
    clear()
    bpy.ops.import_scene.gltf(filepath=str(source))
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == 'MESH']
    for obj in meshes:
        matrix = obj.matrix_world.copy()
        obj.parent = None
        obj.data = obj.data.copy()
        obj.data.transform(matrix)
        obj.matrix_world.identity()
    original = join(meshes, family + '_source')
    lo = Vector(tuple(min(v.co[i] for v in original.data.vertices) for i in range(3)))
    hi = Vector(tuple(max(v.co[i] for v in original.data.vertices) for i in range(3)))
    span = hi - lo
    center = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    for vertex in original.data.vertices:
        vertex.co -= center
    manifest['models'][family] = {'offset_blender': list(center), 'size_blender': list(span), 'files': {}}
    original.hide_set(True)
    original.hide_render = True
    standing = []
    for state in STATES:
        objects = []
        if state != 0:
            obj = bpy.data.objects.new('%s_%d' % (family, state), original.data.copy())
            bpy.context.collection.objects.link(obj)
            if state < 100:
                bm = bmesh.new()
                bm.from_mesh(obj.data)
                cut_z = span.z * (.76 if state == 70 else .47)
                cut_normal = Vector((.5, 0, 1)) if state == 70 else Vector((0, 0, 1))
                cut = bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
                                             dist=.0001, plane_co=Vector((span.x * .18, 0, cut_z)),
                                             plane_no=cut_normal, clear_outer=True, clear_inner=False)
                for element in cut['geom_cut']:
                    if isinstance(element, bmesh.types.BMVert):
                        element.co.z += math.sin(element.co.x * 13 + element.co.y * 17) * span.z * .009
                remove = []
                for face in bm.faces:
                    c = face.calc_center_median()
                    x = c.x / max(span.x, .001) + .5
                    y = c.y / max(span.y, .001) + .5
                    z = c.z / max(span.z, .001)
                    missing = False if state == 70 else (x > .24 and x < .79 and y < .64)
                    if missing:
                        remove.append(face)
                bmesh.ops.delete(bm, geom=remove, context='FACES')
                bm.to_mesh(obj.data)
                bm.free()
            objects.append(obj)
        if state < 100:
            objects.extend(rubble(span.x, span.y, span.z, 410 + state, 12 if state == 70 else 28))
        for obj in objects:
            obj.location += center
        manifest['models'][family]['files'][str(state)] = export_state(objects, family, state)
        if state == 100:
            standing = objects.copy()
        for obj in objects:
            obj.hide_set(True)
            obj.hide_render = state != 100
    for obj in standing:
        obj.hide_set(False)
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / 'blend' / (family + '_damage_states.blend')))
    print('BLENDER_DAMAGE_FAMILY=' + family, flush=True)

def fortification(family):
    clear()
    manifest['models'][family] = {'files': {}}
    stone = [material('Slate_%d' % i, (.105 + i * .012, .095 + i * .012, .125 + i * .012)) for i in range(4)]
    wood = material('Gate oak', (.27, .14, .075))
    iron = material('Gate iron', (.14, .14, .18))
    standing = []
    for state in STATES:
        objects = []
        if family == 'wall':
            for row in range(5):
                for col in range(4):
                    x = -.75 + col * .5
                    if state == 0 or (state == 70 and row > 2 and col in (1, 2)) or (state == 30 and row > (1 if col == 0 else 0)):
                        continue
                    objects.append(cube('Stone_course_%d_%d' % (row, col), (x, 0, .23 + row * .46), (.48, .85, .44), stone[(row + col) % 4]))
            if state == 100:
                for col in (0, 2, 3):
                    objects.append(cube('Merlon_%d' % col, (-.75 + col * .5, 0, 2.49), (.45, .88, .36), stone[col]))
            dims = (2, 1.5, 2.5)
        else:
            for col in range(10):
                if state == 0 or (state == 30 and col not in (0, 1, 9)) or (state == 70 and col in (4, 5, 6)):
                    continue
                height = 4 if state == 100 else (2.8 if col in (2, 3, 7) else 4)
                objects.append(cube('Gate_plank_%d' % col, (-2.7 + col * .6, 0, height / 2), (.56, .3, height), wood))
            if state >= 70:
                for z in (.7, 2.9):
                    objects.append(cube('Forged_iron_band', (0, -.19, z), (5.8, .1, .16), iron))
            dims = (6, 2, 4)
        if state < 100:
            objects.extend(rubble(*dims, 900 + state, 10 if state == 70 else 24))
        manifest['models'][family]['files'][str(state)] = export_state(objects, family, state)
        if state == 100:
            standing = objects.copy()
        for obj in objects:
            obj.hide_set(True)
            obj.hide_render = state != 100
    for obj in standing:
        obj.hide_set(False)
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / 'blend' / (family + '_damage_states.blend')))
    print('BLENDER_DAMAGE_FAMILY=' + family, flush=True)

for path in sorted((ROOT / 'source').glob('*.glb')):
    building(path.stem, path)
for family in ('wall', 'gate'):
    fortification(family)
(EXPORT / 'manifest.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
(ROOT / 'manifest.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
print('BLENDER_DAMAGE_RESULT=COMPLETE', flush=True)
