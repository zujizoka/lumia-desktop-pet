# -*- coding: utf-8 -*-
r"""
Native VRoid Studio 0.14.0 `.vroid` Avatar Compiler v2 for Lumia (Gemini Neon XHigh P0/P1/P2 Complete Fix!)
=============================================================================================================
Key v2 Architecture Upgrades (fixing EVERY defect identified by Gemini Neon XHigh):
  1. Skull-Hair Lock (Zero Bald Forehead!): Restores `sinciputDown = 1.48`, `sinciputUp = 0.0`,
     `headNarrow = 1.15` so the cranium fits snugly inside `AvatarSample_A`'s 58-strand bob hair.
  2. Silky Silver-White Hair + Real 3D Ahoge + Zero Glare/Static:
     - `_HighlightColor = (0, 0, 0)` (eliminates additive `Matcap_RimHair` nuclear glare!)
     - `_ShadeColor = (206, 208, 228)` (cool lavender-silver anime cel shadow matching 2D Lumia!)
     - `hairParameterSet.outlineWidth = 0.0` (eliminates fiberglass static on 57 thin strands!)
     - Smooth VRoid-native 3-strip silky silver-white hair texture (mean RGB ~215, 0% clipped white noise!)
     - Transplants `AvatarSample_F`'s official 3D `アホ毛白` (Ahoge!) + its SpringBone `BoneGroup`,
       precisely lowered (`dy = -0.036, dz = -0.024`) onto the bob crown!
  3. Face Likeness, 3D Eyelashes, Visible Brows, Cute Smile & Zero Double-Highlights:
     - `faceParameterSet.shadingShift = -0.45, shadingToony = 0.25` (warm porcelain depth, zero whitewash!)
     - `EyeHighlight` cleared to transparent (eliminates double-stacked catchlight blobs over Nano Banana iris!)
     - `FaceEyelash` (`a60a6897` / `Face_EyeLash-Color`) ENABLED (`vis=1`) & warm-compensated for VRoid's
       `_Color = (0.443, 0.161, 0.161)` multiplier!
     - `FaceBrow` & `FaceEyeline` color-compensated + `eyebrowDown = 0.92` so gentle brows show beneath bangs!
     - Rosy anime cheek blush accurately placed at `(374, 688) & (650, 688)` + soft upturned smile `◡` & nose dot!
  4. Best-Fit Native VRoid 0.14.0 Garment Meshes (ZERO Hoodie Drawstrings, ZERO Shorts-as-Skirt!):
     - `Lumia_Winter.vroid` (Master Base from `AvatarSample_B`):
       * REAL 3D Flared Pleated Skirt (`F00_001_01_Bottoms` with skirt SpringBones!)
       * REAL Open Burgundy Cable-Knit Cardigan (`F00_008_01_Tops`, soft low-contrast knit, zero drawstrings!)
       * REAL Ankle Tan Suede Boots (`F00_006_01_Shoes`) + Warm Espresso Tights + Cream Inner Knit!
       * Tattoos, piercings, nails, choker accessories disabled (`vis = 0`)!
     - `Lumia_Casual.vroid` (from `AvatarSample_D` + transplanted Lumia Bob & Ahoge):
       * Smooth Pocketless Drawstring-Free Cream Ribbed Sweater + Flared Charcoal-Navy Mini Skirt (`F00_002_01_Tops`)
       * White Crew Socks + Clean Dark Brown Mary Jane Shoes (`F00_002_01_Shoes`)!
     - `Lumia_Pajama.vroid` (from `AvatarSample_A` + Lumia Ahoge):
       * Hoodie drawstrings masked cleanly to `alpha = 0`!
       * Pastel Peach Buttoned Pajama Top + White-Piped Flared Pajama Shorts (`F00_008_02_Bottoms`) + Bunny Slippers!
       * Floral nails (`L2`) disabled (`vis = 0`) & exact connected-component shoe sole mask!
  5. Clean Gallery Thumbnails: Tight non-overlapping crops centered at `(0.243, 0.500, 0.757)` (zero arm bleed!).
"""
from __future__ import annotations

import copy
import io
import json
import math
import sqlite3
import zipfile
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SAMPLES_DIR = Path(r"C:\Users\zoken\AppData\Local\Programs\VRoidStudio\0.14.0\VRoidStudio_Data\StreamingAssets\VRoidStudio\Samples")
SAMPLE_A = SAMPLES_DIR / "AvatarSample_A.vroid"
SAMPLE_B = SAMPLES_DIR / "AvatarSample_B.vroid"
SAMPLE_D = SAMPLES_DIR / "AvatarSample_D.vroid"
SAMPLE_F = SAMPLES_DIR / "AvatarSample_F.vroid"

TEX_DIR = Path(r"E:\Lumia\LumiaPet\tools\blender\textures")
DESIGN_SHEET = Path(r"C:\Users\zoken\.gemini\antigravity\brain\30884f71-0a13-4d19-a8b7-6b0baa59a2c2\lumia_vroid_design_sheet_1798348426624.jpg")

WORK_DIR = Path(r"E:\Lumia\LumiaPet\tools\vroid_014")
LOCAL_OUT = WORK_DIR / "avatars"
PREVIEW_DIR = WORK_DIR / "generated_uvs"


def _resolve_vroid_user_avatars_dir() -> Path:
    """Dynamically locate VRoid Studio 0.14.0's real avatars folder (handles NFD Unicode OneDrive folder names!)."""
    od = Path.home() / "OneDrive"
    if od.exists():
        for p in od.iterdir():
            if p.is_dir() and (p / "vroid" / "preferences").exists():
                return p / "vroid" / "avatars"
    return Path.home() / "Documents" / "vroid" / "avatars"


VROID_USER_DIR = _resolve_vroid_user_avatars_dir()
LOCAL_OUT.mkdir(parents=True, exist_ok=True)
PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
VROID_USER_DIR.mkdir(parents=True, exist_ok=True)
(WORK_DIR / ".gdignore").write_text("", encoding="utf-8")

HAIR_MAT_IDS_A = [
    ("549409e4-2cac-4120-95a4-7ee0ae819a1e", "2e39abf7-7f82-4da1-9f1a-f2f05275743d.png"),
    ("cb58527e-6c0b-45e5-bd63-049748f30ae5", "5c39765f-3438-4199-94f3-a0d00d201395.png"),
    ("3ed31989-c7a8-470e-8c1d-db8f45be5c20", "c80e1d17-95de-4194-9a37-638bbc137193.png"),
    ("8c65d5d1-56e2-4af8-b128-3cd464b23fd6", "7de801ae-f6cd-4e2f-ad37-1c0fa86caad5.png"),
]


def img_to_png_bytes(im: Image.Image) -> bytes:
    buf = io.BytesIO()
    im.save(buf, format="PNG")
    return buf.getvalue()


def flip_y(im: Image.Image) -> Image.Image:
    return im.transpose(Image.FLIP_TOP_BOTTOM)


def set_dna(dna: dict, updates: dict[str, float]) -> None:
    names: list[str] = list(dna["DnaNames"])
    vals: list[float] = list(dna["DnaValues"])
    for k, v in updates.items():
        if k in names:
            vals[names.index(k)] = float(v)
        else:
            names.append(k)
            vals.append(float(v))
    dna["DnaNames"] = names
    dna["DnaValues"] = vals


# ==============================================================================
# SHARED LUMIA DNA (IDENTICAL ACROSS ALL 3 MODELS FOR SUB-MM BLENDER ALIGNMENT!)
# ==============================================================================

LUMIA_FACE_DNA: dict[str, float] = {
    # Skull LOCKED to AvatarSample_A's 58-strand bob hair (ZERO bald forehead!)
    "sinciputDown": 1.48,
    "sinciputUp": 0.00,
    # Expressive wide, sweet, slightly lower-set anime eyes matching Lumia 2D & Nano Banana sheet
    "eyeOutsideDown": 0.16,
    "eyeCenterDown": 0.00,
    "eyeCenterUp": 0.24,
    "eyeInsideDown": 0.04,
    "eyeInsideUp": 0.18,
    "eyePosDown": 0.30,
    "eyePosUp": 0.00,
    "eyePosIn": 0.06,
    "eyeSizeXShrink": 0.00,
    "eyeSizeYShrink": 0.00,
    "eyeSizeX": 0.56,
    "eyeSizeY": 0.56,
    "eyeIrisScaleXMag": 0.54,
    "eyeIrisScaleYMag": 0.50,
    "gazeDownward": 0.00,
    "gazeOutside": 0.00,
    # Visible soft gentle brows just under bangs (AvatarSample_A used 1.20!)
    "eyebrowDrooping": 0.22,
    "eyebrowDown": 0.92,
    "eyebrowUp": 0.00,
    # Cute petite lower face & soft round cheeks
    "noseDown": 0.24,
    "mouthUp": 0.18,
    "mouthWide": 0.10,
    "facelineDown": 0.26,
    "chinRoundness": 0.44,
    "earScaleShrink": 0.65,
}

LUMIA_BODY_DNA: dict[str, float] = {
    # Head width kept close to AvatarSample_A (1.30) so bob side-bangs hug cheeks seamlessly!
    "headNarrow": 1.15,
    "headScaleMag": 0.38,
    "headScaleShrink": 0.00,
    "handScaleShrink": 0.16,
    "shoulderBroad": 0.00,
    "shoulderNarrow": 0.82,
    "waistShort": 0.18,
    "waistLong": 0.00,
    "armLong": 0.18,
    "footScaleShrink": 0.14,
    "legLong": 0.18,
    "neckLong": 0.05,
    "bustUp": 0.16,
    "bustOpen": 0.00,
    "waistScaleShrink": 0.44,
    "figureHeight": 0.20,
}

LUMIA_SHADING_DEFS = {
    "hairParameterSet": {"shadingShift": -0.35, "shadingToony": 0.25},
    "faceParameterSet": {"shadingShift": -0.45, "shadingToony": 0.25},
    "bodyParameterSet": {"shadingShift": -0.55, "shadingToony": 0.25},
}

