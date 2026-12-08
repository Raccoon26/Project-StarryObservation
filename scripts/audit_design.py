"""Validate the committed, noninterlaced RGB design PNGs and their manifest."""
import json
from pathlib import Path
import re
import struct
import zlib

ROOT = Path(__file__).resolve().parents[1]
DESIGN = ROOT / "design"
TABS = ["home", "sky", "capture", "encyclopedia", "records"]
LABELS = ["ホーム", "星図", "撮影", "図鑑", "記録"]


def require(condition, message):
    if not condition:
        raise ValueError(message)


def png_dimensions(path):
    with path.open("rb") as image:
        require(image.read(8) == b"\x89PNG\r\n\x1a\n", f"{path}: PNG signature")
        size = None
        decoder = zlib.decompressobj()
        decoded = bytearray()
        while True:
            header = image.read(8)
            require(len(header) == 8, f"{path}: missing or truncated chunk")
            length, kind = struct.unpack(">I4s", header)
            data, checksum = image.read(length), image.read(4)
            require(len(data) == length and len(checksum) == 4, f"{path}: truncated chunk data")
            require(zlib.crc32(kind + data) == int.from_bytes(checksum, "big"), f"{path}: CRC for {kind!r}")
            if size is None:
                require(kind == b"IHDR" and length == 13, f"{path}: missing IHDR")
                width, height, depth, color, compress, filter_mode, interlace = struct.unpack(">IIBBBBB", data)
                require(width > 0 and height > 0, f"{path}: dimensions")
                require((depth, color, compress, filter_mode, interlace) == (8, 2, 0, 0, 0),
                        f"{path}: expected noninterlaced RGB8 design art")
                size = width, height
            elif kind == b"IDAT":
                decoded.extend(decoder.decompress(data))
            elif kind == b"IEND":
                require(length == 0 and not image.read(1), f"{path}: IEND")
                break
    stride = 3 * width + 1
    require(decoder.eof and not decoder.unused_data and len(decoded) == stride * height,
            f"{path}: invalid compressed scanlines")
    require(all(mode <= 4 for mode in decoded[::stride]), f"{path}: invalid row filter")
    return size


def audit():
    files = {str(p.relative_to(ROOT)): png_dimensions(p) for p in sorted(DESIGN.rglob("*.png"))}
    manifest = json.loads((DESIGN / "DESIGN-05_MANIFEST.json").read_text())
    screens = manifest["screens"]
    screen_paths = {entry["path"] for entry in screens}
    expected = {p for p in files if re.fullmatch(r"design/reference/(0[1-9]|1[0-9]|2[0-4])[a-c]?_.*\.png", p)}
    expected.discard("design/reference/12_observation_plan_draft.png")
    require(len(screens) == manifest["screen_count"] == len(screen_paths) == 27, "DESIGN-05 screen count")
    require(screen_paths == expected, "DESIGN-05 screen paths")
    for entry in screens + [manifest["icon"]]:
        require(files.get(entry["path"]) == tuple(entry["pixels"]), f"Manifest mismatch: {entry['path']}")
    for name, dimensions in {
        "25_remove_ads": (1290, 2796), "26_purchase_restore": (1290, 2796),
        "27_home_with_banner": (863, 1966), "28_home_ad_free": (863, 1822),
    }.items():
        require(files.get(f"design/reference/{name}.png") == dimensions, f"DESIGN-06 dimensions: {name}")
    tokens = json.loads((DESIGN / "DESIGN_TOKENS.json").read_text())
    require(tokens["schemaVersion"] == 1, "Token schema")
    require(tokens["navigation"]["tabs"] == TABS and tokens["navigation"]["jaLabels"] == LABELS, "Tab tokens")
    require(tokens["controls"]["minimumHitTarget"] >= 44 and tokens["controls"]["gloveModeMinimumHitTarget"] >= 56,
            "Hit target tokens")
    for name, palette in tokens["colors"].items():
        require(all(re.fullmatch(r"#[0-9a-fA-F]{6}", color) for color in palette.values()), f"Invalid {name} colors")
    roles = tokens["colors"]
    require(roles["dark"].keys() == roles["nightRed"].keys(), "Dark and night color roles differ")
    monetization = tokens["monetization"]
    require(monetization["bannerEligibleRoutes"] == ["home", "encyclopediaList", "recordsList"], "Banner allowlist")
    require(all(monetization[k] for k in ("sharedContentTree", "collapseAdOnlySpacing", "preserveContentAndHitTargets")),
            "Rev.1 banner contract")
    require(monetization["minimumNoninteractiveSeparationPt"] >= 8, "Banner separation")
    for path, (width, height) in files.items():
        print(f"{width:4} × {height:<4} {path}")
    print(f"PASS: {len(files)} PNGs, {len(screen_paths)} DESIGN-05 screen paths, DESIGN-06 dimensions and shared tokens")


if __name__ == "__main__":
    audit()
