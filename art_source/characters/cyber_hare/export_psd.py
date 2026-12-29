"""Export a bottom-to-top stack of RGBA pixel parts for Cubism PSD import."""

from itertools import groupby
from pathlib import Path
from struct import pack

from PIL import Image, ImageCms


SCALE = 8


def _block(data: bytes) -> bytes:
    return pack(">I", len(data)) + data


def _packbits(image: Image.Image) -> bytes:
    """Scale using nearest-neighbour replication while encoding PSD scanlines."""
    lengths = bytearray()
    pixels = bytearray()
    for channel in image.split():
        data = channel.tobytes()
        for start in range(0, len(data), image.width):
            row = bytearray()
            for value, run in groupby(data[start:start + image.width]):
                # PackBits repeated-value packets contain 2..128 bytes. Each
                # original pixel expands to eight, so no literal packets occur.
                count = len(list(run)) * SCALE
                while count:
                    size = min(count, 128)
                    row.extend((257 - size, value))
                    count -= size
            lengths.extend(pack(">H", len(row)) * SCALE)
            pixels.extend(row * SCALE)
    return pack(">H", 1) + lengths + pixels


def _srgb_resource() -> bytes:
    profile = ImageCms.ImageCmsProfile(ImageCms.createProfile("sRGB")).tobytes()
    # LittleCMS stamps profiles with the current time. Keep re-exports stable.
    profile = profile[:24] + pack(">6H", 2000, 1, 1, 0, 0, 0) + profile[36:]
    return pack(">4sH2x", b"8BIM", 1039) + _block(profile)


def write_psd(path: Path, layers: list[tuple[str, Image.Image]]) -> None:
    """Write RGB/8 PSD with transparency, separate visible parts and preview."""
    if not layers:
        raise ValueError("At least one part is required")
    merged = Image.new("RGBA", layers[0][1].size)
    records = bytearray()
    pixels = bytearray()
    names = set()
    for index, (name, image) in enumerate(layers, 1):
        if image.size != merged.size or image.mode != "RGBA":
            raise ValueError(f"{name}: all parts must be RGBA on the same canvas")
        if not name.isascii() or not name.strip() or len(name) > 255:
            raise ValueError(f"Expected a short ASCII part name, got {name!r}")
        base = name
        suffix = 2
        while name.casefold() in names:
            tag = f"_{suffix}"
            name = base[:255 - len(tag)] + tag
            suffix += 1
        names.add(name.casefold())

        merged.alpha_composite(image)
        bounds = image.getchannel("A").getbbox() or (0, 0, 1, 1)
        left, top, right, bottom = (n * SCALE for n in bounds)
        records.extend(pack(">4iH", top, left, bottom, right, 4))
        for channel_id, band in zip((0, 1, 2, -1), image.crop(bounds).split()):
            channel = _packbits(band)
            records.extend(pack(">hI", channel_id, len(channel)))
            pixels.extend(channel)

        pascal = bytes([len(name)]) + name.encode("ascii")
        extra = bytes(8) + pascal + bytes(-len(pascal) % 4)  # No mask or ranges.
        extra += b"8BIMlyid" + _block(pack(">I", index))
        records.extend(b"8BIMnorm\xff\x00\x08\x00" + _block(extra))

    # The negative layer count marks the fourth merged channel as transparency.
    layer_info = pack(">h", -len(layers)) + records + pixels
    header = pack(">4sH6xHIIHH", b"8BPS", 1, 4, merged.height * SCALE,
                  merged.width * SCALE, 8, 3)
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(header + bytes(4) + _block(_srgb_resource())
                     + _block(_block(layer_info) + bytes(4)) + _packbits(merged))