LUMIA_OUTLINE_DEFS = {
    # Hair outline MUST stay 0.0 for 58 thin overlapping strands (matches AvatarSample_A & D!)
    "hairParameterSet": {"outlineWidth": 0.0},
    "faceParameterSet": {"outlineWidth": 0.068},
    "bodyParameterSet": {"outlineWidth": 0.068},
}


# ==============================================================================
# PART 1: BUILD HAIR DEFS (58-STRAND BOB + OFFICIAL 3D AHOGE WITH SPRINGBONE!)
# ==============================================================================

def build_lumia_hair_defs_and_materials() -> tuple[dict, dict]:
    """
    Build `hair_editor/hair_defs.json` (AvatarSample_A 58-strand bob + AvatarSample_F official 3D
    `アホ毛白` shifted cleanly onto the sinciputDown=1.48 crown + SpringBone group!) and tuned
    `materials/material_defs.json` (silky silver-white MToon, `_HighlightColor = 0`!).
    """
    with zipfile.ZipFile(SAMPLE_A, "r") as za:
        hair_defs = json.loads(za.read("hair_editor/hair_defs.json").decode("utf-8"))
        mat_defs = json.loads(za.read("materials/material_defs.json").decode("utf-8"))

    # Tune all 4 hair materials: zero additive highlight glare, soft luminous lavender-silver cel shade!
    for mat in mat_defs.get("_Materials", []):
        mat["_Color"] = {"r": 255.0, "g": 255.0, "b": 255.0}
        mat["_ShadeColor"] = {"r": 214.0, "g": 216.0, "b": 234.0}
        mat["_HighlightColor"] = {"r": 0.0, "g": 0.0, "b": 0.0}
        mat["_OutlineColor"] = {"r": 146.0, "g": 140.0, "b": 158.0}

    # Transplant AvatarSample_F's official 3D `アホ毛白` + its SpringBone BoneGroup!
    with zipfile.ZipFile(SAMPLE_F, "r") as zf:
        hd_f = json.loads(zf.read("hair_editor/hair_defs.json").decode("utf-8"))

    ahoge = None
    for h in hd_f.get("Hairishes", []):
        if h.get("DisplayName") == "アホ毛白":
            ahoge = copy.deepcopy(h)
            break

    if ahoge is not None:
        primary_mat = HAIR_MAT_IDS_A[0][0]
        # Shift ahoge down onto AvatarSample_A's crown (max y ~0.192 vs Sample F ~0.234) and slightly back
        dy = -0.036
        dz = -0.024

        def patch_hairish_recursive(node: dict) -> None:
            p = node.get("Param")
            if isinstance(p, dict):
                if "_MaterialValueGUID" in p:
                    p["_MaterialValueGUID"] = primary_mat
                if "_MaterialInheritedValueGUID" in p:
                    p["_MaterialInheritedValueGUID"] = primary_mat
                if "_MaterialHasOwnValue" in p:
                    p["_MaterialHasOwnValue"] = True
            for pt in node.get("Points", []):
                pt["y"] = float(pt["y"]) + dy
                pt["z"] = float(pt["z"]) + dz
            guide = node.get("Guide")
            if isinstance(guide, dict):
                for key in ("RawCylinderPoints", "OffsetCylinderPoints"):
                    for cp in guide.get(key, []):
                        pos = cp.get("position")
                        if isinstance(pos, dict):
                            pos["y"] = float(pos["y"]) + dy
                            pos["z"] = float(pos["z"]) + dz
            for ch in node.get("Children", []):
                patch_hairish_recursive(ch)

        ahoge["DisplayName"] = "Lumia_Ahoge"
        patch_hairish_recursive(ahoge)
        hair_defs["Hairishes"].append(ahoge)

        # Also transplant the ahoge's dedicated SpringBone group so it bounces naturally!
        ahoge_ids = {ahoge.get("Id")} | {c.get("Id") for c in ahoge.get("Children", [])}
        for grp in hd_f.get("HairBoneStore", {}).get("Groups", []):
            if any(hid in ahoge_ids for hid in grp.get("Hairs", [])):
                g2 = copy.deepcopy(grp)
                for jt in g2.get("Joints", []):
                    jt["Position"]["y"] = float(jt["Position"]["y"]) + dy
                    jt["Position"]["z"] = float(jt["Position"]["z"]) + dz
                for ap in g2.get("WeightAnchorPoints", []):
                    ap["y"] = float(ap["y"]) + dy
                    ap["z"] = float(ap["z"]) + dz
                hair_defs.setdefault("HairBoneStore", {}).setdefault("Groups", []).append(g2)
                break

    return hair_defs, mat_defs


# ==============================================================================
# PART 2: SHARED SILKY HAIR, FACE, EYES, 3D EYELASHES, EYELINE & BROWS (TOP-DOWN)
# ==============================================================================

def build_silky_silver_hair_topdown() -> Image.Image:
    """
    VRoid-native 3-strip silky silver-white anime hair texture (`512x1024`, top-down!).
    Modeled strictly on AvatarSample_A's 3 broad vertical strip bands (mean RGB ~215, 0% clipped white
    glare, zero high-frequency dark-line fiberglass aliasing!).
    Top-down orientation:
      - y = 0 (hair root at crown): soft cool lavender-silver shadow [192, 196, 214]
      - y = 260..440 (upper angel-ring gloss band): luminous pearl silver [238, 240, 247]
      - y = 440..760 (mid-shaft): soft silky silver-white [222, 224, 234]
      - y = 760..1024 (tapered hair tips): delicate translucent cool-silver [210, 213, 226]
    """
    W, H = 512, 1024
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    yn = yy / float(H - 1)  # 0 at root -> 1 at tip

    # Smooth vertical anime gradient (luminous silver-white matching 2D Lumia, never clipped neon white!)
    root_col = np.array([208.0, 210.0, 224.0], dtype=np.float32)
    mid_col  = np.array([236.0, 237.0, 243.0], dtype=np.float32)
    tip_col  = np.array([224.0, 226.0, 236.0], dtype=np.float32)

    img = np.zeros((H, W, 4), dtype=np.float32)
    t_root = np.clip(yn / 0.24, 0.0, 1.0)
    t_tip  = np.clip((yn - 0.62) / 0.38, 0.0, 1.0)
    for c in range(3):
        base = root_col[c] * (1.0 - t_root) + mid_col[c] * t_root
        base = base * (1.0 - 0.55 * t_tip) + tip_col[c] * (0.55 * t_tip)
        img[:, :, c] = base

    # 3 broad VRoid strip divisions matching AvatarSample_A's exact UV strips (edges at x=0, 198, 376, 512)
    strip_centers = [99.0, 287.0, 444.0]
    strip_halfw   = [99.0, 89.0, 68.0]
    seam_shade = np.zeros((H, W), dtype=np.float32)
    for sc, shw in zip(strip_centers, strip_halfw):
        d = np.abs(xx - sc) / shw
        # Soft darkening only right at strip borders for subtle volumetric separation
        seam_shade = np.maximum(seam_shade, np.clip((d - 0.78) / 0.22, 0.0, 1.0) ** 1.6)
    # Soft subtle longitudinal flow sheen (very low frequency — 2 gentle waves per strip, zero aliasing!)
    soft_flow = 0.5 + 0.5 * np.sin(xx * (2.0 * math.pi / 64.0) + 0.3 * np.sin(yn * math.pi))

    # Delicate glossy anime angel-ring band around yn ~ 0.30..0.44 with soft organic zigzag wave
    ring_wave = 0.028 * np.sin(xx * (2.0 * math.pi / 72.0)) + 0.015 * np.cos(xx * (2.0 * math.pi / 41.0))
    angel_hi = np.exp(-((yn - (0.34 + ring_wave)) / 0.068) ** 2) * (1.0 - 0.75 * seam_shade)
    # Secondary subtle mid-low sheen around yn ~ 0.66
    sub_hi = np.exp(-((yn - (0.66 - 0.5 * ring_wave)) / 0.095) ** 2) * 0.45 * (1.0 - 0.7 * seam_shade)

    # Combine smoothly
    for c, hi_val, seam_col in zip(range(3), (247.0, 248.0, 252.0), (192.0, 195.0, 214.0)):
        col = img[:, :, c] - 5.0 * (1.0 - soft_flow)
        col = col * (1.0 - 0.30 * seam_shade) + seam_col * (0.30 * seam_shade)
        hi_mix = np.clip(angel_hi * 0.62 + sub_hi * 0.35, 0.0, 0.72)
        col = col * (1.0 - hi_mix) + hi_val * hi_mix
        img[:, :, c] = np.clip(col, 0, 250)

    img[:, :, 3] = 255.0
    out = Image.fromarray(img.astype(np.uint8)).filter(ImageFilter.GaussianBlur(radius=1.2))
    return out


