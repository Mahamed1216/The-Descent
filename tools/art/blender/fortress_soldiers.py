"""The armoured soldiers of the deep (13 October 2026), in plate over mail under a tabard,
helmed, each with its own arms, after the knight of the owner's armour sheets:

    royal_footman          steel, a royal red tabard, a spear and a tower shield
    fortress_crossbowman   steel, a royal red tabard, a crossbow
    blacksteel_knight      blackened steel, a red plume, a maul, bigger than a man
    revenant_guard         plate once gilt gone dull and green at the joins, a halberd

Built round the player's skeleton, so each moves with the player's own clips: walks, swings,
guards behind a shield, staggers and falls as a delver does.

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/fortress_soldiers.py -- --species royal_footman [--stage high|low|all]
"""

import os
import sys

sys.path.insert(0, os.path.dirname(__file__))

import armour_kit as ak  # noqa: E402
import descent_kit as kit  # noqa: E402
import humanoid_kit as hk  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

SPECIES = {
    "royal_footman": {
        "scale": 1.0,
        "plate": (0.62, 0.62, 0.66),
        "tabard": (0.32, 0.04, 0.05),
        "emblem": (0.7, 0.52, 0.18),
        "arms": "spear_shield",
        "crest": False,
        "patina": None,
        "wear": 0.45,
    },
    "fortress_crossbowman": {
        "scale": 1.0,
        "plate": (0.56, 0.56, 0.6),
        "tabard": (0.3, 0.04, 0.05),
        "emblem": (0.7, 0.52, 0.18),
        "arms": "crossbow",
        "crest": False,
        "patina": None,
        "wear": 0.5,
    },
    "blacksteel_knight": {
        "scale": 1.18,
        "plate": (0.075, 0.075, 0.085),
        "tabard": (0.22, 0.03, 0.035),
        "emblem": (0.55, 0.4, 0.14),
        "arms": "maul",
        "crest": True,
        "patina": None,
        "wear": 0.35,
    },
    "revenant_guard": {
        "scale": 1.05,
        "plate": (0.62, 0.46, 0.2),
        "tabard": (0.16, 0.13, 0.09),
        "emblem": (0.5, 0.42, 0.22),
        "arms": "halberd",
        "crest": False,
        "patina": (0.12, 0.3, 0.22),
        "wear": 0.8,
    },
}
POSES = ["idle", "walk", "attack", "block", "guard", "hit", "death"]


def head_centre(rig):
    return rig.j("Head") + Vector((0.0, -0.02, 0.09)) * rig.scale


def main():
    options = kit.args()
    species = options.get("species", "royal_footman")
    spec = SPECIES[species]
    out = options.get("out", os.path.join(hk.MODELS, species))
    previews = os.path.abspath(options.get("previews", os.path.join(hk.ROOT, "art_review", "creatures", species)))
    stage = options.get("stage", "all")
    os.makedirs(previews, exist_ok=True)
    kit.reset()
    rig = hk.Rig("player", scale=spec["scale"])
    s = rig.scale
    kit.log("body", species)
    clay = kit.Clay("SoldierBody")
    hk.anatomy(clay, rig, bulk=1.05, limb=1.0, hands=True)
    body = clay.to_mesh("SoldierBody", voxel=0.005 * s, smooth=5)
    ak.finish_cloth(body, (0.16, 0.12, 0.09), seed=1)
    pieces = []
    plate_parts = []
    helm, plume = ak.great_helm(rig, head_centre(rig), crest=spec["crest"])
    plate_parts.append(helm)
    plate_parts.append(ak.cuirass(rig))
    plate_parts += ak.pauldrons(rig)
    plate_parts += ak.limb_plates(rig)
    for index, part in enumerate(plate_parts):
        ak.finish_plate(part, spec["plate"], wear=spec["wear"], seed=index * 7, patina=spec["patina"])
    pieces += plate_parts
    if plume is not None:
        ak.finish_cloth(plume, (0.4, 0.03, 0.03), seed=5)
        pieces.append(plume)
    mail = ak.mail_skirt(rig)
    ak.finish_mail(mail, (0.5, 0.5, 0.52) if spec["patina"] is None else (0.45, 0.38, 0.22), seed=9)
    pieces.append(mail)
    for index, panel in enumerate(ak.tabard(rig)):
        ak.finish_cloth(panel, spec["tabard"], emblem=spec["emblem"] if index == 0 else None, seed=11 + index)
        pieces.append(panel)
    arms = spec["arms"]
    held = []
    if arms == "spear_shield":
        held += ak.spear(rig)
        board, centre, face, side = ak.tower_shield(rig)
        ak.finish_plate(board, (0.3, 0.05, 0.05), rough=0.6, wear=0.6, seed=21)
        pieces.append(board)
    elif arms == "crossbow":
        held += ak.crossbow(rig)
    elif arms == "maul":
        held += ak.maul(rig)
    elif arms == "halberd":
        held += ak.halberd(rig)
    for obj, colour, rough, metal in held:
        if metal > 0.5:
            ak.finish_plate(obj, colour, rough=rough, wear=spec["wear"], seed=31, patina=spec["patina"])
        else:
            ak.plain(obj, colour, rough, metal)
        pieces.append(obj)
    if stage != "high":
        body_low = kit.game_mesh(body, "BodyLow", 2500, voxel=0.01 * s)
        pieces_low = []
        for piece in pieces:
            budget = 1600 if piece.name.startswith(("Cuirass", "Helm", "Mail", "Tower")) else 700
            pieces_low.append(kit.game_mesh(piece, piece.name + "_low", budget))
    high = kit.join([body] + pieces, "SoldierHigh")
    kit.set_material(high, kit.surface_material("SoldierSurface", metal_layer="metal"))
    kit.log("high-poly triangles:", kit.triangles(high))
    side_eye = Vector((3.0, -1.3, 1.35)) * s
    front_eye = Vector((0.8, -3.3, 1.3)) * s
    target = Vector((0.0, 0.0, 0.95)) * s
    if stage == "high":
        kit.preview([high], os.path.join(previews, "high_side.png"), eye=side_eye, target=target, lens=45, samples=32)
        kit.preview([high], os.path.join(previews, "high_front.png"), eye=front_eye, target=target, lens=45, samples=32)
        return
    body_count = len(body_low.data.vertices)
    low = kit.join([body_low] + pieces_low, species)
    kit.log("game mesh triangles:", kit.triangles(low))
    kit.unwrap(low)
    images = kit.bake_maps(high, low, size=1024)
    kit.save_images(images, os.path.join(previews, "textures"), species)
    kit.game_material(low, images)
    high.hide_render = True
    high.hide_set(True)
    kit.preview([low], os.path.join(previews, "low_side.png"), eye=side_eye, target=target, lens=45, samples=32)
    kit.preview([low], os.path.join(previews, "low_front.png"), eye=front_eye, target=target, lens=45, samples=32)
    if stage == "low":
        return
    kit.log("weighted by nearest bone:", kit.skin(low, rig.armature, body_vertices=body_count))
    kit.limit_weights(low, 4)
    hk.export_model(low, rig, out, POSES)
    kit.log("written", out)


if __name__ == "__main__":
    main()
