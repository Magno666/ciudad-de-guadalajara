"""Exporta un humano de MakeHuman (MPFB2 en Blender, sin ventana) a glTF.

Los modelos y assets de MakeHuman son CC0 (ver recursos/CREDITOS.md); el
programa (MPFB, GPL) solo se usa como herramienta y NO va en el repo.

Uso (ver docs/animaciones.md, "Humanos realistas"):
  BLENDER_USER_RESOURCES=<dir con la extensión MPFB y data/ de assets> \\
    blender --background --python herramientas/makehuman/exportar_humano.py -- \\
      <receta.json> <salida.glb>

La receta (herramientas/makehuman/*.json) dice fenotipo, piel, ropa, zapatos,
pelo, cejas, ojos y cuántos triángulos dejar (decimado). Opcional:
"cortar": {"ropa": "<prenda>", "sobre_rodilla": 0.07} recorta el pantalón de
esa prenda a short (todo lo que quede abajo de la rodilla + 7 cm) y deja la
piel de la pierna que tapaba (la máscara de MakeHuman la habría borrado). El rig es el
"game_engine" de MPFB (huesos con los nombres del estándar de Unreal, los
mismos que la Universal Animation Library de Quaternius).
"""
import json
import sys

import bpy

argv = sys.argv[sys.argv.index("--") + 1:]
receta = json.load(open(argv[0]))
salida = argv[1]

from bl_ext.user_default.mpfb.services.humanservice import HumanService  # noqa: E402
from bl_ext.user_default.mpfb.services.targetservice import TargetService  # noqa: E402
from bl_ext.user_default.mpfb.services.exportservice import ExportService  # noqa: E402
from bl_ext.user_default.mpfb.services.objectservice import ObjectService  # noqa: E402

for _o in list(bpy.data.objects):
    bpy.data.objects.remove(_o)

info = HumanService._create_default_human_info_dict()
info["phenotype"].update(receta.get("fenotipo", {}))
info["rig"] = "game_engine"
info["skin_mhmat"] = receta["piel"]
info["skin_material_type"] = "MAKESKIN"
info["eyes_material_type"] = "MAKESKIN"
for parte in ["eyes", "eyebrows", "hair", "eyelashes"]:
    info[parte] = receta.get(parte, "")
info["clothes"] = receta.get("ropa", [])
info["clothes_material_type"] = "MAKESKIN"
# opcional: blancos de forma sueltos de MakeHuman, p. ej.
# [{"target": "nose-scale-vert-incr", "value": 0.8}] (criticos: docs/criticos.md)
info["targets"] = receta.get("targets", [])
ajustes = HumanService.get_default_deserialization_settings()
ajustes["subdiv_levels"] = 0
basemesh = HumanService.deserialize_from_dict(info, ajustes)
# el rig se ajusta a la forma final (con los pies en el piso)
HumanService.refit(basemesh)