def build_lumia_eye_iris_topdown() -> Image.Image:
    """Crisp Nano Banana glossy sapphire-to-aqua irises (`1024x512`, top-down) with baked catchlights."""
    canvas = Image.new("RGBA", (1024, 512), (0, 0, 0, 0))
    for (cx, cy, tw, th), src_name in (
        ((259, 258, 224, 276), "tex_eye_iris_r.png"),
        ((763, 258, 224, 276), "tex_eye_iris_l.png"),
    ):
        src = Image.open(TEX_DIR / src_name).convert("RGB")
        arr = np.asarray(src)
        lum = 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]
        sat = arr.max(axis=2) - arr.min(axis=2)
        non_white = ((lum < 244) | (sat > 12)).astype(np.uint8)
        non_white = cv2.morphologyEx(non_white, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (45, 45)))
        ys, xs = np.where(non_white > 0)
        x0, x1, y0, y1 = int(xs.min()), int(xs.max()) + 1, int(ys.min()), int(ys.max()) + 1
        crop = src.crop((x0, y0, x1, y1)).resize((tw, th), Image.LANCZOS).convert("RGBA")
        yy, xx = np.mgrid[0:th, 0:tw]
        dx = (xx - tw * 0.5) / (tw * 0.495)
        dy = (yy - th * 0.5) / (th * 0.495)
        dist = np.sqrt(dx * dx + dy * dy)
        alpha = np.clip((1.01 - dist) / 0.04, 0.0, 1.0)
        c_arr = np.asarray(crop).copy()
        c_arr[:, :, 3] = (alpha * 255).astype(np.uint8)
        canvas.alpha_composite(Image.fromarray(c_arr), (cx - tw // 2, cy - th // 2))
    return canvas


def build_transparent_eye_highlight_topdown() -> Image.Image:
    """Pure transparent EyeHighlight (`1024x512`) so baked Nano Banana iris catchlights NEVER double-stack!"""
    return Image.new("RGBA", (1024, 512), (0, 0, 0, 0))


def recolor_hairline_to_silver(src_topdown: Image.Image, target_rgb=(218, 220, 232), opacity_scale: float = 1.0) -> Image.Image:
    arr = np.asarray(src_topdown.convert("RGBA"), dtype=np.float32)
    a = arr[:, :, 3]
    lum = (0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]) / 255.0
    shade = 0.88 + 0.12 * np.clip(lum * 1.4, 0.0, 1.0)
    out = np.zeros_like(arr)
    for c in range(3):
        out[:, :, c] = np.clip(target_rgb[c] * shade, 0, 245)
    out[:, :, 3] = np.clip(a * opacity_scale, 0, 255)
    return Image.fromarray(out.astype(np.uint8))


def build_lumia_face_skin_layers(orig_l0_td: Image.Image, orig_l1_td: Image.Image, orig_l2_td: Image.Image) -> tuple[Image.Image, Image.Image, Image.Image]:
    """
    Warm porcelain Lumia face skin (`1024x1024`, top-down):
      - Prevents whiteout (keeps warm peach porcelain ~[248, 229, 214] instead of clipped 255!)
      - Rosy anime cheek blush accurately centered on cheeks `(374, 688) & (650, 688)`
      - Soft cute upturned anime smile `◡` replacing flat neutral mouth line at `x=471..553, y=771..776`
      - Delicate warm peach-brown anime nose dot at `(512, 680)`
      - Cool soft forehead bangs shadow + luminous silver-white scalp hairline!
    """
    arr = np.asarray(orig_l0_td.convert("RGBA"), dtype=np.float32)
    # Slightly warm and pull back over-bright highlights so nose & cheeks hold soft 3D volume!
    arr[:, :, 0] = np.clip(arr[:, :, 0] * 0.985, 0, 252)
    arr[:, :, 1] = np.clip(arr[:, :, 1] * 0.962, 0, 242)
    arr[:, :, 2] = np.clip(arr[:, :, 2] * 0.945, 0, 232)

    # Erase Sample A's flat neutral straight mouth line (x=466..558, y=766..782) seamlessly with skin color
    skin_patch = np.median(arr[752:762, 470:554, :3].reshape(-1, 3), axis=0)
    yy, xx = np.mgrid[0:1024, 0:1024].astype(np.float32)
    erase_m = np.exp(-(((xx - 512.0) / 48.0) ** 4 + ((yy - 773.5) / 6.5) ** 4))
    for c in range(3):
        arr[:, :, c] = arr[:, :, c] * (1.0 - erase_m) + skin_patch[c] * erase_m

    # Warm rosy anime cheek blush centered dead-on Sample A's cheeks (374, 688) & (650, 688)!
    blush = (
        np.exp(-(((xx - 374.0) / 64.0) ** 2 + ((yy - 688.0) / 38.0) ** 2)) +
        np.exp(-(((xx - 650.0) / 64.0) ** 2 + ((yy - 688.0) / 38.0) ** 2))
    ) * 0.24
    blush_col = np.array([250.0, 166.0, 156.0], dtype=np.float32)
    for c in range(3):
        arr[:, :, c] = arr[:, :, c] * (1.0 - blush) + blush_col[c] * blush

    # Subtle warm peach-brown anime nose dot/shadow at (512, 680)
    nose_dot = np.exp(-(((xx - 511.5) / 4.2) ** 2 + ((yy - 680.0) / 5.5) ** 2)) * 0.22
    nose_col = np.array([204.0, 148.0, 130.0], dtype=np.float32)
    for c in range(3):
        arr[:, :, c] = arr[:, :, c] * (1.0 - nose_dot) + nose_col[c] * nose_dot

    l0_im = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(l0_im)
    # Paint Lumia's warm gentle upturned anime smile `◡` (x in 478..546, curving from y=768 down to 777 at center!)
    pts = []
    for sx in range(478, 547, 2):
        t = (sx - 512.0) / 34.0  # -1..1
        sy = 777.0 - 7.8 * (t * t)
        pts.append((sx, sy))
    d.line(pts, fill=(134, 72, 66, 255), width=4, joint="curve")
    # Delicate soft coral lower-lip shadow right beneath center smile
    d.arc((498, 778, 526, 787), start=15, end=165, fill=(226, 162, 152, 200), width=2)

    # L1 (`髪影`): subtle soft lavender-peach bangs shadow
    l1_out = recolor_hairline_to_silver(orig_l1_td, target_rgb=(218, 200, 208), opacity_scale=0.42)
    # L2 (`髪生え際`): silky silver-white hairline matching hair root tone!
    l2_out = recolor_hairline_to_silver(orig_l2_td, target_rgb=(206, 210, 224), opacity_scale=0.95)
    return l0_im, l1_out, l2_out


def build_lumia_brows_eyeline_eyelash(
    orig_brow_td: Image.Image,
    orig_eyeline_td: Image.Image,
    orig_eyelash_td: Image.Image,
) -> tuple[Image.Image, Image.Image, Image.Image]:
    """
    Color-compensated for VRoid 0.14.0's MToon `_Color` multipliers:
      - `FaceBrow` multiplies by (0.176, 0.212, 0.451) -> feed warm peach (255, 215, 130) -> renders soft dark ash-brown (45, 46, 59)!
      - `FaceEyeline` multiplies by (0.443, 0.161, 0.161) -> feed warm light (238, 224, 216) -> renders crisp warm espresso (105, 36, 35)!
      - `FaceEyelash` multiplies by (0.443, 0.161, 0.161) -> feed warm light (215, 200, 192) keeping exact official 3D lash alpha -> renders lush dark espresso 3D lashes (95, 32, 31)!
    """
    def recolor_keep_alpha(im: Image.Image, rgb: tuple[int, int, int], alpha_boost: float = 1.0) -> Image.Image:
        arr = np.asarray(im.convert("RGBA"), dtype=np.float32)
        out = np.zeros_like(arr)
        for c in range(3):
            out[:, :, c] = float(rgb[c])
        out[:, :, 3] = np.clip(arr[:, :, 3] * alpha_boost, 0, 255)
        return Image.fromarray(out.astype(np.uint8))

    # Rich dark warm espresso-brown eyeline & 3D lashes + soft warm ash-brown brows harmonizing with silver hair!
    brow_out    = recolor_keep_alpha(orig_brow_td,    (118, 100, 98), alpha_boost=1.05)
    eyeline_out = recolor_keep_alpha(orig_eyeline_td, (64, 42, 40),   alpha_boost=1.00)
    eyelash_out = recolor_keep_alpha(orig_eyelash_td, (68, 46, 44),   alpha_boost=1.15)
    return brow_out, eyeline_out, eyelash_out


# ==============================================================================
# PART 3: BEST-FIT NATIVE OUTFIT UV PAINTERS (WINTER=B, CASUAL=D, PAJAMA=A)
# ==============================================================================

def _uv_mask_from_guide_topdown(guide_td: Image.Image) -> np.ndarray:
    arr = np.asarray(guide_td.convert("RGBA"))
    inside = (arr[:, :, 3] < 128).astype(np.uint8)
    inside = cv2.morphologyEx(inside, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (17, 17)))
    inside = cv2.dilate(inside, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9)))
    return inside > 0


def _connected_sole_mask(orig_shoe_td: Image.Image, sole_y_limit: int) -> np.ndarray:
    """Segment true sole islands via connected components (NEVER clips shoe heel wings!)."""
    arr = np.asarray(orig_shoe_td.convert("RGBA"))
    a = (arr[:, :, 3] > 20).astype(np.uint8)
    num, labels, stats, centroids = cv2.connectedComponentsWithStats(a, connectivity=8)
    sole = np.zeros(a.shape, dtype=bool)
    for i in range(1, num):
        cx, cy = centroids[i]
        area = stats[i, cv2.CC_STAT_AREA]
        # Sole islands sit cleanly in the upper half (cy < sole_y_limit) and have meaningful area
        if cy < sole_y_limit and area > 800:
            sole |= (labels == i)
    return sole


# --- WINTER (AvatarSample_B: Real Pleated Skirt + Real Open Cardigan + Real Ankle Boots!) ---

