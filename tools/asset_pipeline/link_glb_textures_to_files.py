"""把 GLB 内嵌的贴图改成外链文件引用（`images[i].uri`）。

背景
----
Blender 的 glTF 导出器只在 `GLTF_SEPARATE` 模式下写外链贴图；`GLB` 一律内嵌。
项目里 5m 地砖这类要在编辑器里换贴图、又不能把 1MB 贴图焊进 GLB 的资产，
需要一个「导出内嵌 → 转成外链」的后处理。

本脚本做的事（只动贴图，不动几何/材质连接）：
1. 读 GLB 的两个 chunk；
2. 凡是带 `bufferView` 的 image，改写为 `uri: <texture_dir>/<image.name>.png`；
3. 丢掉这些 image 专用的 bufferView 与对应的 BIN 字节，重算剩余 bufferView 的
   byteOffset，并同步 accessors 的 bufferView 索引；
4. 重新打包 GLB（JSON 与 BIN 都按 4 字节对齐）。

用法
----
    python tools/asset_pipeline/link_glb_textures_to_files.py <file.glb> [--texture-dir textures]

`--texture-dir` 是相对 GLB 所在目录的子路径，默认 `textures`。
贴图文件必须已存在于该目录，名字与 GLB 里 image 的 `name` 一致（不带扩展名）。
"""

from __future__ import annotations

import argparse
import json
import struct
import sys
from pathlib import Path

GLB_MAGIC = 0x46546C67
CHUNK_JSON = 0x4E4F534A
CHUNK_BIN = 0x004E4942


def read_glb(path: Path) -> tuple[dict, bytes]:
    data = path.read_bytes()
    magic, _version, _length = struct.unpack("<III", data[:12])
    if magic != GLB_MAGIC:
        raise SystemExit(f"{path} 不是 GLB（magic 不符）")
    offset = 12
    doc: dict | None = None
    binary = b""
    while offset < len(data):
        chunk_length, chunk_type = struct.unpack("<II", data[offset:offset + 8])
        payload = data[offset + 8:offset + 8 + chunk_length]
        if chunk_type == CHUNK_JSON:
            doc = json.loads(payload.decode("utf-8"))
        elif chunk_type == CHUNK_BIN:
            binary = payload
        offset += 8 + chunk_length
    if doc is None:
        raise SystemExit(f"{path} 缺少 JSON chunk")
    return doc, binary


def write_glb(path: Path, doc: dict, binary: bytes) -> None:
    json_bytes = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    json_bytes += b" " * ((4 - len(json_bytes) % 4) % 4)
    binary = binary + b"\x00" * ((4 - len(binary) % 4) % 4)
    total = 12 + 8 + len(json_bytes) + (8 + len(binary) if binary else 0)
    out = bytearray()
    out += struct.pack("<III", GLB_MAGIC, 2, total)
    out += struct.pack("<II", len(json_bytes), CHUNK_JSON)
    out += json_bytes
    if binary:
        out += struct.pack("<II", len(binary), CHUNK_BIN)
        out += binary
    path.write_bytes(bytes(out))


def externalize(path: Path, texture_dir: str) -> dict:
    doc, binary = read_glb(path)
    images = doc.get("images") or []
    embedded = [index for index, image in enumerate(images) if "bufferView" in image]
    if not embedded:
        return {"glb": path.as_posix(), "changed": False, "reason": "no_embedded_images"}

    dropped_views = {images[i]["bufferView"] for i in embedded}
    missing: list[str] = []
    for index in embedded:
        name = images[index].get("name") or f"image_{index}"
        uri = f"{texture_dir}/{name}.png"
        if not (path.parent / uri).is_file():
            missing.append(uri)
        images[index] = {
            "mimeType": images[index].get("mimeType", "image/png"),
            "name": name,
            "uri": uri,
        }
    if missing:
        raise SystemExit("外链贴图文件缺失: " + ", ".join(missing))

    # 重排剩余 bufferView，并重建 BIN
    buffer_views = doc.get("bufferViews") or []
    keep = [index for index in range(len(buffer_views)) if index not in dropped_views]
    remap = {old: new for new, old in enumerate(keep)}
    new_binary = bytearray()
    new_views: list[dict] = []
    for old in keep:
        view = dict(buffer_views[old])
        start = view.get("byteOffset", 0)
        length = view["byteLength"]
        payload = binary[start:start + length]
        while len(new_binary) % 4:
            new_binary.append(0)
        view["byteOffset"] = len(new_binary)
        view["byteLength"] = len(payload)
        new_binary += payload
        new_views.append(view)
    doc["bufferViews"] = new_views
    doc["buffers"] = [{"byteLength": len(new_binary)}]

    for accessor in doc.get("accessors", []):
        if "bufferView" in accessor:
            accessor["bufferView"] = remap[accessor["bufferView"]]

    write_glb(path, doc, bytes(new_binary))
    return {
        "glb": path.as_posix(),
        "changed": True,
        "externalized": [images[i]["uri"] for i in embedded],
        "bytes_after": path.stat().st_size,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("glb", nargs="+")
    parser.add_argument("--texture-dir", default="textures")
    args = parser.parse_args()
    for raw in args.glb:
        print(json.dumps(externalize(Path(raw).resolve(), args.texture_dir), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
