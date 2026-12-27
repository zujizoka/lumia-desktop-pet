# -*- coding: utf-8 -*-
r"""
Lumia Hybrid 3D Model Assembler — VRoid Studio 0.14.0 `.vrm` + Blender 5.2 LTS -> Unified `lumia_3d.glb`
========================================================================================================
Combines the best of BOTH worlds (Option B recommended by Gemini Neon XHigh):
  - Master VRoid Studio 0.14.0 Head (56 zero-clipping VRM BlendShapes + crisp 3D eyelashes + sparkling
    sapphire eyes + warm smile), Silky Silver-White 58-Strand Bob + Official 3D Ahoge + SpringBones,
    Articulated 30-Finger Humanoid Hands, and 54-bone Standard Humanoid Rig!
  - ALL 3 Signature Outfits packed onto ONE SINGLE SHARED ARMATURE for instant 0.1 ms switching in Godot 4.7.2:
      1. `Outfit_Casual`: Smooth pocketless cream ribbed sweater (`F00_002_01_Tops`) + Real 3D flared pleated
         charcoal-navy skirt (`F00_001_01_Bottoms` with 6 Skirt SpringBones!) + White crew socks + Dark brown
         Mary Jane strap shoes (`F00_002_01_Shoes`).
      2. `Outfit_Pajama`: Smooth pocketless pastel-peach buttoned pajama shirt (bespoke 2K UV on `F00_002_01_Tops`!)
         + Flared white-piped peach pajama shorts (`F00_008_01_Bottoms`) + Bare legs + Sculpted 3D Plush Cream
         Bunny Slippers with tall upright 3D pink-lined bunny ears & cute upturned faces!
      3. `Outfit_Winter`: Warm espresso tights & cream ribbed inner knit + Real open burgundy cable-knit cardigan
         (`F00_008_01_Tops`) + Sculpted 3D chunky red/cream tartan scarf wrapped snugly around her neck with
         fringed SpringBone tail (`Scarf_Tail_01..03`) + Real 3D flared pleated navy skirt (`F00_001_01_Bottoms`)
         + Real tan suede ankle boots (`F00_006_01_Shoes`) + Sculpted 3D fluffy cream shearling fur cuffs!
  - 20 auto-calibrated looping desktop-pet animations with soft natural finger curls!
  - Full EEVEE anime cel verification turntable + 8-expression close-up sheet!
"""
from __future__ import annotations

import math
import os
import shutil
import sys
from pathlib import Path

import numpy as np

if "--gen-textures" in sys.argv or "--stitch-qa" in sys.argv:
    import cv2
    from PIL import Image, ImageDraw, ImageFilter
else:
    import bmesh
    import bpy
    from mathutils import Euler, Matrix, Vector

VRM_DIR = Path(r"E:\Lumia\LumiaPet\tools\vroid_014\vrm_exports")
WORK_DIR = Path(r"E:\Lumia\LumiaPet\tools\vroid_014")
HYBRID_TEX_DIR = WORK_DIR / "hybrid_textures"
RENDER_DIR = Path(r"C:\Users\zoken\.gemini\antigravity\brain\30884f71-0a13-4d19-a8b7-6b0baa59a2c2\scratch")
OUT_GLB = Path(r"E:\Lumia\LumiaPet\assets\models\lumia_3d.glb")
BACKUP_V5_GLB = Path(r"E:\Lumia\LumiaPet\tools\blender\lumia_3d_v5_backup.glb")
SAMPLE_D_TOPS_GUIDE = Path(r"E:\Lumia\LumiaPet\tools\vroid_014\sample_inspect\D_589bde0f60d4_L1_1.png")

HYBRID_TEX_DIR.mkdir(parents=True, exist_ok=True)
RENDER_DIR.mkdir(parents=True, exist_ok=True)

VRM_WINTER = VRM_DIR / "Lumia_Winter.vrm"
VRM_CASUAL = VRM_DIR / "Lumia_Casual.vrm"
VRM_PAJAMA = VRM_DIR / "Lumia_Pajama.vrm"

# Official VRoid -> Godot SkeletonProfileHumanoid Bone Renaming Map
HUMANOID_RENAME: dict[str, str] = {
    "J_Bip_C_Hips": "Hips",
    "J_Bip_C_Spine": "Spine",
    "J_Bip_C_Chest": "Chest",
    "J_Bip_C_UpperChest": "UpperChest",
    "J_Bip_C_Neck": "Neck",
    "J_Bip_C_Head": "Head",
    "J_Adj_L_FaceEye": "LeftEye",
    "J_Adj_R_FaceEye": "RightEye",
    "J_Bip_L_Shoulder": "LeftShoulder",
    "J_Bip_L_UpperArm": "LeftUpperArm",
    "J_Bip_L_LowerArm": "LeftLowerArm",
    "J_Bip_L_Hand": "LeftHand",
    "J_Bip_R_Shoulder": "RightShoulder",
    "J_Bip_R_UpperArm": "RightUpperArm",
    "J_Bip_R_LowerArm": "RightLowerArm",
    "J_Bip_R_Hand": "RightHand",
    "J_Bip_L_UpperLeg": "LeftUpperLeg",
    "J_Bip_L_LowerLeg": "LeftLowerLeg",
    "J_Bip_L_Foot": "LeftFoot",
    "J_Bip_L_ToeBase": "LeftToes",
    "J_Bip_R_UpperLeg": "RightUpperLeg",
    "J_Bip_R_LowerLeg": "RightLowerLeg",
    "J_Bip_R_Foot": "RightFoot",
    "J_Bip_R_ToeBase": "RightToes",
    # Articulated 30 finger bones!
    "J_Bip_L_Thumb1": "LeftThumbMetacarpal",
    "J_Bip_L_Thumb2": "LeftThumbProximal",
    "J_Bip_L_Thumb3": "LeftThumbDistal",
    "J_Bip_L_Index1": "LeftIndexProximal",
    "J_Bip_L_Index2": "LeftIndexIntermediate",
    "J_Bip_L_Index3": "LeftIndexDistal",
    "J_Bip_L_Middle1": "LeftMiddleProximal",
    "J_Bip_L_Middle2": "LeftMiddleIntermediate",
    "J_Bip_L_Middle3": "LeftMiddleDistal",
    "J_Bip_L_Ring1": "LeftRingProximal",
    "J_Bip_L_Ring2": "LeftRingIntermediate",
    "J_Bip_L_Ring3": "LeftRingDistal",
    "J_Bip_L_Little1": "LeftLittleProximal",
    "J_Bip_L_Little2": "LeftLittleIntermediate",
    "J_Bip_L_Little3": "LeftLittleDistal",
    "J_Bip_R_Thumb1": "RightThumbMetacarpal",
    "J_Bip_R_Thumb2": "RightThumbProximal",
    "J_Bip_R_Thumb3": "RightThumbDistal",
    "J_Bip_R_Index1": "RightIndexProximal",
    "J_Bip_R_Index2": "RightIndexIntermediate",
    "J_Bip_R_Index3": "RightIndexDistal",
    "J_Bip_R_Middle1": "RightMiddleProximal",
    "J_Bip_R_Middle2": "RightMiddleIntermediate",
    "J_Bip_R_Middle3": "RightMiddleDistal",
    "J_Bip_R_Ring1": "RightRingProximal",
    "J_Bip_R_Ring2": "RightRingIntermediate",
    "J_Bip_R_Ring3": "RightRingDistal",
    "J_Bip_R_Little1": "RightLittleProximal",
    "J_Bip_R_Little2": "RightLittleIntermediate",
    "J_Bip_R_Little3": "RightLittleDistal",
}


# ==============================================================================
# PART 1: GENERATE BESPOKE HYBRID TEXTURES (SMOOTH PAJAMA TOP, TARTAN SCARF, BUNNY)
# ==============================================================================