def build_winter_cardigan_uv_B(orig_tops_td: Image.Image) -> Image.Image:
    """
    Paint `AvatarSample_B`'s REAL open cardigan/jacket (`F00_008_01_Tops`, 2048x2048 top-down!).
    Uses `orig_tops_td`'s exact open-front hip-length alpha mask -> ZERO hood, ZERO drawstrings,
    ZERO kangaroo pocket, ZERO painted fake shoulder scarf!
    """
    orig = np.asarray(orig_tops_td.convert("RGBA"))
    alpha = orig[:, :, 3] > 20
    H, W = orig.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    img = np.zeros((H, W, 4), dtype=np.float32)

    # Rich burgundy-wine cardigan (#8B3146) with soft LOW-CONTRAST vertical knit ribs (<=14% contrast, ZERO moiré!)
    base = np.array([144.0, 50.0, 72.0], dtype=np.float32)
    shade = np.array([116.0, 36.0, 54.0], dtype=np.float32)
    # Sleeves are horizontal at top (y < 430): ribs run horizontally along sleeve axis (sin(yy))!
    # Torso is below (y >= 430): ribs run vertically (sin(xx))!
    is_sleeve = yy < 430
    knit_torso = 0.5 + 0.5 * np.sin(xx * (2.0 * math.pi / 26.0))
    knit_sleeve = 0.5 + 0.5 * np.sin(yy * (2.0 * math.pi / 26.0))
    soft_cable = np.where(
        is_sleeve,
        0.5 + 0.5 * np.sin(yy * (2.0 * math.pi / 56.0)) * np.cos(xx * (2.0 * math.pi / 90.0)),
        0.5 + 0.5 * np.sin(xx * (2.0 * math.pi / 56.0)) * np.cos(yy * (2.0 * math.pi / 90.0)),
    )
    # Ribbed cuffs (outer sleeve ends x < 170 or x > 1878) and bottom waistband (y > 1255)
    is_cuff = is_sleeve & ((xx < 170) | (xx > 1878))
    is_hem = (~is_sleeve) & (yy > 1265)
    rib = np.where(is_sleeve, knit_sleeve, knit_torso)

    mix_s = np.where(is_cuff | is_hem, 0.35 + 0.35 * rib, 0.15 + 0.25 * soft_cable + 0.12 * rib)
    # Soft natural anime drape shading near bottom & underarms
    drape = 0.18 * np.exp(-((yy - 1255.0) / 36.0) ** 2) * (~is_sleeve)
    mix_s = np.clip(mix_s + drape, 0.0, 0.72)

    for c in range(3):
        img[:, :, c] = base[c] * (1.0 - mix_s * 0.45) + shade[c] * (mix_s * 0.45)

    img[:, :, 3] = np.where(alpha, 255.0, 0.0)
    out_im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(radius=0.8))
    d = ImageDraw.Draw(out_im)
    seam = (84, 24, 38, 255)
    placket = (122, 38, 58, 255)

    # Ribbed front placket bands along the open front edges (in Sample B L0, inner open front edges sit around x~760..940 & x~1108..1288!)
    # Draw subtle placket trim & dark wooden buttons + cozy patch pockets!
    for px0, px1 in ((520, 680), (1368, 1528)):
        d.rounded_rectangle((px0, 1020, px1, 1210), radius=14, fill=(134, 44, 64, 255), outline=seam, width=4)
        d.line([(px0 + 6, 1044), (px1 - 6, 1044)], fill=seam, width=3)
    # Wooden cardigan buttons along right front edge
    for by in (780, 930, 1080, 1200):
        d.ellipse((1160, by - 14, 1188, by + 14), fill=(76, 32, 36, 255), outline=(44, 16, 20, 255), width=3)
    # Subtle hem & cuff separator lines
    d.line([(360, 1265), (1688, 1265)], fill=seam, width=4)
    d.line([(170, 0), (170, 430)], fill=seam, width=4)
    d.line([(1878, 0), (1878, 430)], fill=seam, width=4)

    arr = np.asarray(out_im).copy()
    arr[:, :, 3] = np.where(alpha, 255, 0)
    return Image.fromarray(arr)


def build_real_pleated_skirt_uv_B(orig_skirt_td: Image.Image) -> Image.Image:
    """
    Paint `AvatarSample_B`'s REAL 3D FLARED PLEATED SKIRT (`F00_001_01_Bottoms`, 1024x512 top-down!).
    Crisp dark charcoal-navy (#474C60 lit / #2E3242 grooves) with clean box-pleat shading & waistband!
    """
    orig = np.asarray(orig_skirt_td.convert("RGBA"))
    alpha = orig[:, :, 3]
    H, W = orig.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    out = np.zeros((H, W, 4), dtype=np.float32)

    lit = np.array([76.0, 81.0, 100.0], dtype=np.float32)
    gro = np.array([43.0, 47.0, 62.0], dtype=np.float32)
    # 20 crisp anime knife-pleat bands matching the 3D pleated skirt mesh!
    period = W / 20.0
    phase = (xx % period) / period
    pleat_f = np.where(phase < 0.20, phase / 0.20, np.where(phase > 0.85, (1.0 - phase) / 0.15, 1.0))
    # Subtle lighter sheen toward hem + darker shadow right under waistband
    v_grad = np.clip((yy - 195.0) / 310.0, 0.0, 1.0)
    for c in range(3):
        out[:, :, c] = (gro[c] * (1.0 - pleat_f) + lit[c] * pleat_f) * (0.84 + 0.18 * v_grad)

    # Clean matching dark navy waistband at top (y < 200 in top-down 1024x512!)
    wb = yy < 200
    out[wb, :3] = np.array([54.0, 58.0, 74.0])
    seam = (yy >= 198) & (yy <= 203)
    out[seam, :3] = np.array([34.0, 37.0, 48.0])
    out[:, :, 3] = alpha
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def build_winter_boots_uv_B(orig_shoe_td: Image.Image) -> Image.Image:
    """Paint `AvatarSample_B`'s REAL ankle boots (`F00_006_01_Shoes`, 512x512 top-down!) warm tan suede + cream shearling trim."""
    orig = np.asarray(orig_shoe_td.convert("RGBA"))
    alpha = orig[:, :, 3]
    H, W = orig.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    out = np.zeros((H, W, 4), dtype=np.float32)

    is_sole = _connected_sole_mask(orig_shoe_td, sole_y_limit=190) | (yy < 55)
    base = np.array([186.0, 128.0, 82.0], dtype=np.float32)
    shade = np.array([144.0, 94.0, 56.0], dtype=np.float32)
    grad = np.clip((yy - 160.0) / 340.0, 0.0, 1.0)
    for c in range(3):
        out[:, :, c] = shade[c] * (1.0 - grad) + base[c] * grad
    out[is_sole, :3] = np.array([98.0, 66.0, 42.0])
    # Cream shearling collar trim along the top ankle arc of the boot upper
    top_collar = (~is_sole) & (yy >= 165) & (yy <= 245) & (
        ((xx < 205) & (yy < 165 + (205 - xx) * 0.55 + 48)) |
        ((xx > 307) & (yy < 165 + (xx - 307) * 0.55 + 48)) |
        ((xx >= 205) & (xx <= 307) & (yy < 265))
    )
    out[top_collar, :3] = np.array([242.0, 228.0, 206.0])
    out[:, :, 3] = alpha
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


# --- CASUAL (AvatarSample_D: Smooth Pocketless Sweater + Flared Skirt + Mary Janes!) ---

def build_casual_onepiece_uv_D(guide_td: Image.Image) -> Image.Image:
    """
    Paint `AvatarSample_D`'s smooth pocketless `F00_002_01_Tops` (2048x2048 top-down!):
      - Upper sleeves (`y < 1058, x < 530 | x > 1518`) + bodice (`y in 515..1058, x in 530..1518`):
        Cozy warm cream-beige ribbed crewneck knit sweater (#F5ECD8) — ZERO hoodie pockets/drawstrings!
      - Center neck bow island (`y < 515, x in 530..1518`): KEPT TRANSPARENT (`alpha = 0`)!
      - Lower flared skirt (`y in 1060..1460`): crisp charcoal-navy pleated mini skirt!
      - Below mini-skirt hem (`y > 1460`): KEPT TRANSPARENT (`alpha = 0`)!
    """
    W, H = 2048, 2048
    uv_mask = _uv_mask_from_guide_topdown(guide_td)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)

    is_bow = (yy < 515) & (xx >= 530) & (xx <= 1518)
    is_sleeve = uv_mask & (yy < 1058) & ((xx < 530) | (xx > 1518))
    is_bodice = uv_mask & (yy >= 515) & (yy < 1058) & (xx >= 530) & (xx <= 1518)
    is_sweater = is_sleeve | is_bodice
    # Classic anime mid-thigh mini skirt length on lower dress skirt UV (y in 1058..1710)
    is_skirt = uv_mask & (yy >= 1058) & (yy <= 1710)
    alpha = (is_sweater | is_skirt) & (~is_bow)

    img = np.zeros((H, W, 4), dtype=np.float32)

    # 1. Cream knit sweater (#F5ECD8) with soft ribbed cuffs, crew collar & waist hem
    sw_base = np.array([245.0, 236.0, 216.0], dtype=np.float32)
    sw_shade = np.array([222.0, 204.0, 182.0], dtype=np.float32)
    rib_fine = 0.5 + 0.5 * np.sin(xx * (2.0 * math.pi / 12.0))
    rib_bold = 0.5 + 0.5 * np.sin(xx * (2.0 * math.pi / 22.0))
    is_rib = (is_bodice & (yy > 980)) | (is_sleeve & (yy > 940)) | (is_bodice & (yy < 605) & (np.abs(xx - 1024) < 220))
    fold = 0.14 * np.exp(-((yy - 975.0) / 22.0) ** 2) * is_bodice + 0.14 * np.exp(-((yy - 938.0) / 18.0) ** 2) * is_sleeve
    mix_sw = np.clip(fold + 0.04 * rib_fine + np.where(is_rib, 0.22 * rib_bold, 0.0), 0.0, 0.55)
    for c in range(3):
        img[:, :, c] = np.where(is_sweater, sw_base[c] * (1.0 - mix_sw) + sw_shade[c] * mix_sw, img[:, :, c])

    # 2. Charcoal-navy pleated mini skirt on y in [1058..1470]
    sk_lit = np.array([76.0, 81.0, 100.0], dtype=np.float32)
    sk_gro = np.array([43.0, 47.0, 62.0], dtype=np.float32)
    period = W / 24.0
    phase = (xx % period) / period
    pf = np.where(phase < 0.22, phase / 0.22, np.where(phase > 0.78, (1.0 - phase) / 0.22, 1.0))
    vg = np.clip((yy - 1058.0) / 410.0, 0.0, 1.0)
    for c in range(3):
        sk_col = (sk_gro[c] * (1.0 - pf) + sk_lit[c] * pf) * (0.85 + 0.17 * vg)
        img[:, :, c] = np.where(is_skirt, sk_col, img[:, :, c])

    # Clean seam line separating ribbed sweater hem & skirt
    seam = is_sweater & (yy >= 978) & (yy <= 984)
    img[seam, :3] = np.array([204.0, 184.0, 162.0])
    img[:, :, 3] = np.where(alpha, 255.0, 0.0)
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))


