#!/usr/bin/env python3
"""
make_passes.py — C7 pass-variant generator (stdlib only).

Reads  ../demo-fixtures.json (relative to this script → repo root).
Writes three .pass bundles + .pkpass zips under ../passes/.

C7 variants:
  ticket-owned      live QR, no status header
  ticket-listed     live QR, Status: Listed for resale
  ticket-transferred no barcode, Status: Transferred, dimmed strip
"""

import hashlib
import json
import os
import struct
import sys
import zipfile
import zlib
from binascii import crc32
from pathlib import Path

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT   = SCRIPT_DIR.parent
FIXTURES    = REPO_ROOT / "demo-fixtures.json"
PASSES_DIR  = REPO_ROOT / "passes"
CERTS_DIR   = REPO_ROOT / "certs"

# ---------------------------------------------------------------------------
# Minimal pure-Python PNG encoder (IHDR + IDAT + IEND, RGB, filter-byte-0)
# ponytail: no Pillow; zlib scanlines are enough for placeholder art
# ---------------------------------------------------------------------------
def _chunk(tag: bytes, data: bytes) -> bytes:
    length = struct.pack(">I", len(data))
    body   = tag + data
    chk    = struct.pack(">I", crc32(body) & 0xFFFFFFFF)
    return length + body + chk

def write_png(path: Path, w: int, h: int, rgb: tuple[int, int, int]) -> None:
    sig   = b"\x89PNG\r\n\x1a\n"
    ihdr  = _chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    r, g, b_ = rgb
    row   = bytes([0] + [r, g, b_] * w)   # filter byte 0 per row
    raw   = row * h
    idat  = _chunk(b"IDAT", zlib.compress(raw, 6))
    iend  = _chunk(b"IEND", b"")
    path.write_bytes(sig + ihdr + idat + iend)

def _verify_png_sig(path: Path) -> None:
    assert path.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n", f"bad PNG sig: {path}"

# ---------------------------------------------------------------------------
# pass.json builder
# ---------------------------------------------------------------------------
PASS_TYPE_ID  = "pass.com.pablo.walletdemo.resale"   # placeholder — needs real cert
TEAM_ID       = "ABCDE12345"                          # placeholder
ORG_NAME      = "UCP Resale Demo"

FG   = "rgb(255,255,255)"
BG   = "rgb(24,24,27)"
BG_DIM = "rgb(60,60,66)"   # transferred variant
LBL  = "rgb(200,200,205)"

def _pass_json(t: dict, variant: str) -> dict:
    """Build pass.json dict for a given variant: owned | listed | transferred."""
    base = {
        "formatVersion": 1,
        "passTypeIdentifier": PASS_TYPE_ID,
        "teamIdentifier": TEAM_ID,
        "organizationName": ORG_NAME,
        "serialNumber": t["ticketId"],
        "description": t["eventName"],
        "relevantDate": t["eventDate"],
        "foregroundColor": FG,
        "backgroundColor": BG_DIM if variant == "transferred" else BG,
        "labelColor": LBL,
    }

    if variant in ("owned", "listed"):
        base["barcodes"] = [
            {"format": "PKBarcodeFormatQR",
             "message": t["barcodeRef"],
             "messageEncoding": "iso-8859-1"},
        ]
    # transferred → no barcodes key at all

    header_fields: list[dict] = []
    if variant == "listed":
        header_fields = [{"key": "status", "label": "Status", "value": "Listed for resale"}]
    elif variant == "transferred":
        header_fields = [{"key": "status", "label": "Status", "value": "Transferred"}]

    base["eventTicket"] = {
        "headerFields":    header_fields,
        "primaryFields":   [{"key": "event",  "label": "EVENT", "value": t["eventName"]}],
        "secondaryFields": [
            {"key": "venue", "label": "VENUE", "value": t["venue"]},
            {"key": "date",  "label": "DATE",  "value": t["eventDate"]},
        ],
        "auxiliaryFields": [{"key": "seat", "label": "SEAT", "value": t["seat"]}],
        "backFields":      [{"key": "ref",  "label": "Reference", "value": t["barcodeRef"]}],
    }

    return base

# ---------------------------------------------------------------------------
# Asset definitions
# ---------------------------------------------------------------------------
# ponytail: solid-color placeholder art — real art is P7/Pablo's job
STRIP_NORMAL = (24, 90, 180)   # blue-ish strip for owned/listed
STRIP_DIM    = (40, 40, 48)    # dark strip for transferred

ASSETS = [
    ("icon.png",     29,   29),
    ("icon@2x.png",  58,   58),
    ("icon@3x.png",  87,   87),
    ("logo.png",     160,  50),
    ("logo@2x.png",  320, 100),
    ("strip.png",    375,  98),
    ("strip@2x.png", 750, 196),
    ("strip@3x.png", 1125, 294),
]

ICON_COLOR = (200, 40, 40)   # same red for all variants

def _write_assets(bundle_dir: Path, variant: str) -> None:
    strip_rgb = STRIP_DIM if variant == "transferred" else STRIP_NORMAL
    for fname, w, h in ASSETS:
        rgb = strip_rgb if fname.startswith("strip") else ICON_COLOR
        p = bundle_dir / fname
        write_png(p, w, h, rgb)
        _verify_png_sig(p)

# ---------------------------------------------------------------------------
# manifest.json (SHA-1 of every file except manifest.json and signature)
# ---------------------------------------------------------------------------
def _sha1(path: Path) -> str:
    return hashlib.sha1(path.read_bytes()).hexdigest()