def generate_hybrid_textures() -> dict[str, Path]:
    paths: dict[str, Path] = {}

    # 1. Bespoke 2K Pastel Peach Buttoned Pajama Shirt UV on `F00_002_01_Tops` (ZERO hoodie pockets!)
    paj_path = HYBRID_TEX_DIR / "tex_pajama_smooth_top.png"
    W, H = 2048, 2048
    guide = Image.open(SAMPLE_D_TOPS_GUIDE).convert("RGBA")
    g_arr = np.asarray(guide)
    # In sample_inspect, guide is top-down with UV interiors white/alpha==0 or bright white inside wireframe!
    lum = 0.299 * g_arr[:, :, 0] + 0.587 * g_arr[:, :, 1] + 0.114 * g_arr[:, :, 2]
    inside = (lum > 180) | (g_arr[:, :, 3] < 128)
    # Dilate generously so seams never bleed black
    import cv2
    uv_mask = cv2.morphologyEx(inside.astype(np.uint8), cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (17, 17)))
    uv_mask = cv2.dilate(uv_mask, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (11, 11))) > 0

    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    # Paint solid pastel peach across ALL bodice + sleeves (NO interior mask gaps!), leaving ONLY neck bow transparent!
    is_bow = (yy < 515) & (xx >= 530) & (xx <= 1518)
    is_skirt = yy >= 1062
    garment = (~is_bow) & (~is_skirt)

    img = np.zeros((H, W, 4), dtype=np.float32)
    base = np.array([252.0, 198.0, 182.0], dtype=np.float32)
    shade = np.array([232.0, 165.0, 150.0], dtype=np.float32)
    fold = 0.14 * np.exp(-((yy - 860.0) / 170.0) ** 2) * (0.5 + 0.5 * np.sin((xx - 1024.0) / 80.0))
    for c in range(3):
        img[:, :, c] = base[c] * (1.0 - fold) + shade[c] * fold

    # Clean shallow V-neck opening ONLY at top center of front chest (y in 515..645, x around 1024)
    v_half = np.maximum(0.0, (645.0 - yy) * 0.42)
    v_cut = (yy >= 515) & (yy < 645) & (np.abs(xx - 1024.0) < v_half)
    alpha = garment & (~v_cut)
    img[:, :, 3] = np.where(alpha, 255.0, 0.0)

    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    white_trim = (254, 249, 248, 255)
    seam_col = (196, 134, 122, 255)

    # Notched V-neck pajama lapel collar + crisp white piping (front center x=1024, y=515..650!)
    d.polygon([(965, 515), (905, 600), (982, 632), (1024, 650)], fill=(254, 206, 192, 255), outline=seam_col)
    d.polygon([(1083, 515), (1143, 600), (1066, 632), (1024, 650)], fill=(254, 206, 192, 255), outline=seam_col)
    d.line([(905, 600), (982, 632), (1024, 650), (1066, 632), (1143, 600)], fill=seam_col, width=12)
    d.line([(905, 600), (982, 632), (1024, 650), (1066, 632), (1143, 600)], fill=white_trim, width=7)
    # Center vertical white button placket + 4 cute pearl buttons
    d.line([(1024, 650), (1024, 1058)], fill=seam_col, width=12)
    d.line([(1024, 650), (1024, 1058)], fill=white_trim, width=7)
    for by in (715, 800, 885, 970):
        d.ellipse((1011, by - 12, 1037, by + 12), fill=(255, 252, 250, 255), outline=seam_col, width=3)
    # Cute left chest pocket with white top piping
    d.rounded_rectangle((1076, 720, 1166, 820), radius=12, fill=(253, 204, 189, 255), outline=seam_col, width=4)
    d.line([(1078, 739), (1164, 739)], fill=white_trim, width=8)
    d.line([(1078, 745), (1164, 745)], fill=seam_col, width=2)
    # Crisp white piping at sleeve cuffs & bottom shirt hem
    for x0, x1 in ((0, 535), (1513, 2048)):
        d.line([(x0, 965), (x1, 965)], fill=seam_col, width=14)
        d.line([(x0, 965), (x1, 965)], fill=white_trim, width=9)
    d.line([(530, 1038), (1518, 1038)], fill=seam_col, width=14)
    d.line([(530, 1038), (1518, 1038)], fill=white_trim, width=9)

    arr = np.asarray(im).copy()
    arr[:, :, 3] = np.where(alpha, 255, 0)
    Image.fromarray(arr).save(paj_path)
    paths["pajama_top"] = paj_path

    # 1b. Clean Winter Open Cardigan texture (moves pockets cleanly to FRONT panels, smooth cable-knit back!)
    wcard_path = HYBRID_TEX_DIR / "tex_winter_cardigan_clean.png"
    b_card_src = Path(r"E:\Lumia\LumiaPet\tools\vroid_014\sample_inspect\B_73f35bb1f770_L0_1.png")
    orig_c = np.asarray(Image.open(b_card_src).convert("RGBA"))
    c_alpha = orig_c[:, :, 3] > 20
    c_img = np.zeros((H, W, 4), dtype=np.float32)
    c_base = np.array([144.0, 50.0, 72.0], dtype=np.float32)
    c_shade = np.array([116.0, 36.0, 54.0], dtype=np.float32)
    is_slv = yy < 430
    k_torso = 0.5 + 0.5 * np.sin(xx * (2.0 * math.pi / 26.0))
    k_slv = 0.5 + 0.5 * np.sin(yy * (2.0 * math.pi / 26.0))
    s_cable = np.where(
        is_slv,
        0.5 + 0.5 * np.sin(yy * (2.0 * math.pi / 56.0)) * np.cos(xx * (2.0 * math.pi / 90.0)),
        0.5 + 0.5 * np.sin(xx * (2.0 * math.pi / 56.0)) * np.cos(yy * (2.0 * math.pi / 90.0)),
    )
    is_cf = is_slv & ((xx < 170) | (xx > 1878))
    is_hm = (~is_slv) & (yy > 1265)
    c_rib = np.where(is_slv, k_slv, k_torso)
    c_mix = np.clip(np.where(is_cf | is_hm, 0.35 + 0.35 * c_rib, 0.15 + 0.25 * s_cable + 0.12 * c_rib), 0.0, 0.72)
    for c in range(3):
        c_img[:, :, c] = c_base[c] * (1.0 - c_mix * 0.45) + c_shade[c] * (c_mix * 0.45)
    c_img[:, :, 3] = np.where(c_alpha, 255.0, 0.0)
    cim = Image.fromarray(np.clip(c_img, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(radius=0.8))
    cd = ImageDraw.Draw(cim)
    c_seam = (84, 24, 38, 255)
    # Front patch pockets strictly on FRONT panels (x in 765..885 & 1163..1283)! Back stays 100% smooth knit!
    for px0, px1 in ((775, 885), (1163, 1273)):
        cd.rounded_rectangle((px0, 1025, px1, 1205), radius=12, fill=(134, 44, 64, 255), outline=c_seam, width=4)
        cd.line([(px0 + 6, 1048), (px1 - 6, 1048)], fill=c_seam, width=3)
    for by in (780, 930, 1080, 1200):
        cd.ellipse((1118, by - 14, 1146, by + 14), fill=(76, 32, 36, 255), outline=(44, 16, 20, 255), width=3)
    cd.line([(360, 1265), (1688, 1265)], fill=c_seam, width=4)
    cd.line([(170, 0), (170, 430)], fill=c_seam, width=4)
    cd.line([(1878, 0), (1878, 430)], fill=c_seam, width=4)
    carr = np.asarray(cim).copy()
    carr[:, :, 3] = np.where(c_alpha, 255, 0)
    Image.fromarray(carr).save(wcard_path)
    paths["winter_cardigan"] = wcard_path

    # 2. Crisp 1024px Cozy Red-Burgundy & Warm Cream Tartan Plaid Scarf Texture
    scarf_path = HYBRID_TEX_DIR / "tex_winter_tartan_scarf.png"
    S = 1024
    syy, sxx = np.mgrid[0:S, 0:S]
    sc = np.zeros((S, S, 3), dtype=np.float32)
    sc[:, :] = np.array([178.0, 48.0, 48.0])  # Cozy berry-crimson base
    # Deep wine broad stripes
    deep_h = ((syy % 128) >= 48) & ((syy % 128) < 88)
    deep_v = ((sxx % 128) >= 48) & ((sxx % 128) < 88)
    sc[deep_h] = sc[deep_h] * 0.72 + np.array([24.0, 6.0, 10.0]) * 0.28
    sc[deep_v] = sc[deep_v] * 0.72 + np.array([24.0, 6.0, 10.0]) * 0.28
    # Soft warm-cream tartan accent lines
    cr_h = ((syy % 128) >= 18) & ((syy % 128) < 26)
    cr_v = ((sxx % 128) >= 18) & ((sxx % 128) < 26)
    sc[cr_h | cr_v] = np.array([246.0, 229.0, 198.0])
    # Thin golden-ochre highlight pinstripes
    gd_h = ((syy % 128) >= 66) & ((syy % 128) < 71)
    gd_v = ((sxx % 128) >= 66) & ((sxx % 128) < 71)
    sc[gd_h | gd_v] = np.array([224.0, 174.0, 102.0])
    # Subtle soft wool weave texture
    weave = (np.sin(sxx * 0.9) * np.sin(syy * 0.9)) * 4.5
    sc = np.clip(sc + weave[:, :, None], 0, 255).astype(np.uint8)
    Image.fromarray(sc).filter(ImageFilter.GaussianBlur(radius=0.5)).save(scarf_path)
    paths["winter_scarf"] = scarf_path

    # 3. Adorable 512px Plush Bunny Slipper Face Texture
    bunny_path = HYBRID_TEX_DIR / "tex_bunny_face.png"
    B = 512
    bim = Image.new("RGB", (B, B), (252, 244, 234))
    bd = ImageDraw.Draw(bim)
    # Two glossy dark espresso bead eyes with tiny white catchlights
    for ex in (170, 342):
        bd.ellipse((ex - 26, 200, ex + 26, 254), fill=(62, 42, 38))
        bd.ellipse((ex - 14, 210, ex - 2, 222), fill=(255, 255, 255))
    # Soft rosy peach cheek ovals
    bd.ellipse((98, 254, 168, 294), fill=(252, 194, 190))
    bd.ellipse((344, 254, 414, 294), fill=(252, 194, 190))
    # Cute pink bunny nose & little `ω` smile
    bd.ellipse((238, 246, 274, 268), fill=(240, 138, 152))
    bd.arc((216, 256, 256, 294), start=10, end=165, fill=(102, 66, 62), width=6)
    bd.arc((256, 256, 296, 294), start=15, end=170, fill=(102, 66, 62), width=6)
    bim.save(bunny_path)
    paths["bunny_face"] = bunny_path

    return paths


# ==============================================================================
# PART 2: BLENDER MESH & MATERIAL HELPERS
# ==============================================================================

def make_pbr_mat(name: str, color=(1.0, 1.0, 1.0), tex_path: Path | None = None, roughness: float = 0.72, alpha_clip: bool = False) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.12
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    if tex_path is not None and tex_path.exists():
        img = bpy.data.images.load(str(tex_path), check_existing=True)
        img.pack()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha_clip:
            nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
            if hasattr(mat, "blend_method"):
                mat.blend_method = "CLIP"
    else:
        bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    return mat


def _find_image_on_material(mat: bpy.types.Material | None) -> bpy.types.Image | None:
    if mat is None or not mat.use_nodes or mat.node_tree is None:
        return None
    for n in mat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image is not None:
            return n.image
    return None


def prune_transparent_faces(obj: bpy.types.Object, mat_indices: set[int] | None = None, alpha_thresh: float = 0.08) -> int:
    """Delete polygons whose UV texture pixels are completely transparent (removes hidden VRoid coat/bow/dress tails!)."""
    me = obj.data
    if not me.uv_layers:
        return 0
    uv_layer = me.uv_layers.active.data

    # Cache alpha arrays per material slot
    alpha_cache: dict[int, tuple[np.ndarray, int, int]] = {}
    for mi, mat in enumerate(me.materials):
        if mat_indices is not None and mi not in mat_indices:
            continue
        img = _find_image_on_material(mat)
        if img is None:
            continue
        w, h = img.size[0], img.size[1]
        if w <= 0 or h <= 0:
            continue
        pix = np.array(img.pixels[:], dtype=np.float32).reshape((h, w, 4))
        alpha_cache[mi] = (pix[:, :, 3], w, h)

    if not alpha_cache:
        return 0

    bm = bmesh.new()
    bm.from_mesh(me)
    bm_uv = bm.loops.layers.uv.active
    to_del = []
    for f in bm.faces:
        if f.material_index not in alpha_cache:
            continue
        a_arr, w, h = alpha_cache[f.material_index]
        # Sample every loop UV + polygon UV centroid
        max_a = 0.0
        us, vs = [], []
        for lp in f.loops:
            u, v = lp[bm_uv].uv.x, lp[bm_uv].uv.y
            us.append(u); vs.append(v)
            ix = max(0, min(w - 1, int(u * (w - 1))))
            iy = max(0, min(h - 1, int(v * (h - 1))))
            val = float(a_arr[iy, ix])
            if val > max_a:
                max_a = val
        if max_a < alpha_thresh and us:
            cu, cv = sum(us) / len(us), sum(vs) / len(vs)
            ix = max(0, min(w - 1, int(cu * (w - 1))))
            iy = max(0, min(h - 1, int(cv * (h - 1))))
            max_a = max(max_a, float(a_arr[iy, ix]))
        if max_a < alpha_thresh:
            to_del.append(f)

    n_del = len(to_del)
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="FACES")
        # Remove loose orphan verts
        loose = [v for v in bm.verts if len(v.link_faces) == 0]
        if loose:
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
        bm.to_mesh(me)
        me.update()
    bm.free()
    return n_del


def extract_submesh_by_material_substr(src_obj: bpy.types.Object, name: str, substrs: list[str], extra_filter_fn=None) -> bpy.types.Object:
    """Duplicate src_obj and keep ONLY polygons matching material name substrings (plus optional vertex/UV filter)."""
    dup = src_obj.copy()
    dup.data = src_obj.data.copy()
    dup.name = name
    bpy.context.collection.objects.link(dup)

    keep_mats = {
        i for i, m in enumerate(dup.data.materials)
        if m is not None and any(s in m.name for s in substrs)
    }
    bm = bmesh.new()
    bm.from_mesh(dup.data)
    bm_uv = bm.loops.layers.uv.active
    to_del = []
    for f in bm.faces:
        if f.material_index not in keep_mats:
            to_del.append(f)
        elif extra_filter_fn is not None and not extra_filter_fn(f, bm_uv):
            to_del.append(f)
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="FACES")
        loose = [v for v in bm.verts if len(v.link_faces) == 0]
        if loose:
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
        bm.to_mesh(dup.data)
        dup.data.update()
    bm.free()

    # Remove unused material slots cleanly
    bpy.context.view_layer.objects.active = dup
    bpy.ops.object.material_slot_remove_unused()
    return dup


def bind_mesh_to_armature(obj: bpy.types.Object, arm_obj: bpy.types.Object) -> None:
    obj.parent = arm_obj
    obj.matrix_parent_inverse = Matrix.Identity(4)
    obj.modifiers.clear()
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj


def join_objects(objs: list[bpy.types.Object], final_name: str, arm_obj: bpy.types.Object) -> bpy.types.Object:
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    res = bpy.context.active_object
    res.name = final_name
    res.data.name = final_name + "_Mesh"
    bind_mesh_to_armature(res, arm_obj)
    return res


def add_loft_tube(bm: bmesh.types.BMesh, rings: list[list[Vector]], cap_start: bool = False, cap_end: bool = False, mat_idx: int = 0, uv_layer=None, closed_ring: bool = True, v_start: float = 0.0, v_end: float = 1.0) -> list:
    v_rings = [[bm.verts.new(p) for p in r] for r in rings]
    nr = len(v_rings)
    ns = len(v_rings[0])
    for i in range(nr - 1):
        v0 = v_start + (v_end - v_start) * (i / float(max(1, nr - 1)))
        v1 = v_start + (v_end - v_start) * ((i + 1) / float(max(1, nr - 1)))
        n_seg = ns if closed_ring else ns - 1
        for j in range(n_seg):
            jn = (j + 1) % ns
            u0 = j / float(max(1, n_seg))
            u1 = (j + 1) / float(max(1, n_seg))
            try:
                f = bm.faces.new((v_rings[i][j], v_rings[i][jn], v_rings[i + 1][jn], v_rings[i + 1][j]))
                f.smooth = True
                f.material_index = mat_idx
                if uv_layer is not None:
                    uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
                    for lp, uv in zip(f.loops, uvs):
                        lp[uv_layer].uv = uv
            except ValueError:
                pass
    if cap_start and len(v_rings[0]) >= 3:
        try:
            f = bm.faces.new(list(reversed(v_rings[0])))
            f.smooth = True; f.material_index = mat_idx
        except ValueError:
            pass
    if cap_end and len(v_rings[-1]) >= 3:
        try:
            f = bm.faces.new(v_rings[-1])
            f.smooth = True; f.material_index = mat_idx
        except ValueError:
            pass
    return [v for r in v_rings for v in r]