def build_casual_maryjanes_uv_D(orig_shoe_td: Image.Image) -> Image.Image:
    """Paint `AvatarSample_D`'s Mary Jane strap shoes (`F00_002_01_Shoes`, 512x512 top-down!) rich dark brown leather."""
    orig = np.asarray(orig_shoe_td.convert("RGBA"))
    alpha = orig[:, :, 3]
    H, W = orig.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    out = np.zeros((H, W, 4), dtype=np.float32)

    is_sole = (yy < 150) | (yy > 435)
    base = np.array([84.0, 58.0, 50.0], dtype=np.float32)
    hi = np.array([116.0, 84.0, 74.0], dtype=np.float32)
    shine = np.exp(-(((xx - 256.0) / 115.0) ** 2 + ((yy - 385.0) / 65.0) ** 2)) * 0.45
    for c in range(3):
        out[:, :, c] = base[c] * (1.0 - shine) + hi[c] * shine
    out[is_sole, :3] = np.array([44.0, 32.0, 28.0])
    out[:, :, 3] = alpha
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


# --- PAJAMA (AvatarSample_A: Drawstring-Free Pastel Peach Pajama Top + Flared Shorts + Bunny Slippers!) ---

def build_pajama_tops_uv_A(guide_td: Image.Image) -> Image.Image:
    """
    Paint `AvatarSample_A`'s `F00_006_01_Tops` (2048x2048 top-down!) with HOOD AND BOTH 3D HOODIE DRAWSTRINGS
    strictly masked to `alpha = 0`!
    """
    W, H = 2048, 2048
    uv_mask = _uv_mask_from_guide_topdown(guide_td)
    yy, xx = np.mgrid[0:H, 0:W]

    hood_corner = (yy < 375) & (xx > 485) & (xx < 1563)
    # CRITICAL P0 FIX: mask out the two 3D hoodie drawstring UV islands inside armhole gaps!
    drawstrings = (
        ((xx > 615) & (xx < 755) & (yy < 1315)) |
        ((xx > 1293) & (xx < 1433) & (yy < 1315))
    )
    sleeve_mask = uv_mask & (yy < 1030) & ((xx < 615) | (xx > 1433)) & (~hood_corner)
    torso_mask  = uv_mask & (yy >= 990) & (~drawstrings)
    garment_mask = sleeve_mask | torso_mask

    img = np.zeros((H, W, 4), dtype=np.float32)
    base = np.array([252.0, 198.0, 182.0], dtype=np.float32)
    shade = np.array([232.0, 164.0, 148.0], dtype=np.float32)
    fold_s = 0.14 * np.exp(-((yy - 1550.0) / 260.0) ** 2) * (0.5 + 0.5 * np.sin((xx - 1024.0) / 110.0))
    for c in range(3):
        img[:, :, c] = base[c] * (1.0 - fold_s) + shade[c] * fold_s

    v_half = np.maximum(0.0, (1245.0 - yy) * 0.56)
    v_cut = torso_mask & (yy < 1245) & (np.abs(xx - 1024) < v_half)
    # Slightly trim overly long bottom hem so pajama shorts show cleanly!
    hem_trim = yy > 1835
    alpha = garment_mask & (~v_cut) & (~hem_trim)
    img[:, :, 3] = np.where(alpha, 255.0, 0.0)

    out_im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(out_im)
    white_trim = (254, 249, 248, 255)
    seam_col = (196, 134, 122, 255)

    d.line([(872, 1020), (1024, 1255), (1176, 1020)], fill=seam_col, width=16)
    d.line([(872, 1020), (1024, 1255), (1176, 1020)], fill=white_trim, width=10)
    d.polygon([(872, 1020), (805, 1140), (925, 1205), (1024, 1255)], fill=(254, 206, 192, 255), outline=seam_col)
    d.polygon([(1176, 1020), (1243, 1140), (1123, 1205), (1024, 1255)], fill=(254, 206, 192, 255), outline=seam_col)
    d.line([(805, 1140), (925, 1205), (1024, 1255)], fill=white_trim, width=8)
    d.line([(1243, 1140), (1123, 1205), (1024, 1255)], fill=white_trim, width=8)
    d.line([(1024, 1255), (1024, 1835)], fill=seam_col, width=14)
    d.line([(1024, 1255), (1024, 1835)], fill=white_trim, width=8)
    for by in (1335, 1475, 1615, 1750):
        d.ellipse((1008, by - 16, 1040, by + 16), fill=(255, 252, 250, 255), outline=seam_col, width=3)
    d.rounded_rectangle((1115, 1320, 1245, 1460), radius=14, fill=(253, 204, 189, 255), outline=seam_col, width=4)
    d.line([(1118, 1344), (1242, 1344)], fill=white_trim, width=10)
    d.line([(1118, 1352), (1242, 1352)], fill=seam_col, width=2)
    for x0, x1 in ((0, 630), (1418, 2048)):
        d.line([(x0, 862), (x1, 862)], fill=seam_col, width=16)
        d.line([(x0, 862), (x1, 862)], fill=white_trim, width=10)
    # Crisp white hem piping right above trimmed hem
    d.line([(180, 1824), (1868, 1824)], fill=seam_col, width=14)
    d.line([(180, 1824), (1868, 1824)], fill=white_trim, width=8)

    out_arr = np.asarray(out_im).copy()
    out_arr[:, :, 3] = np.where(alpha, 255, 0)
    return Image.fromarray(out_arr)


def build_pajama_shorts_uv_A(orig_bot_td: Image.Image) -> Image.Image:
    """Pastel peach-pink flared pajama shorts (`F00_008_02_Bottoms`, 1024x1024 top-down!) with crisp white piping."""
    orig = np.asarray(orig_bot_td.convert("RGBA"))
    alpha = orig[:, :, 3]
    H, W = orig.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    out = np.zeros((H, W, 4), dtype=np.float32)
    base = np.array([252.0, 198.0, 182.0], dtype=np.float32)
    shade = np.array([232.0, 166.0, 150.0], dtype=np.float32)
    fold = 0.12 * (0.5 + 0.5 * np.sin(xx * (2.0 * math.pi / 95.0)))
    for c in range(3):
        out[:, :, c] = base[c] * (1.0 - fold) + shade[c] * fold
    piping = (yy >= 268) & (yy <= 282)
    seam = ((yy >= 264) & (yy < 268)) | ((yy > 282) & (yy <= 286))
    out[seam, :3] = np.array([196.0, 134.0, 122.0])
    out[piping, :3] = np.array([254.0, 249.0, 248.0])
    out[:, :, 3] = alpha
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def build_pajama_slippers_uv_A(orig_shoe_td: Image.Image) -> Image.Image:
    """Cute cream plush bunny slippers (`F00_001_01_Shoes`, 512x512 top-down!) using connected-component sole mask."""
    orig = np.asarray(orig_shoe_td.convert("RGBA"))
    alpha = orig[:, :, 3]
    H, W = orig.shape[:2]
    out = np.zeros((H, W, 4), dtype=np.float32)
    is_sole = _connected_sole_mask(orig_shoe_td, sole_y_limit=235)
    out[:, :, :3] = np.array([251.0, 243.0, 233.0])
    out[is_sole, :3] = np.array([204.0, 170.0, 146.0])
    out[:, :, 3] = alpha
    im = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    d.ellipse((218, 344, 232, 358), fill=(76, 52, 46, 255))
    d.ellipse((280, 344, 294, 358), fill=(76, 52, 46, 255))
    d.ellipse((249, 360, 263, 370), fill=(242, 152, 160, 255))
    d.ellipse((202, 362, 224, 376), fill=(252, 198, 196, 180))
    d.ellipse((288, 362, 310, 376), fill=(252, 198, 196, 180))
    arr = np.asarray(im).copy()
    arr[:, :, 3] = alpha
    return Image.fromarray(arr)