# Hornear forma y quitar ayudantes/partes del cuerpo tapadas por la ropa.
TargetService.bake_targets(basemesh)
rig = ObjectService.find_object_of_type_amongst_nearest_relatives(basemesh, "Skeleton")
corte = receta.get("cortar")
z_corte = None
if corte:
    # rodilla = cabeza del hueso de la pantorrilla (game_engine: calf_l)
    rodilla = (rig.matrix_world @ rig.data.bones["calf_l"].head_local).z
    z_corte = rodilla + corte.get("sobre_rodilla", 0.07)
    prenda = next(o for o in bpy.data.objects if o.type == "MESH" and (o.name == corte["ropa"] or o.name.endswith("." + corte["ropa"])))
    # tope de las calcetas/zapatos: ahí abajo la piel sigue tapada
    z_zapato = 0.0
    for o in bpy.data.objects:
        if o.type == "MESH" and "shoe" in o.name.lower():
            z_zapato = max(z_zapato, max((o.matrix_world @ v.co).z for v in o.data.vertices))
    # 1) la piel entre las calcetas y el short ya no se borra
    piel_libre = 0
    for m in basemesh.modifiers:
        if m.type == "MASK" and m.vertex_group and m.vertex_group != "body":
            g = basemesh.vertex_groups.get(m.vertex_group)
            if g is None:
                continue
            quitar = [v.index for v in basemesh.data.vertices
                      if z_zapato - 0.01 < (basemesh.matrix_world @ v.co).z < z_corte - 0.035]
            g.remove(quitar)
            piel_libre += len(quitar)
    # 2) el pantalón se corta arriba de la rodilla
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(prenda.data)
    fuera = [v for v in bm.verts if (prenda.matrix_world @ v.co).z < z_corte]
    bmesh.ops.delete(bm, geom=fuera, context="VERTS")
    bm.to_mesh(prenda.data)
    bm.free()
    print("CORTE", prenda.name, "rodilla %.3f corte %.3f zapato %.3f; %d vértices de piel destapados, %d de tela fuera"
          % (rodilla, z_corte, z_zapato, piel_libre, len(fuera)))
if receta.get("extras"):
    # prendas y accesorios propios hechos por código (criticos): necesitan la
    # piel completa, antes de hornear las máscaras
    sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
    import extras_criticos  # noqa: E402
    extras_criticos.antes_de_hornear(receta, basemesh, rig)
ExportService.bake_modifiers_remove_helpers(basemesh, bake_masks=True, remove_helpers=True)

mallas = [o for o in bpy.data.objects if o.type == "MESH"]


def triangulos(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


antes = {o.name: triangulos(o) for o in mallas}
# Decimado (conserva UV y pesos): solo a lo que pase de su tope.
topes = receta.get("tope_triangulos", {})
for o in mallas:
    tope = None
    for clave, valor in topes.items():
        if o.name == clave or o.name.endswith("." + clave):
            tope = valor
    if tope and antes[o.name] > tope:
        m = o.modifiers.new("Decimar", "DECIMATE")
        m.ratio = tope / antes[o.name]
        bpy.context.view_layer.objects.active = o
        # el de decimar tiene que ir antes que el armature para aplicarlo
        while o.modifiers[0].name != "Decimar":
            bpy.ops.object.modifier_move_up(modifier="Decimar")
        bpy.ops.object.modifier_apply(modifier="Decimar")
for o in mallas:
    print("MALLA", o.name, antes[o.name], "->", triangulos(o), [m.name for m in o.data.materials])

# Texturas: sin mapas normales (presupuesto) y a lo más `max_textura` px.
max_tex = receta.get("max_textura", 1024)
for mat in bpy.data.materials:
    if not mat.use_nodes:
        continue
    arbol = mat.node_tree
    for nodo in list(arbol.nodes):
        if nodo.type == "NORMAL_MAP" or (nodo.type == "BUMP"):
            arbol.nodes.remove(nodo)
    for nodo in list(arbol.nodes):
        if nodo.type == "TEX_IMAGE" and nodo.image and not any(l.to_socket.name in ("Base Color", "Color", "Alpha") for l in nodo.outputs[0].links):
            if not nodo.outputs[0].links or all(l.to_node.type not in ("BSDF_PRINCIPLED", "MIX_RGB", "MIX") for l in nodo.outputs[0].links):
                arbol.nodes.remove(nodo)
for img in bpy.data.images:
    if img.size[0] > max_tex or img.size[1] > max_tex:
        img.scale(min(img.size[0], max_tex), min(img.size[1], max_tex))

bpy.ops.object.select_all(action="DESELECT")
rig.select_set(True)
for o in mallas:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=salida, export_format="GLB", use_selection=True,
                          export_apply=False, export_skins=True, export_morph=False,
                          export_animations=False, export_yup=True,
                          export_image_format="JPEG", export_jpeg_quality=88)
print("EXPORTADO", salida)
