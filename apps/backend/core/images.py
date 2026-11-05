"""Checks uploaded photos by their real contents and re-encodes them without metadata.

Browsers and phones report a file's type themselves, so the reported content type proves
nothing. Opening the file with Pillow proves it is an image in an allowed format, and saving a
fresh copy drops EXIF (including the phone's GPS position) and anything appended to the file.
"""

import os
from io import BytesIO

from django.core.files.base import ContentFile
from PIL import Image, ImageOps, UnidentifiedImageError

# Pillow format name -> file extension of the re-encoded copy.
ALLOWED_FORMATS = {"JPEG": "jpg", "PNG": "png", "WEBP": "webp"}
# A phone photo is ~12-50 megapixels; anything far larger is a decompression bomb.
MAX_PIXELS = 60_000_000
JPEG_QUALITY = 92


class InvalidImage(ValueError):
    pass


def sanitize_image(file, name="photo"):
    """Return a ContentFile holding a metadata-free copy of `file`, or raise InvalidImage."""
    try:
        file.seek(0)
        with Image.open(file) as probe:
            image_format = probe.format
            width, height = probe.size
            if image_format not in ALLOWED_FORMATS:
                raise InvalidImage("Upload a JPEG, PNG, or WebP image.")
            if width * height > MAX_PIXELS:
                raise InvalidImage("This image is too large in pixels.")
            probe.verify()  # Catches truncated or corrupt files; the image is unusable after.

        file.seek(0)
        with Image.open(file) as image:
            # Apply the EXIF rotation to the pixels before the EXIF is dropped.
            image = ImageOps.exif_transpose(image)
            return ContentFile(_encode(image, image_format), name=_new_name(name, image_format))
    except InvalidImage:
        raise
    except (UnidentifiedImageError, OSError, SyntaxError, Image.DecompressionBombError) as error:
        raise InvalidImage("Upload a JPEG, PNG, or WebP image.") from error


def _encode(image, image_format):
    output = BytesIO()
    if image_format == "JPEG":
        image.convert("RGB").save(output, format="JPEG", quality=JPEG_QUALITY, optimize=True)
    elif image_format == "PNG":
        keep_alpha = image.mode in ("RGBA", "LA") or "transparency" in image.info
        image.convert("RGBA" if keep_alpha else "RGB").save(output, format="PNG", optimize=True)
    else:
        keep_alpha = image.mode in ("RGBA", "LA")
        image.convert("RGBA" if keep_alpha else "RGB").save(output, format="WEBP", quality=90)
    return output.getvalue()


def _new_name(name, image_format):
    stem = os.path.splitext(os.path.basename(name or "photo"))[0] or "photo"
    return f"{stem}.{ALLOWED_FORMATS[image_format]}"
