#!/usr/bin/env python3
import argparse
import gzip
from pathlib import Path


SUFFIXES = {".js", ".wasm", ".ttf", ".otf", ".css", ".json"}


def compress_web(root: Path) -> None:
    if not root.is_dir():
        raise ValueError(f"Build directory does not exist: {root}")

    count = 0
    original_total = 0
    compressed_total = 0
    for source in sorted(root.rglob("*")):
        if source.is_symlink() or not source.is_file() or source.suffix not in SUFFIXES:
            continue
        target = source.with_name(source.name + ".gz")
        data = source.read_bytes()
        packed = gzip.compress(data, compresslevel=9, mtime=0) if len(data) >= 1024 else b""
        if packed and len(packed) < len(data):
            target.write_bytes(packed)
            count += 1
            original_total += len(data)
            compressed_total += len(packed)
            print(f"{source.relative_to(root)}: {len(data):,} -> {len(packed):,} bytes")
        else:
            target.unlink(missing_ok=True)

    for target in root.rglob("*.gz"):
        source = target.with_suffix("")
        if source.suffix in SUFFIXES and not source.is_file():
            target.unlink()

    saved = original_total - compressed_total
    percent = saved / original_total * 100 if original_total else 0
    print(f"gzip: {count} files, {original_total:,} -> {compressed_total:,} bytes "
          f"(saved {percent:.1f}%)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Precompress Flutter web assets for Drogon.")
    parser.add_argument("directory", type=Path)
    compress_web(parser.parse_args().directory.resolve())
