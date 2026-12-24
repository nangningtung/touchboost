#!/usr/bin/env python3
"""Build the TouchBoost A50 KernelSU module zip with Unix permissions."""

import hashlib
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
OUT = ROOT.parent / "dist" / "TouchBoost-A50-v1.0.0.zip"

# Zip-root layout: mode is the Unix permission bits stored in external_attr.
FILES = {
    "module.prop": 0o644,
    "post-fs-data.sh": 0o755,
    "service.sh": 0o755,
    "customize.sh": 0o755,
    "uninstall.sh": 0o755,
    "README.md": 0o644,
}


def build() -> Path:
    missing = [name for name in FILES if not (ROOT / name).is_file()]
    if missing:
        raise FileNotFoundError("Missing module files: " + ", ".join(missing))

    sources = {}
    for name in FILES:
        data = (ROOT / name).read_bytes()
        if b"\r\n" in data:
            raise ValueError(f"CRLF line endings are not allowed: {name}")
        sources[name] = data

    OUT.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(OUT, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for name, mode in FILES.items():
            info = zipfile.ZipInfo(name, date_time=(2026, 12, 24, 0, 0, 0))
            info.external_attr = (mode & 0xFFFF) << 16
            info.create_system = 3
            info.compress_type = zipfile.ZIP_DEFLATED
            zf.writestr(info, sources[name])

    data = OUT.read_bytes()
    with zipfile.ZipFile(OUT) as zf:
        infos = zf.infolist()
        names = [i.filename for i in infos]
        if names != list(FILES):
            raise ValueError(f"Unexpected zip entries: {names}")
        for info in infos:
            expected_mode = FILES[info.filename]
            mode = (info.external_attr >> 16) & 0o777
            if mode != expected_mode:
                raise ValueError(f"Unexpected mode for {info.filename}: {oct(mode)}")
            if info.create_system != 3:
                raise ValueError(f"Unexpected create_system for {info.filename}")
            content = zf.read(info.filename)
            if b"\r\n" in content:
                raise ValueError(f"CRLF in zipped file: {info.filename}")
            if content != sources[info.filename]:
                raise ValueError(f"Zipped bytes differ from disk: {info.filename}")

    print(f"Verified {len(FILES)} zip-root entries; permissions, LF, bytes match disk")
    print(f"Built {OUT} ({len(data)} bytes)")
    print(f"sha256: {hashlib.sha256(data).hexdigest()}")
    return OUT


if __name__ == "__main__":
    build()