def _write_manifest(bundle_dir: Path) -> None:
    skip = {"manifest.json", "signature"}
    files = sorted(p.name for p in bundle_dir.iterdir() if p.name not in skip)
    manifest = {name: _sha1(bundle_dir / name) for name in files}
    (bundle_dir / "manifest.json").write_text(json.dumps(manifest, sort_keys=True, indent=2))

# ---------------------------------------------------------------------------
# Optional signing (shells out to openssl — mirrors build-pass.sh)
# ---------------------------------------------------------------------------
def _sign_or_print(bundle_dir: Path, pkpass_path: Path) -> None:
    cert  = CERTS_DIR / "passcert.pem"
    key   = CERTS_DIR / "passkey.pem"
    wwdr  = CERTS_DIR / "wwdr.pem"
    if cert.exists() and key.exists() and wwdr.exists():
        import subprocess
        sig = bundle_dir / "signature"
        subprocess.run([
            "openssl", "smime", "-binary", "-sign",
            "-signer", str(cert), "-inkey", str(key),
            "-certfile", str(wwdr),
            "-in", str(bundle_dir / "manifest.json"),
            "-out", str(sig), "-outform", "DER",
        ], check=True)
        print(f"  signed  → {sig}")
    else:
        # Print copy-pasteable command for Pablo
        rel = os.path.relpath(bundle_dir, REPO_ROOT)
        out = os.path.relpath(pkpass_path, REPO_ROOT)
        print(f"""
  UNSIGNED — to sign and repackage '{out}':
    cd {REPO_ROOT}
    openssl smime -binary -sign \\
      -signer certs/passcert.pem \\
      -inkey  certs/passkey.pem  \\
      -certfile certs/wwdr.pem   \\
      -in  {rel}/manifest.json \\
      -out {rel}/signature -outform DER
    cd {rel} && zip -r ../{pkpass_path.name} . && cd -
""")

# ---------------------------------------------------------------------------
# Build one variant
# ---------------------------------------------------------------------------
def _build_variant(t: dict, variant: str) -> Path:
    name       = f"ticket-{variant}"
    bundle_dir = PASSES_DIR / f"{name}.pass"
    pkpass     = PASSES_DIR / f"{name}.pkpass"

    bundle_dir.mkdir(parents=True, exist_ok=True)

    # 1. pass.json
    (bundle_dir / "pass.json").write_text(
        json.dumps(_pass_json(t, variant), indent=2)
    )

    # 2. PNG assets
    _write_assets(bundle_dir, variant)

    # 3. manifest.json
    _write_manifest(bundle_dir)

    # 4. sign (or print command)
    _sign_or_print(bundle_dir, pkpass)

    # 5. zip to .pkpass (files at archive root, not nested)
    with zipfile.ZipFile(pkpass, "w", zipfile.ZIP_DEFLATED) as zf:
        for p in sorted(bundle_dir.iterdir()):
            zf.write(p, p.name)

    print(f"  built   → {pkpass.relative_to(REPO_ROOT)}")
    return bundle_dir

# ---------------------------------------------------------------------------
# Self-check
# ---------------------------------------------------------------------------
def _self_check(fixtures_ticket: dict, bundle_dirs: dict[str, Path]) -> None:
    errors = []
    t = fixtures_ticket

    for variant, bd in bundle_dirs.items():
        pj = json.loads((bd / "pass.json").read_text())
        mj = json.loads((bd / "manifest.json").read_text())

        # 1. manifest SHA-1 round-trip
        for fname, expected_sha in mj.items():
            actual = _sha1(bd / fname)
            if actual != expected_sha:
                errors.append(f"{variant}: SHA-1 mismatch for {fname}")

        # 2. serialNumber == ticketId
        if pj["serialNumber"] != t["ticketId"]:
            errors.append(f"{variant}: serialNumber {pj['serialNumber']!r} != ticketId {t['ticketId']!r}")

        # 3. barcodes presence
        has_barcode = "barcodes" in pj
        if variant in ("owned", "listed") and not has_barcode:
            errors.append(f"{variant}: missing barcodes")
        if variant == "transferred" and has_barcode:
            errors.append("transferred: barcodes must be absent")

        # 4. Status header
        headers = {f["key"]: f["value"] for f in pj["eventTicket"].get("headerFields", [])}
        if variant == "listed" and headers.get("status") != "Listed for resale":
            errors.append(f"listed: wrong/missing Status header: {headers}")
        if variant == "transferred" and headers.get("status") != "Transferred":
            errors.append(f"transferred: wrong/missing Status header: {headers}")
        if variant == "owned" and "status" in headers:
            errors.append(f"owned: unexpected Status header: {headers}")

    if errors:
        for e in errors:
            print(f"FAIL: {e}", file=sys.stderr)
        sys.exit(1)

    print("SELF-CHECK PASS")

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
def main() -> None:
    fixtures = json.loads(FIXTURES.read_text())
    t = fixtures["ticket"]

    print(f"fixtures → ticketId={t['ticketId']}  event={t['eventName']!r}")

    PASSES_DIR.mkdir(parents=True, exist_ok=True)

    bundle_dirs: dict[str, Path] = {}
    for variant in ("owned", "listed", "transferred"):
        print(f"\n[{variant}]")
        bundle_dirs[variant] = _build_variant(t, variant)

    print()
    _self_check(t, bundle_dirs)

if __name__ == "__main__":
    main()
