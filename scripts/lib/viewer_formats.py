"""Image types the ModernOS Imageviewer opens: what Qt decodes with qt6-svg,
qt6-imageformats and kimageformats (AVIF, HEIC/HEIF, JPEG XL). The desktop entry's MimeType= lists exactly these
types (tests/test-viewer.sh checks it), so Files never hands the viewer
a file it cannot show.
"""

# extension -> (mime type, ImageMagick format for a saved rotation or None)
FORMATS = {
    "png": ("image/png", "PNG"),
    "jpg": ("image/jpeg", "JPEG"),
    "jpeg": ("image/jpeg", "JPEG"),
    "jpe": ("image/jpeg", "JPEG"),
    "jfif": ("image/jpeg", "JPEG"),
    "gif": ("image/gif", "GIF"),
    "webp": ("image/webp", "WEBP"),
    "bmp": ("image/bmp", "BMP"),
    "tif": ("image/tiff", "TIFF"),
    "tiff": ("image/tiff", "TIFF"),
    "svg": ("image/svg+xml", None),
    "svgz": ("image/svg+xml-compressed", None),
    "ico": ("image/vnd.microsoft.icon", None),
    "tga": ("image/x-tga", "TGA"),
    "icns": ("image/x-icns", None),
    "wbmp": ("image/vnd.wap.wbmp", None),
    "xpm": ("image/x-xpixmap", None),
    "xbm": ("image/x-xbitmap", None),
    "pbm": ("image/x-portable-bitmap", "PBM"),
    "pgm": ("image/x-portable-graymap", "PGM"),
    "ppm": ("image/x-portable-pixmap", "PPM"),
    "pnm": ("image/x-portable-anymap", "PNM"),
    # kimageformats; ImageMagick may lack these delegates, so no saved turn.
    "avif": ("image/avif", None),
    "heic": ("image/heic", None),
    "heif": ("image/heif", None),
    "jxl": ("image/jxl", None),
}

ANIMATED = {"gif", "webp"}


def ext(path):
    name = path.rsplit("/", 1)[-1]
    if "." not in name:
        return ""
    return name.rsplit(".", 1)[-1].lower()


# ISO media brands (bytes 8..12 of an "ftyp" box) -> the type they hold.
_FTYP = {b"avif": "avif", b"avis": "avif", b"heic": "heic", b"heix": "heic",
         b"hevc": "heic", b"heim": "heic", b"heis": "heic", b"mif1": "heif", b"msf1": "heif"}


def sniff(path):
    """The type the file's first bytes say, or "" when they say nothing
    known. Downloads often carry the wrong name: an AVIF saved as .webp."""
    try:
        with open(path, "rb") as f:
            head = f.read(16)
    except OSError:
        return ""
    if head.startswith(b"\x89PNG\r\n\x1a\n"):
        return "png"
    if head.startswith(b"\xff\xd8\xff"):
        return "jpg"
    if head[:6] in (b"GIF87a", b"GIF89a"):
        return "gif"
    if head[:4] == b"RIFF" and head[8:12] == b"WEBP":
        return "webp"
    if head[4:8] == b"ftyp":
        return _FTYP.get(head[8:12], "")
    if head.startswith(b"\xff\x0a") or head.startswith(b"\x00\x00\x00\x0cJXL \r\n\x87\n"):
        return "jxl"
    if head[:4] in (b"II*\x00", b"MM\x00*"):
        return "tif"
    if head[:2] == b"BM":
        return "bmp"
    return ""


def kind(path):
    """The file's real type: its content where that is known, else its name."""
    found = sniff(path)
    return found if found in FORMATS else ext(path)


def supported(path):
    return ext(path) in FORMATS


def animated(path):
    return kind(path) in ANIMATED


def mime(path):
    entry = FORMATS.get(kind(path))
    return entry[0] if entry else ""


def magick_format(path):
    entry = FORMATS.get(kind(path))
    return entry[1] if entry else None


def mime_types():
    return sorted({m for m, _ in FORMATS.values()})