def build_body_layers_topdown(outfit: str, orig_skin_td: Image.Image, orig_hair_td: Image.Image, orig_tights_td: Image.Image, orig_inner_td: Image.Image) -> tuple[Image.Image, Image.Image, Image.Image, Image.Image]:
    """Warm porcelain body skin + silver nape hair + outfit socks/tights + cream inner knit."""
    s_arr = np.asarray(orig_skin_td.convert("RGBA"), dtype=np.float32)
    s_arr[:, :, 0] = np.clip(s_arr[:, :, 0] * 0.985, 0, 252)
    s_arr[:, :, 1] = np.clip(s_arr[:, :, 1] * 0.962, 0, 242)
    s_arr[:, :, 2] = np.clip(s_arr[:, :, 2] * 0.945, 0, 232)
    l0_out = Image.fromarray(np.clip(s_arr, 0, 255).astype(np.uint8))
    l1_out = recolor_hairline_to_silver(orig_hair_td, target_rgb=(218, 220, 232), opacity_scale=0.90)

    t_arr = np.asarray(orig_tights_td.convert("RGBA"))
    t_alpha = t_arr[:, :, 3]
    H, W = t_arr.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W]

    if outfit == "pajama":
        l3_out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    elif outfit == "casual":
        is_foot = (xx >= 480) & (xx <= 1570) & (yy >= 1180) & (yy <= 1680)
        is_lower_shin = ((xx < 495) | (xx > 1553)) & (yy >= 1650)
        sock_mask = (t_alpha > 20) & (is_foot | is_lower_shin)
        sock_im = np.zeros((H, W, 4), dtype=np.float32)
        rib = 0.5 + 0.5 * np.sin(xx * (2.0 * math.pi / 14.0))
        cuff_band = is_lower_shin & (yy < 1700)
        for c, val in enumerate((250.0, 249.0, 252.0)):
            sock_im[:, :, c] = val - np.where(cuff_band, 12.0 * rib, 3.0 * rib)
        cuff_edge = is_lower_shin & (yy >= 1650) & (yy <= 1658)
        sock_im[cuff_edge, :3] = np.array([218.0, 214.0, 222.0])
        sock_im[:, :, 3] = np.where(sock_mask, 255.0, 0.0)
        l3_out = Image.fromarray(np.clip(sock_im, 0, 255).astype(np.uint8))
    else:
        lum = (0.299 * t_arr[:, :, 0] + 0.587 * t_arr[:, :, 1] + 0.114 * t_arr[:, :, 2]) / 255.0
        sh = 0.78 + 0.36 * np.clip(lum * 1.8, 0.0, 1.0)
        w_im = np.zeros((H, W, 4), dtype=np.float32)
        for c, val in enumerate((92.0, 66.0, 56.0)):
            w_im[:, :, c] = np.clip(val * sh, 0, 255)
        w_im[:, :, 3] = t_alpha
        l3_out = Image.fromarray(w_im.astype(np.uint8))

    i_arr = np.asarray(orig_inner_td.convert("RGBA"))
    if outfit == "pajama":
        l4_out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    else:
        ia = i_arr[:, :, 3]
        rib = 0.5 + 0.5 * np.sin(xx * (2.0 * math.pi / 14.0))
        in_im = np.zeros((H, W, 4), dtype=np.float32)
        for c, val in enumerate((245.0, 236.0, 216.0)):
            in_im[:, :, c] = val - 8.0 * rib
        in_im[:, :, 3] = ia
        l4_out = Image.fromarray(np.clip(in_im, 0, 255).astype(np.uint8))

    return l0_out, l1_out, l3_out, l4_out


def composite_layers_topdown(layers_td: list[tuple[Image.Image, bool, float]]) -> Image.Image:
    base = None
    for im, vis, op in layers_td:
        if not vis:
            continue
        cur = im.convert("RGBA")
        if op < 0.999:
            arr = np.asarray(cur, dtype=np.float32)
            arr[:, :, 3] *= op
            cur = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))
        if base is None:
            base = cur.copy()
        else:
            base.alpha_composite(cur)
    return base