def add_ellipsoid(bm: bmesh.types.BMesh, center: Vector, radii: Vector, seg_u: int = 16, seg_v: int = 10, rot_euler: Euler | None = None, mat_idx: int = 0, uv_layer=None) -> list:
    rot = rot_euler.to_matrix() if rot_euler is not None else Matrix.Identity(3)
    rings = []
    for iv in range(1, seg_v):
        phi = math.pi * (iv / float(seg_v))
        sp, cp = math.sin(phi), math.cos(phi)
        r = []
        for iu in range(seg_u):
            th = 2.0 * math.pi * (iu / float(seg_u))
            p = Vector((math.cos(th) * sp * radii.x, math.sin(th) * sp * radii.y, cp * radii.z))
            r.append(center + rot @ p)
        rings.append(r)
    top_p = center + rot @ Vector((0.0, 0.0, radii.z))
    bot_p = center + rot @ Vector((0.0, 0.0, -radii.z))
    v_top = bm.verts.new(top_p)
    v_bot = bm.verts.new(bot_p)
    v_rings = [[bm.verts.new(p) for p in r] for r in rings]
    all_v = [v_top, v_bot] + [v for r in v_rings for v in r]
    for j in range(seg_u):
        jn = (j + 1) % seg_u
        try:
            f = bm.faces.new((v_top, v_rings[0][jn], v_rings[0][j]))
            f.smooth = True; f.material_index = mat_idx
        except ValueError:
            pass
        try:
            f = bm.faces.new((v_bot, v_rings[-1][j], v_rings[-1][jn]))
            f.smooth = True; f.material_index = mat_idx
        except ValueError:
            pass
    for i in range(len(v_rings) - 1):
        for j in range(seg_u):
            jn = (j + 1) % seg_u
            try:
                f = bm.faces.new((v_rings[i][j], v_rings[i][jn], v_rings[i + 1][jn], v_rings[i + 1][j]))
                f.smooth = True; f.material_index = mat_idx
            except ValueError:
                pass
    return all_v


# ==============================================================================
# PART 3: SCULPT 3D HERO PROPS ON VROID COORDINATES (+Y FORWARD, METERS!)
# ==============================================================================

def build_3d_winter_scarf(arm_obj: bpy.types.Object, scarf_mat: bpy.types.Material) -> bpy.types.Object:
    """
    Build Lumia's chunky 3D red-cream tartan plaid winter scarf in native VRM space (+Y forward):
      - Double cozy neck wrap snugly cradling Lumia's neck (`z = 1.215..1.318`, `y_center = -0.004`)
      - Hanging front fringed plaid scarf tail (`x = -0.048`, `y = +0.095..0.118`, `z = 1.225..0.995`)
        weighted smoothly to 3 SpringBones (`Scarf_Tail_01..03`) parented to `J_Bip_C_UpperChest`!
    """
    # First add 3 SpringBones (`Scarf_Tail_01..03`) to the Armature!
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_obj.data.edit_bones
    parent_uc = eb.get("J_Bip_C_UpperChest") or eb.get("UpperChest")
    tail_pts = [
        Vector((-0.048, 0.106, 1.220)),
        Vector((-0.050, 0.116, 1.150)),
        Vector((-0.052, 0.118, 1.075)),
        Vector((-0.053, 0.116, 0.995)),
    ]
    prev_b = parent_uc
    for i in range(3):
        b = eb.new(f"Scarf_Tail_0{i + 1}")
        b.head = tail_pts[i]
        b.tail = tail_pts[i + 1]
        b.parent = prev_b
        b.use_connect = (i > 0)
        prev_b = b
    bpy.ops.object.mode_set(mode="OBJECT")

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # 1. Two plump overlapping tartan neck coils (matching winter_turnaround.png & Nano Banana VRoid sheet!)
    for cz_base, rx_c, ry_c, tilt_c, r_tube in (
        (1.288, 0.068, 0.066,  0.012, 0.025),
        (1.246, 0.082, 0.076, -0.014, 0.028),
    ):
        rings = []
        for iu in range(30):
            th = 2.0 * math.pi * iu / 30.0
            cx = math.cos(th) * rx_c
            cy = math.sin(th) * ry_c + 0.002
            # Gentle dip in front (+Y where sin(th) > 0)
            cz = cz_base + tilt_c * math.sin(th) - 0.012 * max(0.0, math.sin(th))
            nrm = Vector((math.cos(th), math.sin(th), 0.0))
            rings.append([
                Vector((cx, cy, cz))
                + nrm * (math.cos(2.0 * math.pi * iv / 14) * r_tube)
                + Vector((0.0, 0.0, math.sin(2.0 * math.pi * iv / 14) * r_tube * 1.12))
                for iv in range(14)
            ])
        rings.append([p.copy() for p in rings[0]])
        add_loft_tube(bm, rings, cap_start=False, cap_end=False, mat_idx=0, uv_layer=uv_layer, v_start=0.0, v_end=2.0)

    # 2. Front hanging SpringBone tartan scarf tail (+Y front chest, slightly left of center x = -0.048!)
    bm.verts.index_update()
    tail_start_idx = len(bm.verts)
    t_rings = []
    for i, tp in enumerate(tail_pts):
        w = 0.036 + 0.004 * (i / 3.0)
        d = 0.0085
        t_rings.append([
            tp + Vector((-w,  d, 0)), tp + Vector((0,  d * 1.25, 0)), tp + Vector((w,  d, 0)),
            tp + Vector(( w, -d, 0)), tp + Vector((0, -d * 1.25, 0)), tp + Vector((-w, -d, 0)),
        ])
    add_loft_tube(bm, t_rings, cap_start=True, cap_end=True, mat_idx=0, uv_layer=uv_layer, v_start=0.0, v_end=0.75)

    # 7 cute tassel fringes at bottom of scarf tail
    for fi in range(7):
        fx = -0.053 + (fi - 3.0) * 0.011
        fr_top = Vector((fx, 0.116, 0.998))
        fr_bot = Vector((fx + 0.001, 0.118, 0.966))
        r_top = [fr_top + Vector((math.cos(2 * math.pi * k / 6) * 0.0030, math.sin(2 * math.pi * k / 6) * 0.0030, 0)) for k in range(6)]
        r_bot = [fr_bot + Vector((math.cos(2 * math.pi * k / 6) * 0.0020, math.sin(2 * math.pi * k / 6) * 0.0020, 0)) for k in range(6)]
        add_loft_tube(bm, [r_top, r_bot], cap_start=True, cap_end=True, mat_idx=0, uv_layer=uv_layer, v_start=0.75, v_end=0.95)

    bm.verts.index_update()
    total_v = len(bm.verts)

    me = bpy.data.meshes.new("Winter_Scarf_3D_Mesh")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(scarf_mat)
    obj = bpy.data.objects.new("Winter_Scarf_3D", me)
    bpy.context.collection.objects.link(obj)

    # Weight neck coils smoothly between J_Bip_C_UpperChest (75%) and J_Bip_C_Neck (25%)
    vg_uc = obj.vertex_groups.new(name="J_Bip_C_UpperChest")
    vg_nk = obj.vertex_groups.new(name="J_Bip_C_Neck")
    for vi in range(tail_start_idx):
        z = me.vertices[vi].co.z
        t_nk = max(0.0, min(0.55, (z - 1.245) / 0.095))
        vg_uc.add([vi], 1.0 - t_nk, "REPLACE")
        if t_nk > 0.01:
            vg_nk.add([vi], t_nk, "REPLACE")

    # Weight hanging tail smoothly across UpperChest -> Scarf_Tail_01..03!
    st_names = ["J_Bip_C_UpperChest", "Scarf_Tail_01", "Scarf_Tail_02", "Scarf_Tail_03"]
    st_vgs = {bn: (obj.vertex_groups.get(bn) or obj.vertex_groups.new(name=bn)) for bn in st_names}
    for vi in range(tail_start_idx, total_v):
        z = me.vertices[vi].co.z
        t = max(0.0, min(1.0, (1.225 - z) / (1.225 - 0.990)))
        u = t * 3.0
        lo = int(math.floor(u))
        fr = u - lo
        b0, b1 = st_names[min(3, lo)], st_names[min(3, lo + 1)]
        if b0 == b1:
            st_vgs[b1].add([vi], 1.0, "REPLACE")
        else:
            st_vgs[b0].add([vi], 1.0 - fr, "REPLACE")
            st_vgs[b1].add([vi], fr, "REPLACE")

    bind_mesh_to_armature(obj, arm_obj)
    return obj