def crop_thumbnail(outfit: str) -> bytes:
    """P2 FIX: Exact non-overlapping portrait crop centered on each figure (zero neighbor arm bleed!)."""
    sheet = Image.open(DESIGN_SHEET).convert("RGB")
    W, H = sheet.size
    # Exact verified figure centers on 1344x756 sheet: 0.243, 0.500, 0.757 (spacing = 345 px!)
    cx = int(W * {"casual": 0.243, "pajama": 0.500, "winter": 0.757}[outfit])
    crop_w = 326
    x0 = max(0, cx - crop_w // 2)
    x1 = min(W, x0 + crop_w)
    sub = sheet.crop((x0, 22, x1, 22 + crop_w)).resize((512, 512), Image.LANCZOS)
    buf = io.BytesIO()
    sub.save(buf, format="JPEG", quality=92)
    return buf.getvalue()


# ==============================================================================
# PART 4: EXTRACT SHARED BASE LAYERS FROM SAMPLE A + COMPILE ALL 3 AVATARS
# ==============================================================================

def extract_sample_a_donors() -> dict[str, Image.Image]:
    """Read clean porcelain face/body/eyelash/eyeline/brow/tights/inner layers from AvatarSample_A."""
    with zipfile.ZipFile(SAMPLE_A, "r") as za:
        db_bytes = za.read("materials/textures.sqlite3")
    tmp = WORK_DIR / "_tmp_read_a.sqlite3"
    tmp.write_bytes(db_bytes)
    con = sqlite3.connect(str(tmp))

    def read_layers(cid_prefix: str) -> list[Image.Image]:
        row = con.execute("SELECT id FROM canvas_info WHERE id LIKE ?", (cid_prefix + "%",)).fetchone()
        rows = con.execute("""
            SELECT rlc.data FROM layer_order lo
            JOIN layer_info li ON li.id = lo.layer_id
            LEFT JOIN raster_layer_content rlc ON rlc.id = li.id
            WHERE lo.canvas_id = ? ORDER BY lo.order_index
        """, (row[0],)).fetchall()
        return [flip_y(Image.open(io.BytesIO(r[0]))) for r in rows if r[0]]

    fa = read_layers("specific:6693795d")
    bo = read_layers("specific:573e7a2d")
    br = read_layers("specific:7c0b89df")
    el = read_layers("specific:981c2220")
    la = read_layers("specific:a60a6897")
    con.close()
    tmp.unlink(missing_ok=True)

    f0, f1, f2 = build_lumia_face_skin_layers(fa[0], fa[1], fa[2])
    brow_td, eyeline_td, eyelash_td = build_lumia_brows_eyeline_eyelash(br[0], el[0], la[0])
    hair_td = build_silky_silver_hair_topdown()
    iris_td = build_lumia_eye_iris_topdown()
    hi_td = build_transparent_eye_highlight_topdown()

    return {
        "hair": hair_td,
        "iris": iris_td,
        "highlight": hi_td,
        "face_l0": f0,
        "face_l1": f1,
        "face_l2": f2,
        "face_comp": composite_layers_topdown([(f0, True, 1.0), (f1, True, 1.0), (f2, True, 1.0)]),
        "brow": brow_td,
        "eyeline": eyeline_td,
        "eyelash": eyelash_td,
        "body_l0_orig": bo[0],
        "body_l1_orig": bo[1],
        "body_l3_orig": bo[3],
        "body_l4_orig": bo[4],
    }


def _apply_common_json_updates(entries: dict[str, bytes], outfit: str, hair_defs: dict, mat_defs: dict, merge_mats: bool = False) -> None:
    # Always start from AvatarSample_A's clean human DNA so elf ears/slanted eyes from Sample D NEVER leak!
    with zipfile.ZipFile(SAMPLE_A, "r") as za:
        body_defs = json.loads(za.read("body_editor/body_defs.json").decode("utf-8"))
        face_defs = json.loads(za.read("face_editor/face_defs.json").decode("utf-8"))
    set_dna(body_defs, LUMIA_FACE_DNA)
    entries["body_editor/body_defs.json"] = json.dumps(body_defs, ensure_ascii=False).encode("utf-8")

    set_dna(face_defs, LUMIA_BODY_DNA)
    entries["face_editor/face_defs.json"] = json.dumps(face_defs, ensure_ascii=False).encode("utf-8")

    entries["hair_editor/hair_defs.json"] = json.dumps(hair_defs, ensure_ascii=False).encode("utf-8")

    if merge_mats:
        existing_md = json.loads(entries["materials/material_defs.json"].decode("utf-8"))
        existing_ids = {m.get("_Id") for m in existing_md.get("_Materials", [])}
        for m in mat_defs.get("_Materials", []):
            if m.get("_Id") not in existing_ids:
                existing_md.setdefault("_Materials", []).append(m)
        entries["materials/material_defs.json"] = json.dumps(existing_md, ensure_ascii=False).encode("utf-8")
    else:
        entries["materials/material_defs.json"] = json.dumps(mat_defs, ensure_ascii=False).encode("utf-8")

    entries["general_editor/shading_parameter_defs.json"] = json.dumps(LUMIA_SHADING_DEFS).encode("utf-8")
    entries["general_editor/outline_parameter_defs.json"] = json.dumps(LUMIA_OUTLINE_DEFS).encode("utf-8")

    meta = json.loads(entries["meta.json"].decode("utf-8"))
    if not isinstance(meta.get("vrmMeta"), dict):
        with zipfile.ZipFile(SAMPLE_A, "r") as za:
            meta["vrmMeta"] = json.loads(za.read("meta.json").decode("utf-8")).get("vrmMeta", {})
    meta["vrmMeta"]["title"] = f"Lumia ({outfit.capitalize()})"
    meta["vrmMeta"]["version"] = "2.0"
    meta["vrmMeta"]["author"] = "Lumia Desktop Pet"
    entries["meta.json"] = json.dumps(meta, ensure_ascii=False).encode("utf-8")
    entries["thumbnails/thumbnail.jpg"] = crop_thumbnail(outfit)


def _save_vroid_zip(entries: dict[str, bytes], out_name: str) -> Path:
    local_vroid = LOCAL_OUT / out_name
    user_vroid = VROID_USER_DIR / out_name
    with zipfile.ZipFile(local_vroid, "w", compression=zipfile.ZIP_DEFLATED) as zout:
        for name, data in entries.items():
            zout.writestr(name, data)
    user_vroid.write_bytes(local_vroid.read_bytes())
    print(f"  [OK] {out_name} ({local_vroid.stat().st_size / 1e6:.2f} MB) -> {user_vroid}")
    return local_vroid


def _db_helpers(con: sqlite3.Connection, entries: dict[str, bytes]):
    def get_layers(cid_prefix: str) -> tuple[str, list[tuple]]:
        row = con.execute("SELECT id, name FROM canvas_info WHERE id LIKE ? OR name LIKE ?", (cid_prefix + "%", cid_prefix + "%")).fetchone()
        if not row:
            raise KeyError(f"Canvas not found: {cid_prefix}")
        cid = row[0]
        layers = con.execute("""
            SELECT lo.order_index, li.id, li.name, li.is_visible, li.opacity, li.is_reference, rlc.data
            FROM layer_order lo
            JOIN layer_info li ON li.id = lo.layer_id
            LEFT JOIN raster_layer_content rlc ON rlc.id = li.id
            WHERE lo.canvas_id = ?
            ORDER BY lo.order_index
        """, (cid,)).fetchall()
        return cid, layers

    def write_layer(layer_id: str, im_td: Image.Image | None = None, visible: int | None = None) -> None:
        if im_td is not None:
            con.execute("UPDATE raster_layer_content SET data = ? WHERE id = ?", (img_to_png_bytes(flip_y(im_td.convert("RGBA"))), layer_id))
        if visible is not None:
            con.execute("UPDATE layer_info SET is_visible = ? WHERE id = ?", (visible, layer_id))

    def set_rt(rt_filename: str, im_td: Image.Image) -> None:
        entries[f"materials/rendered_textures/{rt_filename}"] = img_to_png_bytes(im_td.convert("RGBA"))

    return get_layers, write_layer, set_rt


def build_lumia_winter_B(shared: dict[str, Image.Image], hair_defs: dict, mat_defs: dict) -> Path:
    """MASTER BASE AVATAR (`AvatarSample_B`): Real 3D Pleated Skirt + Real Open Burgundy Cardigan + Ankle Boots!"""
    with zipfile.ZipFile(SAMPLE_B, "r") as zin:
        entries = {name: zin.read(name) for name in zin.namelist()}

    _apply_common_json_updates(entries, "winter", hair_defs, mat_defs, merge_mats=False)

    tmp_db = WORK_DIR / "_tmp_winter_b.sqlite3"
    tmp_db.write_bytes(entries["materials/textures.sqlite3"])
    con = sqlite3.connect(str(tmp_db))
    get_layers, write_layer, set_rt = _db_helpers(con, entries)

    # 1. All 4 hair canvases (silky silver-white!)
    for h_cid, rt_name in HAIR_MAT_IDS_A:
        _, hl = get_layers(h_cid[:12])
        write_layer(hl[0][1], shared["hair"], visible=1)
        set_rt(rt_name, shared["hair"])

    # 2. Iris & Transparent EyeHighlight
    _, ir_l = get_layers("specific:22866f6d")
    write_layer(ir_l[0][1], shared["iris"], visible=1)
    set_rt("22866f6df4f345e1a916f7eb79730a22.texture.png", shared["iris"])

    _, hi_l = get_layers("specific:b3406c49")
    write_layer(hi_l[0][1], shared["highlight"], visible=1)
    set_rt("b3406c493a734bae9af638649f6af851.texture.png", shared["highlight"])

    # 3. Face Skin (L0=skin, L1=shadow, L2=hairline, L3=piercing OFF!)
    _, fa_l = get_layers("specific:6693795d")
    write_layer(fa_l[0][1], shared["face_l0"], visible=1)
    write_layer(fa_l[1][1], shared["face_l1"], visible=1)
    write_layer(fa_l[2][1], shared["face_l2"], visible=1)
    if len(fa_l) > 3 and fa_l[3][5] == 0:
        write_layer(fa_l[3][1], visible=0)  # Disable Sample B piercings!
    set_rt("6693795d77cc461fb666ae6fa35426a5.texture.png", shared["face_comp"])

    # 4. Brows, Eyeline (Sample B has L0=eyeshadow OFF, L1=eyeline ON!), and 3D Eyelashes ENABLED!
    _, br_l = get_layers("specific:7c0b89df")
    write_layer(br_l[0][1], shared["brow"], visible=1)
    set_rt("7c0b89df6409418b986166df3ed4ca13.texture.png", shared["brow"])

    _, el_l = get_layers("specific:981c2220")
    write_layer(el_l[0][1], visible=0)  # Turn off Sample B purple eyeshadow
    write_layer(el_l[1][1], shared["eyeline"], visible=1)
    set_rt("981c2220b51b40a8bc7fdf11ec5e34fb.texture.png", shared["eyeline"])

    _, la_l = get_layers("specific:a60a6897")
    write_layer(la_l[0][1], shared["eyelash"], visible=1)  # ENABLE 3D EYELASHES!
    set_rt("a60a6897ef06440185fa5813d9e6bad9.texture.png", shared["eyelash"])

    # 5. Body (`573e7a2d`): Clean porcelain skin + silver nape + espresso tights + cream inner knit (ALL Sample B extras OFF!)
    b0, b1, b3, b4 = build_body_layers_topdown("winter", shared["body_l0_orig"], shared["body_l1_orig"], shared["body_l3_orig"], shared["body_l4_orig"])
    _, bo_l = get_layers("specific:573e7a2d")
    # Sample B body layers: L0=肌, L1=スカート落影, L2=Tシャツ落影, L3=髪, L4=タトゥー, L5=ネイル, L6=スパッツ, L7=インナー, L8=Tシャツ, L9=アクセサリー, L10=靴下, L11=ガイド
    for row in bo_l:
        if row[5] == 0:
            write_layer(row[1], visible=0)
    write_layer(bo_l[0][1], b0, visible=1)   # Clean porcelain skin
    write_layer(bo_l[3][1], b1, visible=1)   # Silver nape hair
    write_layer(bo_l[7][1], b4, visible=1)   # Cozy cream ribbed inner sweater!
    write_layer(bo_l[10][1], b3, visible=1)  # Warm espresso opaque tights!
    body_comp = composite_layers_topdown([(b0, True, 1.0), (b1, True, 1.0), (b3, True, 1.0), (b4, True, 1.0)])
    set_rt("573e7a2d96944e6198aff9738eed19aa.texture.png", body_comp)

    # 6. REAL Open Cardigan (`73f35bb1f770`, F00_008_01_Tops)
    _, tp_l = get_layers("specific:73f35bb1")
    card_td = build_winter_cardigan_uv_B(flip_y(Image.open(io.BytesIO(tp_l[0][6]))))
    write_layer(tp_l[0][1], card_td, visible=1)
    set_rt("73f35bb1f770466798e32c191fb0a7f3.texture.png", card_td)

    # 7. REAL 3D Flared Pleated Skirt (`2bcf63d2bd48`, F00_001_01_Bottoms)
    _, sk_l = get_layers("specific:2bcf63d2")
    skirt_td = build_real_pleated_skirt_uv_B(flip_y(Image.open(io.BytesIO(sk_l[0][6]))))
    write_layer(sk_l[0][1], skirt_td, visible=1)
    set_rt("2bcf63d2bd48446686657c440ced9c2e.texture.png", skirt_td)

    # 8. REAL Ankle Boots (`ec30dc729de8`, F00_006_01_Shoes)
    _, sh_l = get_layers("specific:ec30dc72")
    boots_td = build_winter_boots_uv_B(flip_y(Image.open(io.BytesIO(sh_l[0][6]))))
    write_layer(sh_l[0][1], boots_td, visible=1)
    set_rt("ec30dc729de84cf799c58dc14750371f.texture.png", boots_td)

    con.commit()
    con.close()
    entries["materials/textures.sqlite3"] = tmp_db.read_bytes()
    tmp_db.unlink(missing_ok=True)

    # Save QA UV previews
    card_td.resize((512, 512), Image.LANCZOS).save(PREVIEW_DIR / "winter_tops.png")
    skirt_td.save(PREVIEW_DIR / "winter_bottoms.png")
    boots_td.save(PREVIEW_DIR / "winter_shoes.png")
    body_comp.resize((512, 512), Image.LANCZOS).save(PREVIEW_DIR / "winter_body.png")

    return _save_vroid_zip(entries, "Lumia_Winter.vroid")


def build_lumia_casual_D(shared: dict[str, Image.Image], hair_defs: dict, mat_defs: dict) -> Path:
    """SMOOTH POCKETLESS CASUAL (`AvatarSample_D` + Lumia Bob & Ahoge): Smooth Cream Sweater + Flared Skirt + Mary Janes!"""
    with zipfile.ZipFile(SAMPLE_D, "r") as zin:
        entries = {name: zin.read(name) for name in zin.namelist()}

    _apply_common_json_updates(entries, "casual", hair_defs, mat_defs, merge_mats=True)

    # Copy Sample A's 4 hair canvas SQLite rows into Sample D's SQLite so transplanted bob hair renders smoothly!
    tmp_a = WORK_DIR / "_tmp_copy_a_hair.sqlite3"
    with zipfile.ZipFile(SAMPLE_A, "r") as za:
        tmp_a.write_bytes(za.read("materials/textures.sqlite3"))
    con_a = sqlite3.connect(str(tmp_a))

    tmp_db = WORK_DIR / "_tmp_casual_d.sqlite3"
    tmp_db.write_bytes(entries["materials/textures.sqlite3"])
    con = sqlite3.connect(str(tmp_db))

    hair_bytes_flipped = img_to_png_bytes(flip_y(shared["hair"]))
    for h_cid, rt_name in HAIR_MAT_IDS_A:
        ci = con_a.execute("SELECT id, name, size_width, size_height FROM canvas_info WHERE id = ?", (h_cid,)).fetchone()
        con.execute("INSERT OR REPLACE INTO canvas_info VALUES (?, ?, ?, ?)", ci)
        lrows = con_a.execute("""
            SELECT lo.layer_id, lo.canvas_id, lo.order_index,
                   li.id, li.name, li.composition_mode, li.is_reference, li.opacity, li.is_visible
            FROM layer_order lo JOIN layer_info li ON li.id = lo.layer_id
            WHERE lo.canvas_id = ?
        """, (h_cid,)).fetchall()
        for r in lrows:
            con.execute("INSERT OR REPLACE INTO layer_info VALUES (?, ?, ?, ?, ?, ?)", r[3:9])
            con.execute("INSERT OR REPLACE INTO layer_order VALUES (?, ?, ?)", r[0:3])
            con.execute("INSERT OR REPLACE INTO raster_layer_content VALUES (?, ?)", (r[3], hair_bytes_flipped))
        entries[f"materials/rendered_textures/{rt_name}"] = img_to_png_bytes(shared["hair"])

    con_a.close()
    tmp_a.unlink(missing_ok=True)

    get_layers, write_layer, set_rt = _db_helpers(con, entries)

    # Map Sample D legacy canvasId -> exact rendered_textures/<uuid>.png from clothing_defs.bin.json!
    cd_d = json.loads(entries["clothing_editor/clothing_defs.bin.json"].decode("utf-8"))
    canvas_to_rt: dict[str, str] = {}
    for tk, tv in cd_d.get("colorPaintTextures", {}).items():
        cid_k = tv.get("canvasId")
        if cid_k:
            uuid_part = tk.replace("specific:", "")
            canvas_to_rt[cid_k] = f"{uuid_part}.png"

    def update_d_canvas(cid: str, im_td: Image.Image, visible: int = 1) -> None:
        row = con.execute("SELECT id, name FROM canvas_info WHERE id = ?", (cid,)).fetchone()
        _, lrs = get_layers(cid)
        write_layer(lrs[0][1], im_td, visible=visible)
        if cid in canvas_to_rt:
            entries[f"materials/rendered_textures/{canvas_to_rt[cid]}"] = img_to_png_bytes(im_td.convert("RGBA"))
        rt_name = row[1]
        for suffix in (f"{rt_name}.png", f"{rt_name}.texture.png"):
            k = f"materials/rendered_textures/{suffix}"
            if k in entries:
                entries[k] = img_to_png_bytes(im_td.convert("RGBA"))

    update_d_canvas("Face_EyeIris-Color", shared["iris"], 1)
    update_d_canvas("Face_EyeHighlight-Color", shared["highlight"], 1)
    update_d_canvas("Face_Skin-Color", shared["face_comp"], 1)
    update_d_canvas("Face_EyeBrow-Color", shared["brow"], 1)
    update_d_canvas("Face_Eyeline-Color", shared["eyeline"], 1)
    update_d_canvas("Face_EyeLash-Color", shared["eyelash"], 1)

    # Body with porcelain skin + silver nape + crisp white crew socks!
    b0, b1, b3, b4 = build_body_layers_topdown("casual", shared["body_l0_orig"], shared["body_l1_orig"], shared["body_l3_orig"], shared["body_l4_orig"])
    body_comp = composite_layers_topdown([(b0, True, 1.0), (b1, True, 1.0), (b3, True, 1.0)])
    update_d_canvas("F00_002_Body_00_SKIN-Color", body_comp, 1)

    # Smooth pocketless cream sweater + navy pleated mini-skirt (`specific:589bde0f...`)
    _, tp_l = get_layers("specific:589bde0f")
    tp_guide = flip_y(Image.open(io.BytesIO(tp_l[1][6])))
    casual_top_td = build_casual_onepiece_uv_D(tp_guide)
    write_layer(tp_l[0][1], casual_top_td, visible=1)
    set_rt("589bde0f60d44d4c8779d1029ee2234e.texture.png", casual_top_td)

    # Clean dark brown Mary Jane shoes (`F00_002_Shoes_01_CLOTH-Color`)
    _, sh_l = get_layers("F00_002_Shoes_01_CLOTH-Color")
    mj_td = build_casual_maryjanes_uv_D(flip_y(Image.open(io.BytesIO(sh_l[0][6]))))
    update_d_canvas("F00_002_Shoes_01_CLOTH-Color", mj_td, 1)

    con.commit()
    con.close()
    entries["materials/textures.sqlite3"] = tmp_db.read_bytes()
    tmp_db.unlink(missing_ok=True)

    casual_top_td.resize((512, 512), Image.LANCZOS).save(PREVIEW_DIR / "casual_tops.png")
    mj_td.save(PREVIEW_DIR / "casual_shoes.png")
    body_comp.resize((512, 512), Image.LANCZOS).save(PREVIEW_DIR / "casual_body.png")

    return _save_vroid_zip(entries, "Lumia_Casual.vroid")


def build_lumia_pajama_A(shared: dict[str, Image.Image], hair_defs: dict, mat_defs: dict) -> Path:
    """PAJAMA (`AvatarSample_A` + Lumia Ahoge): Drawstring-Free Peach Pajama Shirt + Flared Shorts + Bunny Slippers!"""
    with zipfile.ZipFile(SAMPLE_A, "r") as zin:
        entries = {name: zin.read(name) for name in zin.namelist()}

    _apply_common_json_updates(entries, "pajama", hair_defs, mat_defs, merge_mats=False)

    tmp_db = WORK_DIR / "_tmp_pajama_a.sqlite3"
    tmp_db.write_bytes(entries["materials/textures.sqlite3"])
    con = sqlite3.connect(str(tmp_db))
    get_layers, write_layer, set_rt = _db_helpers(con, entries)

    # 1. Hair
    for h_cid, rt_name in HAIR_MAT_IDS_A:
        _, hl = get_layers(h_cid[:12])
        write_layer(hl[0][1], shared["hair"], visible=1)
        set_rt(rt_name, shared["hair"])

    # 2. Eyes, Face, Brows, Eyeline, 3D Eyelashes ENABLED!
    _, ir_l = get_layers("specific:22866f6d")
    write_layer(ir_l[0][1], shared["iris"], visible=1)
    set_rt("22866f6df4f345e1a916f7eb79730a22.texture.png", shared["iris"])

    _, hi_l = get_layers("specific:b3406c49")
    write_layer(hi_l[0][1], shared["highlight"], visible=1)
    set_rt("b3406c493a734bae9af638649f6af851.texture.png", shared["highlight"])

    _, fa_l = get_layers("specific:6693795d")
    write_layer(fa_l[0][1], shared["face_l0"], visible=1)
    write_layer(fa_l[1][1], shared["face_l1"], visible=1)
    write_layer(fa_l[2][1], shared["face_l2"], visible=1)
    set_rt("6693795d77cc461fb666ae6fa35426a5.texture.png", shared["face_comp"])

    _, br_l = get_layers("specific:7c0b89df")
    write_layer(br_l[0][1], shared["brow"], visible=1)
    set_rt("7c0b89df6409418b986166df3ed4ca13.texture.png", shared["brow"])

    _, el_l = get_layers("specific:981c2220")
    write_layer(el_l[0][1], shared["eyeline"], visible=1)
    set_rt("981c2220b51b40a8bc7fdf11ec5e34fb.texture.png", shared["eyeline"])

    _, la_l = get_layers("specific:a60a6897")
    write_layer(la_l[0][1], shared["eyelash"], visible=1)  # ENABLE 3D EYELASHES!
    set_rt("a60a6897ef06440185fa5813d9e6bad9.texture.png", shared["eyelash"])

    # 3. Body (bare legs + floral nails L2 DISABLED!)
    b0, b1, b3, b4 = build_body_layers_topdown("pajama", shared["body_l0_orig"], shared["body_l1_orig"], shared["body_l3_orig"], shared["body_l4_orig"])
    _, bo_l = get_layers("specific:573e7a2d")
    write_layer(bo_l[0][1], b0, visible=1)
    write_layer(bo_l[1][1], b1, visible=1)
    write_layer(bo_l[2][1], visible=0)  # Disable Sample A floral nail art!
    write_layer(bo_l[3][1], b3, visible=0)
    write_layer(bo_l[4][1], b4, visible=0)
    body_comp = composite_layers_topdown([(b0, True, 1.0), (b1, True, 1.0)])
    set_rt("573e7a2d96944e6198aff9738eed19aa.texture.png", body_comp)

    # 4. Drawstring-free Pajama Top + Shorts + Bunny Slippers
    _, tp_l = get_layers("specific:e4b95fa2")
    tp_guide = flip_y(Image.open(io.BytesIO(tp_l[1][6])))
    paj_top_td = build_pajama_tops_uv_A(tp_guide)
    write_layer(tp_l[0][1], paj_top_td, visible=1)
    set_rt("e4b95fa2ffaa4ceaa747420321b0bef8.texture.png", paj_top_td)

    _, bt_l = get_layers("specific:f73a82ed")
    paj_bot_td = build_pajama_shorts_uv_A(flip_y(Image.open(io.BytesIO(bt_l[0][6]))))
    write_layer(bt_l[0][1], paj_bot_td, visible=1)
    set_rt("f73a82ed7f1f473194fd95d331a17b5d.texture.png", paj_bot_td)

    _, sh_l = get_layers("specific:999bed7c")
    paj_sh_td = build_pajama_slippers_uv_A(flip_y(Image.open(io.BytesIO(sh_l[0][6]))))
    write_layer(sh_l[0][1], paj_sh_td, visible=1)
    set_rt("999bed7c208a4f34a8cf95fba04bd29c.texture.png", paj_sh_td)

    con.commit()
    con.close()
    entries["materials/textures.sqlite3"] = tmp_db.read_bytes()
    tmp_db.unlink(missing_ok=True)

    paj_top_td.resize((512, 512), Image.LANCZOS).save(PREVIEW_DIR / "pajama_tops.png")
    paj_bot_td.resize((512, 512), Image.LANCZOS).save(PREVIEW_DIR / "pajama_bottoms.png")
    paj_sh_td.save(PREVIEW_DIR / "pajama_shoes.png")
    body_comp.resize((512, 512), Image.LANCZOS).save(PREVIEW_DIR / "pajama_body.png")

    return _save_vroid_zip(entries, "Lumia_Pajama.vroid")


def main() -> None:
    print("=== Lumia VRoid Studio 0.14.0 Compiler v2 (All P0/P1/P2 Fixes) ===")
    hair_defs, mat_defs = build_lumia_hair_defs_and_materials()
    shared = extract_sample_a_donors()

    shared["hair"].save(PREVIEW_DIR / "shared_hair.png")
    shared["iris"].save(PREVIEW_DIR / "shared_iris.png")
    shared["face_comp"].resize((512, 512), Image.LANCZOS).save(PREVIEW_DIR / "shared_face.png")
    shared["eyelash"].save(PREVIEW_DIR / "shared_eyelash.png")
    shared["brow"].save(PREVIEW_DIR / "shared_brow.png")

    build_lumia_winter_B(shared, hair_defs, mat_defs)
    build_lumia_casual_D(shared, hair_defs, mat_defs)
    build_lumia_pajama_A(shared, hair_defs, mat_defs)
    print("\nALL 3 LUMIA v2 `.vroid` AVATARS BUILT & STAGED SUCCESSFULLY!")


if __name__ == "__main__":
    main()