def build_3d_winter_boot_fur_cuffs(arm_obj: bpy.types.Object, fur_mat: bpy.types.Material) -> bpy.types.Object:
    """Fluffy scalloped 3D cream shearling fur collars snugly crowning both VRoid ankle boots (`z ≈ 0.152`)."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    left_end = 0
    for side_idx, (sx, bone_low, bone_foot) in enumerate(((-0.043, "J_Bip_L_LowerLeg", "J_Bip_L_Foot"), (0.043, "J_Bip_R_LowerLeg", "J_Bip_R_Foot"))):
        rings = []
        for iu in range(28):
            th = 2.0 * math.pi * iu / 28.0
            wave = 0.0024 * math.sin(th * 9.0)
            fc = Vector((sx + math.cos(th) * (0.036 + wave), -0.015 + math.sin(th) * (0.042 + wave), 0.150))
            nrm = Vector((math.cos(th), math.sin(th), 0.0))
            rings.append([
                fc
                + nrm * (math.cos(2.0 * math.pi * iv / 12) * (0.0145 + wave * 0.5))
                + Vector((0.0, 0.0, math.sin(2.0 * math.pi * iv / 12) * 0.0185))
                for iv in range(12)
            ])
        rings.append([p.copy() for p in rings[0]])
        add_loft_tube(bm, rings, cap_start=False, cap_end=False, mat_idx=0, uv_layer=uv_layer)
        if side_idx == 0:
            bm.verts.index_update()
            left_end = len(bm.verts)

    bm.verts.index_update()
    total_v = len(bm.verts)
    me = bpy.data.meshes.new("Winter_BootFur_Mesh")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(fur_mat)
    obj = bpy.data.objects.new("Winter_BootFur_3D", me)
    bpy.context.collection.objects.link(obj)

    vg_ll = obj.vertex_groups.new(name="J_Bip_L_LowerLeg")
    vg_lf = obj.vertex_groups.new(name="J_Bip_L_Foot")
    vg_rl = obj.vertex_groups.new(name="J_Bip_R_LowerLeg")
    vg_rf = obj.vertex_groups.new(name="J_Bip_R_Foot")
    for vi in range(left_end):
        vg_ll.add([vi], 0.72, "REPLACE")
        vg_lf.add([vi], 0.28, "REPLACE")
    for vi in range(left_end, total_v):
        vg_rl.add([vi], 0.72, "REPLACE")
        vg_rf.add([vi], 0.28, "REPLACE")
    bind_mesh_to_armature(obj, arm_obj)
    return obj


def build_3d_pajama_bunny_slippers(
    arm_obj: bpy.types.Object,
    plush_mat: bpy.types.Material,
    face_mat: bpy.types.Material,
    ear_in_mat: bpy.types.Material,
    sole_mat: bpy.types.Material,
) -> bpy.types.Object:
    """
    Adorable sculpted 3D plush cream bunny slippers in native VRM space (+Y forward, centered on L/R feet):
      - Warm tan oval soles (`z = 0.00..0.018`)
      - Plump rounded white-cream plush bodies hugging VRoid feet (`x = ±0.044`, `y = -0.055..+0.125`, `z = 0.01..0.072`)
      - Upturned front bunny face dome (25° upward UV tilt so eyes + pink nose read clearly from camera!)
      - Tall upright 3D V-splayed bunny ears (`z = 0.068..0.148`) with soft rosy pink inner hollows!
    """
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    left_end = 0
    for side_idx, sx in enumerate((-0.044, 0.044)):
        # 1. Warm tan sole
        add_ellipsoid(bm, Vector((sx, 0.032, 0.011)), Vector((0.047, 0.094, 0.011)), seg_u=18, seg_v=6, mat_idx=3, uv_layer=uv_layer)
        # 2. Plump plush cream slipper body
        add_ellipsoid(bm, Vector((sx, 0.032, 0.042)), Vector((0.049, 0.092, 0.036)), seg_u=18, seg_v=10, mat_idx=0, uv_layer=uv_layer)
        # 3. Rounded bunny head dome on front vamp (+Y front!) with 25°-upward-tilted face UV!
        fv = add_ellipsoid(bm, Vector((sx, 0.082, 0.048)), Vector((0.046, 0.046, 0.038)), seg_u=18, seg_v=10, mat_idx=1, uv_layer=uv_layer)
        fset = set(fv)
        c25, s25 = math.cos(math.radians(25.0)), math.sin(math.radians(25.0))
        for f in bm.faces:
            if f.material_index == 1 and all(v in fset for v in f.verts):
                for lp in f.loops:
                    co = lp.vert.co
                    dx = -(co.x - sx)  # mirror for +Y front facing camera
                    dy = co.y - 0.082
                    dz = co.z - 0.048
                    dz_tilt = dz * c25 + dy * s25
                    u = 0.5 + dx / 0.088
                    v = 0.48 + dz_tilt / 0.076
                    lp[uv_layer].uv = (max(0.02, min(0.98, u)), max(0.02, min(0.98, v)))
        # 4. Tall upright 3D V-splayed bunny ears (z = 0.070..0.155) + rosy pink inner hollows!
        for es in (-1.0, 1.0):
            ec = Vector((sx + es * 0.022, 0.064, 0.112))
            rot_e = Euler((-0.18, es * 0.24, 0.0))
            add_ellipsoid(bm, ec, Vector((0.0135, 0.010, 0.036)), seg_u=12, seg_v=8, rot_euler=rot_e, mat_idx=0, uv_layer=uv_layer)
            add_ellipsoid(bm, ec + Vector((0.0, 0.0062, -0.001)), Vector((0.0082, 0.0055, 0.025)), seg_u=10, seg_v=6, rot_euler=rot_e, mat_idx=2, uv_layer=uv_layer)

        if side_idx == 0:
            bm.verts.index_update()
            left_end = len(bm.verts)

    bm.verts.index_update()
    total_v = len(bm.verts)
    me = bpy.data.meshes.new("Pajama_BunnySlippers_Mesh")
    bm.to_mesh(me)
    bm.free()
    for m in (plush_mat, face_mat, ear_in_mat, sole_mat):
        me.materials.append(m)
    obj = bpy.data.objects.new("Pajama_BunnySlippers_3D", me)
    bpy.context.collection.objects.link(obj)

    vg_lf = obj.vertex_groups.new(name="J_Bip_L_Foot")
    vg_lt = obj.vertex_groups.new(name="J_Bip_L_ToeBase")
    vg_rf = obj.vertex_groups.new(name="J_Bip_R_Foot")
    vg_rt = obj.vertex_groups.new(name="J_Bip_R_ToeBase")
    for vi in range(left_end):
        y = me.vertices[vi].co.y
        t = max(0.0, min(1.0, (y - 0.045) / 0.055))
        vg_lf.add([vi], 1.0 - t * 0.65, "REPLACE")
        if t > 0.01:
            vg_lt.add([vi], t * 0.65, "REPLACE")
    for vi in range(left_end, total_v):
        y = me.vertices[vi].co.y
        t = max(0.0, min(1.0, (y - 0.045) / 0.055))
        vg_rf.add([vi], 1.0 - t * 0.65, "REPLACE")
        if t > 0.01:
            vg_rt.add([vi], t * 0.65, "REPLACE")
    bind_mesh_to_armature(obj, arm_obj)
    return obj


# ==============================================================================
# PART 4: SHAPE KEYS, HUMANOID BONE RENAMING & 20 CALIBRATED ANIMATIONS
# ==============================================================================

def setup_lumia_face_shape_keys(face_obj: bpy.types.Object) -> None:
    """
    Create crisp, zero-clipping Lumia facial BlendShapes (`blink`, `happy`, `sad`, `surprised`,
    `think`, `shy`, `pout`, `mouth_aa`, `mouth_oh`) directly from VRoid 0.14.0's official VRM targets!
    Verified VRM target indices from `Lumia_Winter.vrm`:
      target_1=Angry, target_2=Fun, target_3=Joy, target_4=Sorrow, target_5=Surprised,
      target_13=Blink, target_15=Blink_L, target_37=A, target_39=U, target_41=O
    """
    sk = face_obj.data.shape_keys
    if sk is None:
        return
    kb = sk.key_blocks

    def make_combined_key(new_name: str, recipe: dict[str, float]) -> None:
        if new_name in kb:
            return
        basis = kb["Basis"].data
        nk = face_obj.shape_key_add(name=new_name, from_mix=False)
        for i in range(len(basis)):
            co = basis[i].co.copy()
            for src_name, w in recipe.items():
                if src_name in kb:
                    co += (kb[src_name].data[i].co - basis[i].co) * w
            nk.data[i].co = co

    make_combined_key("blink",     {"target_13": 1.0})
    make_combined_key("happy",     {"target_3":  1.0})
    make_combined_key("sad",       {"target_4":  1.0})
    make_combined_key("surprised", {"target_5":  1.0})
    make_combined_key("mouth_aa",  {"target_37": 1.0})
    make_combined_key("mouth_oh",  {"target_41": 1.0})
    make_combined_key("pout",      {"target_1":  0.75, "target_39": 0.45})
    make_combined_key("think",     {"target_4":  0.35, "target_15": 0.28, "target_39": 0.30})
    make_combined_key("shy",       {"target_2":  0.70, "target_13": 0.28})

    # Cleanly remove intermediate raw `target_*` duplicates? Keep core VRM A/I/U/E/O + Blink_L/R renamed, drop unneeded duplicates to keep .glb compact!
    keep_renames = {
        "target_2": "vrm_fun",
        "target_14": "blink_r",
        "target_15": "blink_l",
        "target_38": "mouth_ii",
        "target_39": "mouth_uu",
        "target_40": "mouth_ee",
    }
    for old, new in keep_renames.items():
        if old in kb and new not in kb:
            kb[old].name = new

    # Prune raw `target_*` shapes so Godot BlendShape inspector is ultra-clean & lightweight!
    bpy.context.view_layer.objects.active = face_obj
    for kname in [k.name for k in kb if k.name.startswith("target_")]:
        idx = kb.find(kname)
        if idx >= 0:
            face_obj.active_shape_key_index = idx
            bpy.ops.object.shape_key_remove()

    # CRITICAL: Reset EVERY shape key value cleanly to 0.0 so exported GLB starts in crisp neutral pose!
    for k in face_obj.data.shape_keys.key_blocks:
        if k.name != "Basis":
            k.value = 0.0
    face_obj.active_shape_key_index = 0


def rename_bones_to_humanoid_and_clean_springs(arm_obj: bpy.types.Object) -> list[tuple[str, str]]:
    """
    Rename 54 VRoid `J_Bip_*`/`J_Adj_*` bones to official Godot `SkeletonProfileHumanoid` names,
    AND give clean semantic names to all VRoid Hair/Ahoge/Skirt SpringBone chains!
    Returns list of `(root_bone, end_bone)` SpringBone chain pairs for verification!
    """
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_obj.data.edit_bones

    # 1. Humanoid rename
    for old, new in HUMANOID_RENAME.items():
        if old in eb:
            eb[old].name = new

    # 2. Cleanly rename HairJoint-* chains (recognizing the Ahoge chain `92f42ad7`!)
    hair_roots = [
        b for b in eb
        if b.name.startswith("HairJoint-") and b.parent and b.parent.name == "Head"
    ]
    spring_chains: list[tuple[str, str]] = []
    hair_idx = 1
    for hr in hair_roots:
        is_ahoge = ("92f42ad7" in hr.name)
        prefix = "Hair_Ahoge" if is_ahoge else f"Hair_Bob{hair_idx}"
        if not is_ahoge:
            hair_idx += 1
        cur = hr
        step = 1
        chain_names = []
        while cur is not None:
            new_n = f"{prefix}_0{step}"
            cur.name = new_n
            chain_names.append(new_n)
            nxt = [c for c in cur.children if c.name.startswith("HairJoint-")]
            cur = nxt[0] if nxt else None
            step += 1
        if len(chain_names) >= 2:
            spring_chains.append((chain_names[0], chain_names[-1]))

    # 3. Cleanly rename Skirt SpringBone chains
    skirt_map = [
        ("J_Sec_L_SkirtFront", "Skirt_LF_01", "Skirt_LF_02"),
        ("J_Sec_R_SkirtFront", "Skirt_RF_01", "Skirt_RF_02"),
        ("J_Sec_L_SkirtBack",  "Skirt_LB_01", "Skirt_LB_02"),
        ("J_Sec_R_SkirtBack",  "Skirt_RB_01", "Skirt_RB_02"),
        ("J_Sec_L_SkirtSide",  "Skirt_LS_01", "Skirt_LS_02"),
        ("J_Sec_R_SkirtSide",  "Skirt_RS_01", "Skirt_RS_02"),
    ]
    for old_r, new_r, new_e in skirt_map:
        if old_r in eb:
            b = eb[old_r]
            b.name = new_r
            if b.children:
                b.children[0].name = new_e
                spring_chains.append((new_r, new_e))

    if "Scarf_Tail_01" in eb and "Scarf_Tail_03" in eb:
        spring_chains.append(("Scarf_Tail_01", "Scarf_Tail_03"))

    bpy.ops.object.mode_set(mode="OBJECT")
    print(f"[SPRINGS] Renamed {len(spring_chains)} SpringBone chains:", spring_chains)
    return spring_chains


def build_20_calibrated_animations(arm_obj: bpy.types.Object) -> None:
    """
    Build all 20 looping desktop-pet animations with AUTOMATIC runtime axis calibration directly
    on the VRoid Humanoid skeleton (so arms adduct downward cleanly, legs kick forward cleanly,
    and all 30 articulated fingers curl into soft natural anime hands!).
    """
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    pb = arm_obj.pose.bones

    core_bones = [
        "Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
        "LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
        "RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
        "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
        "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes",
    ]
    finger_bones = [
        b.name for b in pb
        if any(f in b.name for f in ("Thumb", "Index", "Middle", "Ring", "Little"))
    ]
    all_anim_bones = [bn for bn in core_bones if bn in pb] + finger_bones
    for bn in all_anim_bones:
        pb[bn].rotation_mode = "XYZ"

    def reset_pose() -> None:
        for b in pb:
            b.location = Vector((0.0, 0.0, 0.0))
            b.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
            b.scale = Vector((1.0, 1.0, 1.0))

    def set_rot(bn: str, x: float, y: float, z: float) -> None:
        if bn in pb:
            pb[bn].rotation_euler = Euler((math.radians(x), math.radians(y), math.radians(z)), "XYZ")

    def set_loc(bn: str, x: float, y: float, z: float) -> None:
        if bn in pb:
            pb[bn].location = Vector((x, y, z))

    def set_hips_world(wx: float, wy: float, wz: float) -> None:
        if "Hips" in pb:
            inv_rot = (arm_obj.matrix_world.to_3x3() @ pb["Hips"].bone.matrix_local.to_3x3()).inverted()
            pb["Hips"].location = inv_rot @ Vector((wx, wy, wz))

    # --- AUTO-CALIBRATE EVERY JOINT ROTATION AXIS ON THIS EXACT VROID ARMATURE! ---
    # Remember: in native VRM space, character faces +Y, head is +Z, character's Left hand is -X!
    def find_axis_for_delta(bn: str, probe_bn: str, target_axis_idx: int, want_positive: bool) -> tuple[int, float]:
        best_ax, best_sign, best_mag = 0, 1.0, -1.0
        reset_pose(); bpy.context.view_layer.update()
        p0 = pb[probe_bn].head.copy()
        for ax in (0, 1, 2):
            reset_pose()
            e = [0.0, 0.0, 0.0]
            e[ax] = math.radians(22.0)
            pb[bn].rotation_euler = Euler(tuple(e), "XYZ")
            bpy.context.view_layer.update()
            dp = pb[probe_bn].head[target_axis_idx] - p0[target_axis_idx]
            if abs(dp) > best_mag:
                best_mag = abs(dp)
                best_ax = ax
                best_sign = 1.0 if ((dp > 0) == want_positive) else -1.0
        reset_pose(); bpy.context.view_layer.update()
        return best_ax, best_sign

    # LeftUpperArm: DOWN = -Z (idx 2, False), FWD = +Y (idx 1, True)
    L_DOWN_AX, L_DOWN_S = find_axis_for_delta("LeftUpperArm", "LeftHand", 2, False)
    L_FWD_AX,  L_FWD_S  = find_axis_for_delta("LeftUpperArm", "LeftHand", 1, True)
    R_DOWN_AX, R_DOWN_S = find_axis_for_delta("RightUpperArm", "RightHand", 2, False)
    R_FWD_AX,  R_FWD_S  = find_axis_for_delta("RightUpperArm", "RightHand", 1, True)

    # Forearms: bend forward (+Y) & inward (toward torso: Left -> +X, Right -> -X)
    LF_FWD_AX, LF_FWD_S = find_axis_for_delta("LeftLowerArm", "LeftHand", 1, True)
    RF_FWD_AX, RF_FWD_S = find_axis_for_delta("RightLowerArm", "RightHand", 1, True)
    LF_UP_AX,  LF_UP_S  = find_axis_for_delta("LeftLowerArm", "LeftHand", 2, True)
    RF_UP_AX,  RF_UP_S  = find_axis_for_delta("RightLowerArm", "RightHand", 2, True)

    # Legs: UpperLeg FWD (+Y), OUTWARD spread (L -> -X, R -> +X), AXIAL TWIST, Knee bend BACK (-Y), Foot point (-Z)
    LL_FWD_AX, LL_FWD_S = find_axis_for_delta("LeftUpperLeg", "LeftFoot", 1, True)
    RL_FWD_AX, RL_FWD_S = find_axis_for_delta("RightUpperLeg", "RightFoot", 1, True)
    LL_OUT_AX, LL_OUT_S = find_axis_for_delta("LeftUpperLeg", "LeftFoot", 0, False)
    RL_OUT_AX, RL_OUT_S = find_axis_for_delta("RightUpperLeg", "RightFoot", 0, True)
    LK_BCK_AX, LK_BCK_S = find_axis_for_delta("LeftLowerLeg", "LeftFoot", 1, False)
    RK_BCK_AX, RK_BCK_S = find_axis_for_delta("RightLowerLeg", "RightFoot", 1, False)
    LF_PT_AX,  LF_PT_S  = find_axis_for_delta("LeftFoot", "LeftToes", 2, False)
    RF_PT_AX,  RF_PT_S  = find_axis_for_delta("RightFoot", "RightToes", 2, False)

    # Probe UpperLeg axial twist (twist outward = toes/shin swing toward character's left/right when knee is bent 90 deg!)
    def find_leg_twist_axis(upper_bn: str, lower_bn: str, foot_bn: str, k_ax: int, k_s: float, want_x_pos: bool) -> tuple[int, float]:
        used = {LL_FWD_AX, LL_OUT_AX} if upper_bn.startswith("Left") else {RL_FWD_AX, RL_OUT_AX}
        twist_ax = next((a for a in (0, 1, 2) if a not in used), 1)
        reset_pose()
        e_k = [0.0, 0.0, 0.0]; e_k[k_ax] = math.radians(k_s * 75.0)
        pb[lower_bn].rotation_euler = Euler(tuple(e_k), "XYZ")
        bpy.context.view_layer.update()
        p0 = pb[foot_bn].head.copy()
        e_u = [0.0, 0.0, 0.0]; e_u[twist_ax] = math.radians(25.0)
        pb[upper_bn].rotation_euler = Euler(tuple(e_u), "XYZ")
        bpy.context.view_layer.update()
        dx = pb[foot_bn].head[0] - p0[0]
        reset_pose(); bpy.context.view_layer.update()
        return twist_ax, (1.0 if ((dx > 0) == want_x_pos) else -1.0)

    # Twist so shin swings toward character's Right (+X = viewer's left) when knee is bent back!
    LL_SWING_R_AX, LL_SWING_R_S = find_leg_twist_axis("LeftUpperLeg", "LeftLowerLeg", "LeftFoot", LK_BCK_AX, LK_BCK_S, True)
    RL_SWING_R_AX, RL_SWING_R_S = find_leg_twist_axis("RightUpperLeg", "RightLowerLeg", "RightFoot", RK_BCK_AX, RK_BCK_S, True)

    # Hips / Spine / Head: bow forward (+Y), tilt right (+X), yaw right (LeftUpperArm moves +Y)
    HP_YAW_AX, HP_YAW_S = find_axis_for_delta("Hips", "LeftUpperArm", 1, True)
    HP_TILT_AX, HP_TILT_S = find_axis_for_delta("Hips", "Head", 0, True)
    HP_FWD_AX, HP_FWD_S = find_axis_for_delta("Hips", "Head", 1, True)
    SP_FWD_AX, SP_FWD_S = find_axis_for_delta("Spine", "Head", 1, True)
    SP_TILT_AX, SP_TILT_S = find_axis_for_delta("Spine", "Head", 0, True)
    SP_YAW_AX, SP_YAW_S = find_axis_for_delta("Spine", "LeftUpperArm", 1, True)
    HD_FWD_AX, HD_FWD_S = find_axis_for_delta("Head", "LeftEye", 2, False)  # nod down -> eye drops -Z
    HD_YAW_AX, HD_YAW_S = find_axis_for_delta("Head", "LeftEye", 1, True)   # turn right -> left eye moves +Y
    HD_TILT_AX, HD_TILT_S = find_axis_for_delta("Head", "LeftEye", 2, True) # tilt right -> left eye rises +Z!

    # Fingers: curl downward (-Z)
    FING_L_AX, FING_L_S = find_axis_for_delta("LeftIndexProximal", "LeftIndexDistal", 2, False)
    FING_R_AX, FING_R_S = find_axis_for_delta("RightIndexProximal", "RightIndexDistal", 2, False)

    print(
        f"[CALIB] L_arm(down=ax{L_DOWN_AX}:{L_DOWN_S:+.0f}, fwd=ax{L_FWD_AX}:{L_FWD_S:+.0f}) "
        f"R_arm(down=ax{R_DOWN_AX}:{R_DOWN_S:+.0f}, fwd=ax{R_FWD_AX}:{R_FWD_S:+.0f}) "
        f"Leg(fwd=ax{LL_FWD_AX}:{LL_FWD_S:+.0f}, knee=ax{LK_BCK_AX}:{LK_BCK_S:+.0f})"
    )

    def _add_ax(bn: str, ax: int, deg: float) -> None:
        if bn not in pb:
            return
        e = list(pb[bn].rotation_euler)
        e[ax] += math.radians(deg)
        pb[bn].rotation_euler = Euler(tuple(e), "XYZ")

    # VRoid base pose is T-pose (arms horizontal 90° out), so down=64° rests hands softly beside skirt!
    def arm_L(fwd: float, down_from_tpose: float) -> None:
        _add_ax("LeftUpperArm", L_DOWN_AX, L_DOWN_S * down_from_tpose)
        _add_ax("LeftUpperArm", L_FWD_AX,  L_FWD_S  * fwd)

    def arm_R(fwd: float, down_from_tpose: float) -> None:
        _add_ax("RightUpperArm", R_DOWN_AX, R_DOWN_S * down_from_tpose)
        _add_ax("RightUpperArm", R_FWD_AX,  R_FWD_S  * fwd)

    def fore_L(bend_fwd: float, up: float = 0.0) -> None:
        _add_ax("LeftLowerArm", LF_FWD_AX, LF_FWD_S * bend_fwd)
        if abs(up) > 0.01:
            _add_ax("LeftLowerArm", LF_UP_AX, LF_UP_S * up)

    def fore_R(bend_fwd: float, up: float = 0.0) -> None:
        _add_ax("RightLowerArm", RF_FWD_AX, RF_FWD_S * bend_fwd)
        if abs(up) > 0.01:
            _add_ax("RightLowerArm", RF_UP_AX, RF_UP_S * up)

    _AX_CHARS = ("X", "Y", "Z")

    def leg_L(fwd: float, knee_bend: float = 0.0) -> None:
        _add_ax("LeftUpperLeg", LL_FWD_AX, LL_FWD_S * fwd)
        _add_ax("LeftLowerLeg", LK_BCK_AX, LK_BCK_S * knee_bend)

    def leg_R(fwd: float, knee_bend: float = 0.0) -> None:
        _add_ax("RightUpperLeg", RL_FWD_AX, RL_FWD_S * fwd)
        _add_ax("RightLowerLeg", RK_BCK_AX, RK_BCK_S * knee_bend)

    def leg_floor_L(fwd: float, spread_out: float, swing_out: float, knee_bend: float, foot_point: float = 36.0) -> None:
        if "LeftUpperLeg" in pb:
            m = (
                Matrix.Rotation(math.radians(LL_OUT_S * spread_out), 3, _AX_CHARS[LL_OUT_AX])
                @ Matrix.Rotation(math.radians(LL_FWD_S * fwd), 3, _AX_CHARS[LL_FWD_AX])
                @ Matrix.Rotation(math.radians(-LL_SWING_R_S * swing_out), 3, _AX_CHARS[LL_SWING_R_AX])
            )
            pb["LeftUpperLeg"].rotation_euler = m.to_euler("XYZ")
        _add_ax("LeftLowerLeg", LK_BCK_AX, LK_BCK_S * knee_bend)
        if abs(foot_point) > 0.01:
            _add_ax("LeftFoot", LF_PT_AX, LF_PT_S * foot_point)

    def leg_floor_R(fwd: float, spread_out: float, swing_out: float, knee_bend: float, foot_point: float = 36.0) -> None:
        if "RightUpperLeg" in pb:
            m = (
                Matrix.Rotation(math.radians(RL_OUT_S * spread_out), 3, _AX_CHARS[RL_OUT_AX])
                @ Matrix.Rotation(math.radians(RL_FWD_S * fwd), 3, _AX_CHARS[RL_FWD_AX])
                @ Matrix.Rotation(math.radians(RL_SWING_R_S * swing_out), 3, _AX_CHARS[RL_SWING_R_AX])
            )
            pb["RightUpperLeg"].rotation_euler = m.to_euler("XYZ")
        _add_ax("RightLowerLeg", RK_BCK_AX, RK_BCK_S * knee_bend)
        if abs(foot_point) > 0.01:
            _add_ax("RightFoot", RF_PT_AX, RF_PT_S * foot_point)

    def spine_pose(fwd: float, tilt: float = 0.0) -> None:
        _add_ax("Spine", SP_FWD_AX, SP_FWD_S * fwd * 0.5)
        _add_ax("Chest", SP_FWD_AX, SP_FWD_S * fwd * 0.5)
        _add_ax("Spine", SP_TILT_AX, SP_TILT_S * tilt * 0.5)
        _add_ax("Chest", SP_TILT_AX, SP_TILT_S * tilt * 0.5)

    def head_pose(nod_down: float, yaw_r: float = 0.0, tilt_r: float = 0.0) -> None:
        _add_ax("Head", HD_FWD_AX,  HD_FWD_S  * nod_down)
        _add_ax("Head", HD_YAW_AX,  HD_YAW_S  * yaw_r)
        _add_ax("Head", HD_TILT_AX, HD_TILT_S * tilt_r)

    def soft_fingers(curl: float = 18.0) -> None:
        for bn in finger_bones:
            if "Thumb" in bn:
                continue
            mult = 1.25 if "Little" in bn else (1.12 if "Ring" in bn else (1.0 if "Middle" in bn else 0.85))
            if bn.startswith("Left"):
                _add_ax(bn, FING_L_AX, FING_L_S * curl * mult)
            else:
                _add_ax(bn, FING_R_AX, FING_R_S * curl * mult)

    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()

    def record_action(name: str, n_frames: int, pose_fn) -> None:
        act = bpy.data.actions.new(name=name)
        arm_obj.animation_data.action = act
        if hasattr(arm_obj.animation_data, "action_slot"):
            slot = act.slots[0] if len(act.slots) > 0 else act.slots.new(id_type="OBJECT", name=arm_obj.name)
            arm_obj.animation_data.action_slot = slot
        for f in range(n_frames + 1):
            t = 2.0 * math.pi * (f / float(n_frames))
            reset_pose()
            soft_fingers(16.0)
            pose_fn(t)
            for bn in all_anim_bones:
                pb[bn].keyframe_insert(data_path="rotation_euler", frame=f + 1)
                if bn == "Hips":
                    pb[bn].keyframe_insert(data_path="location", frame=f + 1)
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 1, act)
        strip.action_frame_start = 1
        strip.action_frame_end = n_frames + 1

    # --- ALL 20 EXPRESSIVE DESKTOP-PET ANIMATIONS (SCALED TO REAL 1.6m VRM METERS!) ---
    def anim_idle(t: float) -> None:
        b, s = math.sin(t), math.sin(t - 0.6)
        set_loc("Hips", s * 0.005, 0.0, b * 0.005)
        spine_pose(b * 2.2, s * 1.8)
        head_pose(-b * 2.0, s * 3.0, s * 2.4)
        arm_L(4.0 + b * 2.0, 62.0)
        arm_R(4.0 - b * 2.0, 62.0)
        fore_L(12.0, 0.0)
        fore_R(12.0, 0.0)

    def anim_walk(t: float) -> None:
        sw, cw = math.sin(t), math.cos(t)
        set_loc("Hips", 0.0, 0.0, abs(sw) * 0.025 - 0.008)
        spine_pose(4.5, -sw * 2.5)
        head_pose(-3.5, sw * 4.0, -sw * 2.0)
        leg_L( sw * 26.0, max(0.0, -cw) * 34.0 + max(0.0, -sw) * 8.0)
        leg_R(-sw * 26.0, max(0.0,  cw) * 34.0 + max(0.0,  sw) * 8.0)
        arm_L(-sw * 24.0, 64.0)
        fore_L(16.0 + max(0.0, -sw) * 14.0)
        arm_R( sw * 24.0, 64.0)
        fore_R(16.0 + max(0.0,  sw) * 14.0)

    def anim_run(t: float) -> None:
        sw, cw = math.sin(t), math.cos(t)
        set_loc("Hips", 0.0, 0.0, abs(sw) * 0.042 - 0.012)
        spine_pose(11.0, -sw * 3.5)
        head_pose(-9.0, sw * 5.0, -sw * 2.5)
        leg_L( sw * 40.0, max(0.0, -cw) * 48.0 + 12.0)
        leg_R(-sw * 40.0, max(0.0,  cw) * 48.0 + 12.0)
        arm_L(-sw * 36.0, 56.0)
        fore_L(46.0)
        arm_R( sw * 36.0, 56.0)
        fore_R(46.0)

    def anim_sit(t: float) -> None:
        # Ngồi bệt dễ thương (anime W-sit / wariza) đặt mông, váy, đùi & giày CHẠM SÁT mặt thanh Taskbar (row 402, diff=0px)!
        sw = math.sin(t)
        b = math.sin(2.0 * t)
        set_hips_world(sw * 0.004, 0.0, -0.675)
        spine_pose(4.0 + b * 2.0, sw * 2.5)
        head_pose(-2.0 - b * 1.5, sw * 5.5, sw * 4.5)
        leg_floor_L(84.0, 6.0, 86.0, 136.0, 36.0)
        leg_floor_R(84.0, 6.0, 86.0, 136.0, 36.0)
        arm_L(30.0 + b * 2.0, 62.0); fore_L(46.0, 0.0)
        arm_R(30.0 - b * 2.0, 62.0); fore_R(46.0, 0.0)

    def anim_sleep(t: float) -> None:
        # Ngồi bệt cuộn người gật gù ngủ say đặt CHẠM SÁT mặt thanh Taskbar (row 402, diff=0px) với nhịp thở đều nhẹ nhàng!
        br = math.sin(t)
        set_hips_world(0.0, 0.0, -0.68)
        spine_pose(20.0 + br * 3.8, 3.0)
        head_pose(22.0 + br * 5.0, 5.0, 12.0 + br * 3.0)
        leg_floor_L(84.0, 6.0, 86.0, 138.0, 38.0)
        leg_floor_R(84.0, 6.0, 86.0, 138.0, 38.0)
        arm_L(40.0, 64.0); fore_L(56.0, 4.0)
        arm_R(40.0, 64.0); fore_R(56.0, 4.0)

    def anim_stretch(t: float) -> None:
        s = (1.0 - math.cos(t)) * 0.5
        set_loc("Hips", 0.0, 0.0, s * 0.022)
        spine_pose(-s * 8.0, math.sin(2.0 * t) * 3.0 * s)
        head_pose(-s * 10.0, 0.0, math.sin(2.0 * t) * 3.5 * s)
        arm_L(12.0 * s, 62.0 - s * 112.0)
        arm_R(12.0 * s, 62.0 - s * 112.0)
        fore_L(8.0); fore_R(8.0)

    def anim_wave(t: float) -> None:
        w, sw = math.sin(2.0 * t), math.sin(t)
        spine_pose(0.0, -sw * 4.0)
        head_pose(-3.0, sw * 4.0, -6.0 + sw * 3.5)
        arm_R(16.0, -32.0)
        fore_R(14.0, 26.0 + w * 24.0)
        arm_L(6.0, 62.0); fore_L(14.0)

    def anim_happy(t: float) -> None:
        b, s = abs(math.sin(t)), math.sin(t)
        set_loc("Hips", 0.0, 0.0, b * 0.070)
        spine_pose(-4.0 * b, s * 4.0)
        head_pose(-5.0 * b, s * 4.0, s * 5.0)
        arm_L(18.0, 12.0 - b * 36.0); fore_L(18.0, 22.0)
        arm_R(18.0, 12.0 - b * 36.0); fore_R(18.0, 22.0)
        leg_L(b * 10.0, b * 22.0)
        leg_R(b * 10.0, b * 22.0)

    def anim_think(t: float) -> None:
        s = math.sin(t)
        spine_pose(3.0, 3.0 + s * 2.0)
        head_pose(4.0, -7.0 + s * 3.0, 11.0 + s * 3.0)
        arm_R(46.0, 52.0); fore_R(56.0, 38.0 + s * 4.0)
        arm_L(6.0, 62.0); fore_L(14.0)

    def anim_sad(t: float) -> None:
        sigh = (1.0 - math.cos(t)) * 0.5
        set_loc("Hips", 0.0, 0.0, -sigh * 0.012)
        spine_pose(9.0 + sigh * 4.0, 0.0)
        head_pose(12.0 + sigh * 5.0, 0.0, math.sin(t) * 2.5)
        arm_L(22.0, 66.0); fore_L(32.0)
        arm_R(22.0, 66.0); fore_R(32.0)

    def anim_surprised(t: float) -> None:
        fl = math.sin(2.0 * t)
        set_loc("Hips", 0.0, 0.0, abs(math.sin(t)) * 0.026)
        spine_pose(-5.0, 0.0)
        head_pose(-5.0, fl * 3.0, fl * 2.5)
        arm_L(30.0, 26.0 + fl * 5.0); fore_L(42.0, 16.0)
        arm_R(30.0, 26.0 - fl * 5.0); fore_R(42.0, 16.0)

    def anim_vibe(t: float) -> None:
        gr, bt = math.sin(t), abs(math.sin(2.0 * t))
        set_loc("Hips", gr * 0.018, 0.0, -bt * 0.022)
        spine_pose(bt * 4.0, -gr * 4.5)
        head_pose(bt * 7.0, gr * 7.0, gr * 9.0)
        arm_L(18.0 + bt * 8.0, 50.0 - gr * 12.0); fore_L(36.0, 10.0)
        arm_R(18.0 + bt * 8.0, 50.0 + gr * 12.0); fore_R(36.0, 10.0)

    def anim_listen(t: float) -> None:
        nod = (1.0 - math.cos(2.0 * t)) * 0.5
        spine_pose(5.0, 2.0)
        head_pose(4.0 + nod * 9.0, math.sin(t) * 3.5, 5.0)
        arm_L(14.0, 62.0); fore_L(24.0)
        arm_R(14.0, 62.0); fore_R(24.0)

    def anim_yawn(t: float) -> None:
        y = (1.0 - math.cos(t)) * 0.5
        spine_pose(-y * 5.0, 0.0)
        head_pose(-y * 9.0, 0.0, y * 4.0)
        arm_R(12.0 + y * 44.0, 60.0 - y * 16.0); fore_R(y * 62.0, y * 36.0)
        arm_L(6.0, 62.0); fore_L(14.0)

    def anim_drag(t: float) -> None:
        k, sw = math.sin(2.0 * t), math.sin(t)
        spine_pose(0.0, sw * 4.5)
        head_pose(-5.0, sw * 5.0, -sw * 5.0)
        leg_L(14.0 + k * 22.0, 16.0 + max(0.0, -k) * 26.0)
        leg_R(14.0 - k * 22.0, 16.0 + max(0.0,  k) * 26.0)
        arm_L(14.0, 18.0 - k * 12.0); fore_L(20.0)
        arm_R(14.0, 18.0 + k * 12.0); fore_R(20.0)

    def anim_fall(t: float) -> None:
        fl = math.sin(2.0 * t)
        spine_pose(-4.0, fl * 2.5)
        head_pose(-7.0, 0.0, fl * 3.5)
        arm_L(10.0, 8.0 - fl * 10.0); fore_L(18.0)
        arm_R(10.0, 8.0 + fl * 10.0); fore_R(18.0)
        leg_L(12.0, 22.0); leg_R(12.0, 22.0)

    def anim_dizzy(t: float) -> None:
        wx, wy = math.sin(t), math.sin(2.0 * t)
        spine_pose(wy * 5.0, wx * 8.0)
        head_pose(wy * 9.0, wx * 10.0, wx * 12.0)
        arm_L(10.0, 44.0 - wx * 12.0); fore_L(20.0)
        arm_R(10.0, 44.0 + wx * 12.0); fore_R(20.0)

    def anim_shy(t: float) -> None:
        w = math.sin(t)
        spine_pose(4.0, w * 4.0)
        head_pose(7.0, -w * 8.0, w * 7.0)
        arm_L(24.0, 62.0); fore_L(38.0)
        arm_R(24.0, 62.0); fore_R(38.0)

    def anim_pout(t: float) -> None:
        h = abs(math.sin(t))
        spine_pose(-2.5 * h, 4.0)
        head_pose(2.0, -12.0, 5.0 + h * 3.5)
        arm_L(14.0, 46.0); fore_L(46.0)
        arm_R(14.0, 46.0); fore_R(46.0)

    def anim_talk(t: float) -> None:
        s1, s2 = math.sin(t), math.sin(2.0 * t)
        spine_pose(s2 * 2.0, s1 * 2.5)
        head_pose(s2 * 4.0, s1 * 5.0, s1 * 4.0)
        arm_L(18.0 + s1 * 8.0, 58.0); fore_L(28.0 + s2 * 8.0)
        arm_R(18.0 - s1 * 8.0, 58.0); fore_R(28.0 - s2 * 8.0)

    # 21. CLIMB — Bám mép cửa sổ leo lên luân phiên tay-chân cực tự nhiên (góc nhìn trước & nghiêng 3/4 đều rõ dáng bám leo)!
    def anim_climb(t: float) -> None:
        s = math.sin(t)
        set_loc("Hips", s * 0.016, 0.0, abs(math.cos(t)) * 0.026)
        spine_pose(9.0, -s * 5.0)
        head_pose(-10.0, s * 4.5, -s * 4.0)
        # Hai tay khép trước thân vươn cao luân phiên bám mép kéo thân lên (không dang ngang T-pose)
        arm_L(66.0 + s * 10.0, -16.0 - s * 34.0); fore_L(56.0 - s * 16.0, 22.0)
        arm_R(66.0 - s * 10.0, -16.0 + s * 34.0); fore_R(56.0 + s * 16.0, 22.0)
        # Chân đối diện co gối cao hơn rõ rệt đạp bước leo lên
        leg_L(34.0 - s * 28.0, 62.0 - s * 28.0)
        leg_R(34.0 + s * 28.0, 62.0 + s * 28.0)
        soft_fingers(38.0)

    # 22. LEDGE_SIT — Ngồi vắt vẻo trên mép trên cửa sổ / icon thư mục, hai chân đung đưa dễ thương!
    def anim_ledge_sit(t: float) -> None:
        sw = math.sin(t)
        s2 = math.sin(2.0 * t)
        set_loc("Hips", 0.0, -0.02, -0.32)
        spine_pose(8.0 + s2 * 1.5, sw * 2.5)
        head_pose(6.0, sw * 7.0, sw * 5.5)
        # Chân thõng xuống đung đưa nhịp nhàng phía trước mép cửa sổ
        leg_L(84.0, 46.0 - sw * 22.0)
        leg_R(84.0, 46.0 + sw * 22.0)
        # Hai tay chống nhẹ bên hông tựa mép cửa sổ
        arm_L(-8.0, 56.0); fore_L(16.0)
        arm_R(-8.0, 56.0); fore_R(16.0)

    # 23. HUG_CURSOR — Ôm chặt lấy con trỏ chuột, hai chân đá nhẹ vui vẻ phía sau!
    def anim_hug_cursor(t: float) -> None:
        sw = math.sin(t)
        k = math.sin(2.0 * t)
        set_loc("Hips", sw * 0.010, 0.0, math.cos(t) * 0.014)
        spine_pose(11.0, sw * 4.5)
        head_pose(3.0, -sw * 5.0, 8.0 + sw * 4.0)
        # Hai tay vòng ra trước ôm khít con trỏ chuột
        arm_L(64.0, 34.0 + sw * 4.0); fore_L(68.0, 18.0)
        arm_R(64.0, 34.0 - sw * 4.0); fore_R(68.0, 18.0)
        # Hai chân co nhẹ đá vui phía sau kiểu bay bám lơ lửng
        leg_L(-10.0 + k * 10.0, 56.0 + k * 20.0)
        leg_R(-10.0 - k * 10.0, 56.0 - k * 20.0)
        soft_fingers(38.0)

    # 24. FLY — Bay lượn nhẹ nhàng trên không trung hướng về phía con trỏ chuột trên cao!
    def anim_fly(t: float) -> None:
        sw = math.sin(t)
        cw = math.cos(t)
        set_loc("Hips", 0.0, 0.0, 0.04 + sw * 0.024)
        spine_pose(26.0 + sw * 3.0, cw * 3.5)
        head_pose(-22.0, 0.0, sw * 4.5)
        # Hai tay vươn về phía trước bay tới ôm chuột đầy hào hứng
        arm_L(68.0 + sw * 5.0, 10.0 + cw * 5.0); fore_L(32.0, 16.0)
        arm_R(62.0 - sw * 5.0, 14.0 - cw * 5.0); fore_R(32.0, 16.0)
        # Hai chân duỗi nhẹ & co so le về phía sau chuẩn dáng bay anime
        leg_L(-18.0 + sw * 6.0, 44.0 + sw * 14.0)
        leg_R(-26.0 - sw * 6.0, 62.0 - sw * 14.0)
        soft_fingers(22.0)

    # 25. JUMP — Bật nhảy năng động giữa không trung vươn tay chộp lấy con trỏ chuột!
    def anim_jump(t: float) -> None:
        sw = math.sin(t)
        set_loc("Hips", 0.0, 0.0, 0.05 + sw * 0.018)
        spine_pose(12.0, sw * 3.0)
        head_pose(-16.0, 0.0, sw * 4.0)
        # Hai tay vươn cao về phía trước chộp con trỏ
        arm_L(64.0, -24.0 + sw * 6.0); fore_L(36.0, 18.0)
        arm_R(64.0, -24.0 - sw * 6.0); fore_R(36.0, 18.0)
        # Một đầu gối co cao, chân kia duỗi nhẹ phía sau chuẩn dáng bật nhảy anime
        leg_L(28.0 + sw * 5.0, 68.0)
        leg_R(-14.0 - sw * 5.0, 38.0)
        soft_fingers(26.0)

    specs = [
        ("idle", 48, anim_idle), ("walk", 24, anim_walk), ("run", 18, anim_run),
        ("sit", 48, anim_sit), ("sleep", 60, anim_sleep), ("stretch", 48, anim_stretch),
        ("wave", 32, anim_wave), ("happy", 28, anim_happy), ("think", 48, anim_think),
        ("sad", 48, anim_sad), ("surprised", 28, anim_surprised), ("vibe", 32, anim_vibe),
        ("listen", 40, anim_listen), ("yawn", 48, anim_yawn), ("drag", 24, anim_drag),
        ("fall", 24, anim_fall), ("dizzy", 36, anim_dizzy), ("shy", 44, anim_shy),
        ("pout", 40, anim_pout), ("talk", 32, anim_talk),
        ("climb", 28, anim_climb), ("ledge_sit", 48, anim_ledge_sit), ("hug_cursor", 32, anim_hug_cursor),
        ("fly", 32, anim_fly), ("jump", 24, anim_jump),
    ]
    for name, nf, fn in specs:
        record_action(name, nf, fn)

    # Rest cleanly in `idle` frame 1 pose for verification renders? Keep rest neutral for clean export!
    arm_obj.animation_data.action = None
    reset_pose()
    bpy.ops.object.mode_set(mode="OBJECT")


# ==============================================================================
# PART 5: CLEAN ALPHA SETTINGS + ANIME EEVEE VERIFICATION RENDERS
# ==============================================================================

def ensure_clean_gltf_materials() -> None:
    """Ensure every material has clean Principled BSDF alpha (eyelash/eyeline/brow/iris/hair) for glTF & Godot!"""
    for mat in bpy.data.materials:
        if not mat.use_nodes or mat.node_tree is None:
            continue
        mname = mat.name
        is_alpha_face = any(k in mname for k in ("Eyeline", "Eyelash", "Brow", "EyeIris", "EyeHighlight", "EyeExtra"))
        is_hair = ("Hair" in mname)
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        tex = next((n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE"), None)
        if bsdf is None:
            continue
        bsdf.inputs["Roughness"].default_value = 0.78 if not is_hair else 0.58
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.08 if not is_hair else 0.14
        if tex is not None and is_alpha_face:
            if not bsdf.inputs["Alpha"].is_linked:
                mat.node_tree.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
            if hasattr(mat, "blend_method"):
                mat.blend_method = "BLEND" if "EyeHighlight" in mname else "CLIP"
        elif is_hair and hasattr(mat, "blend_method"):
            mat.blend_method = "OPAQUE"


def convert_to_eevee_anime_cel_for_preview() -> None:
    """Upgrade scene materials in-place AFTER .glb export for bright, clean Japanese anime EEVEE renders!"""
    for mat in bpy.data.materials:
        if not mat.use_nodes or mat.node_tree is None:
            continue
        nt = mat.node_tree
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        out = next((n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"), None)
        if bsdf is None or out is None:
            continue
        tex = next((n for n in nt.nodes if n.type == "TEX_IMAGE"), None)
        mname = mat.name
        is_unlit = any(k in mname for k in ("EyeIris", "EyeWhite", "EyeHighlight", "Eyeline", "Eyelash", "Brow", "FaceMouth", "EyeExtra"))
        has_alpha = any(k in mname for k in ("Eyeline", "Eyelash", "Brow", "EyeIris", "EyeHighlight", "EyeExtra"))

        # Shadow tint palette matching Lumia 2D
        sh = (0.87, 0.84, 0.88, 1.0)
        if "Face_00_SKIN" in mname or "Body_00_SKIN" in mname:
            sh = (0.95, 0.85, 0.83, 1.0)
        elif "Hair" in mname:
            sh = (0.85, 0.86, 0.94, 1.0)

        base_sock = tex.outputs["Color"] if tex is not None else None
        base_col = tuple(bsdf.inputs["Base Color"].default_value)

        if is_unlit:
            em = nt.nodes.new("ShaderNodeEmission")
            em.inputs["Strength"].default_value = 1.0
            if base_sock:
                nt.links.new(base_sock, em.inputs["Color"])
            else:
                em.inputs["Color"].default_value = base_col
            if has_alpha and tex is not None:
                tr = nt.nodes.new("ShaderNodeBsdfTransparent")
                mx = nt.nodes.new("ShaderNodeMixShader")
                nt.links.new(tex.outputs["Alpha"], mx.inputs["Fac"])
                nt.links.new(tr.outputs["BSDF"], mx.inputs[1])
                nt.links.new(em.outputs["Emission"], mx.inputs[2])
                nt.links.new(mx.outputs["Shader"], out.inputs["Surface"])
            else:
                nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
        else:
            diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
            diff.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
            s2rgb = nt.nodes.new("ShaderNodeShaderToRGB")
            ramp = nt.nodes.new("ShaderNodeValToRGB")
            ramp.color_ramp.elements[0].position = 0.24
            ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
            ramp.color_ramp.elements[1].position = 0.38
            ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)

            mul_sh = nt.nodes.new("ShaderNodeMix")
            mul_sh.data_type = "RGBA"
            mul_sh.blend_type = "MULTIPLY"
            mul_sh.inputs["Factor"].default_value = 1.0
            mul_sh.inputs[7].default_value = sh
            if base_sock:
                nt.links.new(base_sock, mul_sh.inputs[6])
            else:
                mul_sh.inputs[6].default_value = base_col

            mix_cel = nt.nodes.new("ShaderNodeMix")
            mix_cel.data_type = "RGBA"
            nt.links.new(diff.outputs["BSDF"], s2rgb.inputs["Shader"])
            nt.links.new(s2rgb.outputs["Color"], ramp.inputs["Fac"])
            nt.links.new(ramp.outputs["Color"], mix_cel.inputs["Factor"])
            nt.links.new(mul_sh.outputs[2], mix_cel.inputs[6])
            if base_sock:
                nt.links.new(base_sock, mix_cel.inputs[7])
            else:
                mix_cel.inputs[7].default_value = base_col

            em = nt.nodes.new("ShaderNodeEmission")
            em.inputs["Strength"].default_value = 1.0
            nt.links.new(mix_cel.outputs[2], em.inputs["Color"])
            nt.links.new(em.outputs["Emission"], out.inputs["Surface"])


def render_hybrid_qa_sheets(arm_obj: bpy.types.Object, head_obj: bpy.types.Object, outfit_objs: dict[str, bpy.types.Object]) -> None:
    """Render (1) 3-outfit turntable (front, 3/4, side, back) and (2) 8-expression close-up sheet in idle pose!"""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.render.image_settings.file_format = "PNG"

    world = bpy.data.worlds.new("QAWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.14, 0.15, 0.19, 1.0)
        bg.inputs[1].default_value = 1.0

    # Key sun light pointing toward character front (-Y -> +Y)
    ldata = bpy.data.lights.new("KeySun", type="SUN")
    ldata.energy = 2.6
    lobj = bpy.data.objects.new("KeySun", ldata)
    bpy.context.collection.objects.link(lobj)
    lobj.rotation_euler = Euler((math.radians(52.0), math.radians(-18.0), math.radians(22.0)), "XYZ")

    cdata = bpy.data.cameras.new("QACam")
    cdata.lens = 58.0
    cobj = bpy.data.objects.new("QACam", cdata)
    bpy.context.collection.objects.link(cobj)
    scene.camera = cobj

    def aim_cam(loc: Vector, target: Vector) -> None:
        cobj.location = loc
        direction = (target - loc).normalized()
        cobj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    # Pose character in friendly relaxed `idle` (frame 1 of idle action!) so arms rest naturally at sides!
    idle_act = bpy.data.actions.get("idle")
    if idle_act is not None:
        arm_obj.animation_data.action = idle_act
        if hasattr(arm_obj.animation_data, "action_slot") and len(idle_act.slots) > 0:
            arm_obj.animation_data.action_slot = idle_act.slots[0]
        scene.frame_set(1)
        bpy.context.view_layer.update()

    # --- SHEET 1: 3 OUTFITS x 4 ANGLES TURNTABLE (Casual, Pajama, Winter) ---
    scene.render.resolution_x = 380
    scene.render.resolution_y = 520
    angles = [("Front", 0.0), ("3q", -38.0), ("Side", -86.0), ("Back", 180.0)]
    for oname in ("casual", "pajama", "winter"):
        for k, o in outfit_objs.items():
            o.hide_render = (k != oname)
            o.hide_viewport = (k != oname)
        for alabel, yaw_deg in angles:
            arm_obj.rotation_euler = Euler((0.0, 0.0, math.pi + math.radians(yaw_deg)), "XYZ")
            aim_cam(Vector((0.0, -3.55, 0.90)), Vector((0.0, 0.0, 0.86)))
            p = RENDER_DIR / f"_tmp_tt_{oname}_{alabel}.png"
            scene.render.filepath = str(p)
            bpy.ops.render.render(write_still=True)

    # --- SHEET 2: 8 CLOSE-UP FACIAL EXPRESSIONS (ZERO-CLIPPING VRM BLENDSHAPES!) ---
    for k, o in outfit_objs.items():
        o.hide_render = (k != "casual")
        o.hide_viewport = (k != "casual")
    arm_obj.rotation_euler = Euler((0.0, 0.0, math.pi), "XYZ")
    scene.render.resolution_x = 340
    scene.render.resolution_y = 340
    aim_cam(Vector((0.0, -1.05, 1.44)), Vector((0.0, 0.0, 1.42)))

    exprs = [
        ("neutral",   {}),
        ("blink",     {"blink": 1.0}),
        ("happy",     {"happy": 1.0}),
        ("sad",       {"sad": 1.0}),
        ("surprised", {"surprised": 1.0}),
        ("think",     {"think": 1.0}),
        ("shy",       {"shy": 1.0}),
        ("mouth_aa",  {"mouth_aa": 0.9}),
    ]
    kb = head_obj.data.shape_keys.key_blocks
    for elabel, weights in exprs:
        for k in kb:
            if k.name != "Basis":
                k.value = 0.0
        for wn, wv in weights.items():
            if wn in kb:
                kb[wn].value = wv
        p = RENDER_DIR / f"_tmp_ex_{elabel}.png"
        scene.render.filepath = str(p)
        bpy.ops.render.render(write_still=True)
    print("[QA] Rendered all turntable & expression tiles cleanly!")


def stitch_qa_sheets() -> None:
    """Stitch Blender EEVEE QA tiles into clean labeled contact sheets using system Pillow."""
    angles = [("Front", "Front"), ("3/4", "3q"), ("Side", "Side"), ("Back", "Back")]
    rows_imgs = []
    for oname in ("casual", "pajama", "winter"):
        row_im = Image.new("RGB", (380 * 4, 520))
        for i, (disp, tag) in enumerate(angles):
            p = RENDER_DIR / f"_tmp_tt_{oname}_{tag}.png"
            im = Image.open(p).convert("RGB")
            d = ImageDraw.Draw(im)
            d.rectangle((0, 0, 175, 28), fill=(18, 20, 28))
            d.text((8, 6), f"{oname.upper()} | {disp}", fill=(240, 244, 255))
            row_im.paste(im, (i * 380, 0))
            p.unlink(missing_ok=True)
        rows_imgs.append(row_im)
    tt_full = Image.new("RGB", (380 * 4, 520 * 3))
    for i, r in enumerate(rows_imgs):
        tt_full.paste(r, (0, i * 520))
    tt_path = RENDER_DIR / "lumia_hybrid_turntable.png"
    tt_full.save(tt_path)
    print(f"[QA] Stitched turntable -> {tt_path}")

    exprs = ["neutral", "blink", "happy", "sad", "surprised", "think", "shy", "mouth_aa"]
    ex_sheet = Image.new("RGB", (340 * 4, 340 * 2))
    for i, elabel in enumerate(exprs):
        p = RENDER_DIR / f"_tmp_ex_{elabel}.png"
        im = Image.open(p).convert("RGB")
        d = ImageDraw.Draw(im)
        d.rectangle((0, 0, 130, 26), fill=(18, 20, 28))
        d.text((8, 5), elabel.upper(), fill=(240, 244, 255))
        ex_sheet.paste(im, ((i % 4) * 340, (i // 4) * 340))
        p.unlink(missing_ok=True)
    ex_path = RENDER_DIR / "lumia_hybrid_expressions.png"
    ex_sheet.save(ex_path)
    print(f"[QA] Stitched expressions -> {ex_path}")


# ==============================================================================
# MAIN PIPELINE
# ==============================================================================

def main() -> None:
    print("=== Lumia Hybrid 3D Assembler (VRoid 0.14.0 VRM + Blender 5.2) ===")
    tex_paths = {
        "pajama_top": HYBRID_TEX_DIR / "tex_pajama_smooth_top.png",
        "winter_cardigan": HYBRID_TEX_DIR / "tex_winter_cardigan_clean.png",
        "winter_scarf": HYBRID_TEX_DIR / "tex_winter_tartan_scarf.png",
        "bunny_face": HYBRID_TEX_DIR / "tex_bunny_face.png",
    }

    # 1. Start clean & import Master Base (`Lumia_Winter.vrm`)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(VRM_WINTER))

    master_arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    master_arm.name = "Lumia_Armature"
    face_obj = bpy.data.objects["Face"]
    face_obj.name = "Body_Head"
    hair_obj = bpy.data.objects["Hair001"]
    hair_obj.name = "Hair_Lumia"
    winter_body_raw = bpy.data.objects["Body"]
    winter_body_raw.name = "_Winter_Body_Raw"

    # Remove dummy empties & icosphere from VRM import
    for o in list(bpy.data.objects):
        if o not in (master_arm, face_obj, hair_obj, winter_body_raw):
            bpy.data.objects.remove(o, do_unlink=True)

    # Prune fully transparent VRoid polygons from Winter cardigan/skirt/boots
    n_pruned_w = prune_transparent_faces(winter_body_raw, mat_indices={1, 2, 3})
    print(f"[WINTER] Pruned {n_pruned_w} invisible VRoid polygons")
    # Swap Winter cardigan texture to clean version (pockets moved cleanly to FRONT panels, smooth back!)
    for mat in winter_body_raw.data.materials:
        if mat is not None and "F00_008_01_Tops" in mat.name and mat.use_nodes:
            for n in mat.node_tree.nodes:
                if n.type == "TEX_IMAGE":
                    cimg = bpy.data.images.load(str(tex_paths["winter_cardigan"]), check_existing=True)
                    cimg.pack()
                    n.image = cimg

    # Clone REAL 3D Flared Pleated Skirt (`F00_001_01_Bottoms`) cleanly BEFORE assembling Winter so Casual gets it too!
    casual_skirt_obj = extract_submesh_by_material_substr(winter_body_raw, "_Casual_PleatedSkirt", ["F00_001_01_Bottoms"])
    # Inflate Casual pleated skirt +3mm outward radially so skin NEVER pokes through during walk/sit/happy!
    for v in casual_skirt_obj.data.vertices:
        v.co.x *= 1.022
        v.co.y *= 1.028
    casual_skirt_obj.data.update()

    # Build 3D Winter Hero Props (Chunky Tartan Scarf + SpringBone Tail + Fluffy Shearling Boot Cuffs!)
    mat_scarf = make_pbr_mat("Mat_WinterScarf", tex_path=tex_paths["winter_scarf"], roughness=0.82)
    mat_fur = make_pbr_mat("Mat_WinterFur", color=(0.95, 0.89, 0.79), roughness=0.90)
    scarf_3d = build_3d_winter_scarf(master_arm, mat_scarf)
    fur_3d = build_3d_winter_boot_fur_cuffs(master_arm, mat_fur)
    outfit_winter = join_objects([winter_body_raw, scarf_3d, fur_3d], "Outfit_Winter", master_arm)

    # 2. Import Donor #2 (`Lumia_Casual.vrm` -> Socks Body + Smooth Pocketless Sweater + Mary Janes!)
    before_objs = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(VRM_CASUAL))
    new_objs = [o for o in bpy.data.objects if o not in before_objs]
    casual_body_raw = next(o for o in new_objs if o.type == "MESH" and "Body" in o.name)

    # Extract Casual Socks Body (deleting hidden pelvis/hip skin inside pleated skirt z in [0.76..1.00]!) + Dark Brown Mary Janes
    casual_skin_shoes = extract_submesh_by_material_substr(
        casual_body_raw,
        "_Casual_SkinShoes",
        ["Body_00_SKIN", "Shoes_01_CLOTH"],
        extra_filter_fn=lambda f, uv: not (
            "Body_00_SKIN" in casual_body_raw.data.materials[f.material_index].name
            and 0.775 < f.calc_center_median().z < 1.015
            and abs(f.calc_center_median().x) < 0.19
        ),
    )
    prune_transparent_faces(casual_body_raw, mat_indices={1})
    casual_sweater_only = extract_submesh_by_material_substr(
        casual_body_raw,
        "_Casual_Sweater",
        ["F00_002_01_Tops"],
        # Keep ONLY upper bodice & sleeves (`uv_y >= 0.483` in bottom-up Blender UV -> excludes lower dress skirt!)
        extra_filter_fn=lambda f, uv: (sum(lp[uv].uv.y for lp in f.loops) / len(f.loops)) >= 0.483,
    )
    # Gently slim outer bell cuffs (|x| > 0.32) for cozy fitted sweater/pajama sleeves & drape hem OVER pleated skirt!
    for v in casual_sweater_only.data.vertices:
        if abs(v.co.x) > 0.32:
            ts = max(0.0, min(1.0, (abs(v.co.x) - 0.32) / 0.19))
            v.co.y = 0.004 + (v.co.y - 0.004) * (1.0 - 0.22 * ts)
            v.co.z = 1.222 + (v.co.z - 1.222) * (1.0 - 0.22 * ts)
        if v.co.z < 1.095 and abs(v.co.x) < 0.175:
            t = max(0.0, min(1.0, (1.095 - v.co.z) / 0.125))
            v.co.z -= 0.052 * t
            v.co.x *= (1.0 + 0.105 * t)
            v.co.y *= (1.0 + 0.135 * t)
    casual_sweater_only.data.update()

    # Clone smooth pocketless top for Pajama, extend hem cleanly down over the pajama shorts waistband (ZERO midriff gap!)
    pajama_shirt_smooth = casual_sweater_only.copy()
    pajama_shirt_smooth.data = casual_sweater_only.data.copy()
    pajama_shirt_smooth.name = "_Pajama_SmoothShirt"
    bpy.context.collection.objects.link(pajama_shirt_smooth)
    for v in pajama_shirt_smooth.data.vertices:
        if v.co.z < 1.135 and abs(v.co.x) < 0.185:
            t = max(0.0, min(1.0, (1.135 - v.co.z) / 0.165))
            v.co.z -= 0.095 * (t ** 1.1)
            v.co.x *= (1.0 + 0.095 * t)
            v.co.y *= (1.0 + 0.105 * t)
    pajama_shirt_smooth.data.update()
    mat_paj_top = make_pbr_mat("Mat_PajamaTop_Smooth", tex_path=tex_paths["pajama_top"], roughness=0.76, alpha_clip=True)
    pajama_shirt_smooth.data.materials.clear()
    pajama_shirt_smooth.data.materials.append(mat_paj_top)
    prune_transparent_faces(pajama_shirt_smooth)

    # Remove all temporary Casual donor objects
    for o in new_objs:
        if o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)

    outfit_casual = join_objects([casual_skin_shoes, casual_sweater_only, casual_skirt_obj], "Outfit_Casual", master_arm)

    # 3. Import Donor #3 (`Lumia_Pajama.vrm` -> Bare Legs Body + Flared White-Piped Pajama Shorts!)
    before_objs = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(VRM_PAJAMA))
    new_objs = [o for o in bpy.data.objects if o not in before_objs]
    pajama_body_raw = next(o for o in new_objs if o.type == "MESH" and "Body" in o.name)

    # Delete hidden upper-back/torso/upper-arm skin polygons under the smooth pajama shirt (keep lower waist z <= 0.945 intact!)
    pajama_skin_shorts = extract_submesh_by_material_substr(
        pajama_body_raw,
        "_Pajama_SkinShorts",
        ["Body_00_SKIN", "Bottoms_01_CLOTH"],
        extra_filter_fn=lambda f, uv: not (
            "Body_00_SKIN" in pajama_body_raw.data.materials[f.material_index].name
            and (
                (0.955 < f.calc_center_median().z < 1.245 and abs(f.calc_center_median().x) < 0.44 and not (f.calc_center_median().y > 0.045 and f.calc_center_median().z > 1.155 and abs(f.calc_center_median().x) < 0.085))
            )
        ),
    )
    prune_transparent_faces(pajama_skin_shorts)
    for o in new_objs:
        if o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)

    # Build 3D Plush Bunny Slippers with tall upright 3D pink-lined bunny ears & cute faces!
    mat_b_plush = make_pbr_mat("Mat_BunnyPlush", color=(0.985, 0.953, 0.914), roughness=0.88)
    mat_b_face  = make_pbr_mat("Mat_BunnyFace",  tex_path=tex_paths["bunny_face"], roughness=0.84)
    mat_b_earin = make_pbr_mat("Mat_BunnyEarIn", color=(0.985, 0.720, 0.745), roughness=0.84)
    mat_b_sole  = make_pbr_mat("Mat_BunnySole",  color=(0.760, 0.610, 0.500), roughness=0.82)
    bunny_3d = build_3d_pajama_bunny_slippers(master_arm, mat_b_plush, mat_b_face, mat_b_earin, mat_b_sole)
    outfit_pajama = join_objects([pajama_skin_shorts, pajama_shirt_smooth, bunny_3d], "Outfit_Pajama", master_arm)

    # 4. Upgrade Facial BlendShapes, Rename Bones to Standard Humanoid + Clean SpringBones!
    setup_lumia_face_shape_keys(face_obj)
    spring_chains = rename_bones_to_humanoid_and_clean_springs(master_arm)
    ensure_clean_gltf_materials()

    # 5. Generate All 20 Auto-Calibrated Looping Desktop-Pet Animations!
    build_20_calibrated_animations(master_arm)

    # 6. CRITICAL: Switch Armature rotation_mode from glTF 'QUATERNION' to 'XYZ' so 180° Z rotation takes effect!
    master_arm.rotation_mode = "XYZ"
    master_arm.rotation_euler = Euler((0.0, 0.0, math.pi), "XYZ")
    bpy.context.view_layer.update()

    # Print exact summary stats
    outfit_objs = {"casual": outfit_casual, "pajama": outfit_pajama, "winter": outfit_winter}
    total_tris = 0
    for obj in (face_obj, hair_obj, outfit_casual, outfit_pajama, outfit_winter):
        tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
        total_tris += tris
        print(f"  [MESH] {obj.name:16s} verts={len(obj.data.vertices):5d} tris={tris:6d} mats={len(obj.data.materials)}")
    print(f"  [TOTAL] {total_tris} tris across all 3 outfits | Bones={len(master_arm.data.bones)} | ShapeKeys={len(face_obj.data.shape_keys.key_blocks)} | Springs={len(spring_chains)}")

    # Export unified `lumia_3d.glb`!
    for o in outfit_objs.values():
        o.hide_viewport = False
        o.hide_render = False
    bpy.ops.export_scene.gltf(
        filepath=str(OUT_GLB),
        export_format="GLB",
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_animations=True,
        export_nla_strips=True,
        export_def_bones=False,
        export_skins=True,
        export_morph=True,
        export_morph_normal=False,
        export_optimize_animation_size=True,
    )
    print(f"[EXPORT] Unified Lumia Hybrid GLB -> {OUT_GLB} ({OUT_GLB.stat().st_size / 1e6:.2f} MB)")

    # 8. Render EEVEE Anime Cel QA Turntable + 8-Expression Sheet (unless --skip-qa passed)!
    if "--skip-qa" not in sys.argv:
        convert_to_eevee_anime_cel_for_preview()
        render_hybrid_qa_sheets(master_arm, face_obj, outfit_objs)
    print("=== HYBRID ASSEMBLY COMPLETE (25 ANIMATIONS) ===")


if __name__ == "__main__":
    if "--gen-textures" in sys.argv:
        paths = generate_hybrid_textures()
        print("[TEX] Generated hybrid textures:", {k: str(v) for k, v in paths.items()})
    elif "--stitch-qa" in sys.argv:
        stitch_qa_sheets()
    else:
        main()
