#!/usr/bin/env python3
"""Create a QRJukebox audio pack, installation QR code, and track QR PDF."""

from __future__ import annotations

import argparse
import base64
import getpass
import hashlib
import re
import sys
from pathlib import Path
from urllib.parse import urlencode, quote

import pyzipper
import qrcode
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.units import mm
from reportlab.pdfgen import canvas
from reportlab.lib.utils import ImageReader
from io import BytesIO


# Adapt this URL to the location where you publish .qrj files.
# The archive filename is appended automatically.
PACK_BASE_URL = "http://www.example.com/"

# Track QR codes per page. QR codes are kept square and labels are printed below.
PDF_COLUMNS = 3
PDF_ROWS = 4
QR_SIZE = 42 * mm
CELL_PADDING = 7 * mm


def calculate_checksum(path: Path) -> str:
    """Return the first 16 bytes of SHA-256 as unpadded Base64URL."""
    digest = hashlib.sha256()
    with path.open("rb") as file:
        for chunk in iter(lambda: file.read(65536), b""):
            digest.update(chunk)
    return base64.urlsafe_b64encode(digest.digest()[:16]).decode("ascii").rstrip("=")


def find_audio_files(input_dir: Path) -> list[Path]:
    files = sorted(
        path for path in input_dir.rglob("*")
        if path.is_file() and path.suffix.lower() in {".ogg", ".mp3", ".opus", ".wav", ".m4a", ".flac"}
    )
    if not files:
        raise ValueError(f"No supported audio files found in {input_dir}")
    return files


def track_code(input_dir: Path, audio_file: Path) -> str:
    """Build host/game/track from the input directory and relative file path."""
    relative = audio_file.relative_to(input_dir)
    match = re.match(r"^(\d+)", audio_file.stem)
    if not match:
        raise ValueError(
            f"Audio filename must start with a numeric track prefix: {audio_file}"
        )
    # input_dir is the host directory (e.g. tt); its child is the gamepack.
    return "/".join((input_dir.name, *relative.parent.parts, match.group(1)))


def validate_track_codes(input_dir: Path, audio_files: list[Path]) -> list[tuple[Path, str]]:
    result: list[tuple[Path, str]] = []
    seen: dict[str, Path] = {}
    for audio_file in audio_files:
        code = track_code(input_dir, audio_file)
        if code in seen:
            raise ValueError(
                f"Duplicate track code {code!r}: {seen[code]} and {audio_file}"
            )
        seen[code] = audio_file
        result.append((audio_file, code))
    return result


def slugify(text: str) -> str:
    """Convert text to a safe ASCII pack ID (alphanumeric, underscores, hyphens)."""
    text = text.lower()
    replacements = {"ä": "ae", "ö": "oe", "ü": "ue", "ß": "ss"}
    for orig, repl in replacements.items():
        text = text.replace(orig, repl)
    text = re.sub(r"[^a-z0-9._-]+", "_", text)
    text = re.sub(r"_+", "_", text)
    return text.strip("._-") or "pack"


import json


def find_packcover(input_dir: Path, explicit_path: Path | None) -> Path | None:
    if explicit_path:
        path = explicit_path.expanduser().resolve()
        if not path.is_file():
            raise ValueError(f"Specified pack cover image does not exist: {path}")
        return path

    candidates = ["packcover", "cover"]
    extensions = [".png", ".jpg", ".jpeg", ".webp"]
    search_dirs = [input_dir] + [d for d in input_dir.iterdir() if d.is_dir()]

    for d in search_dirs:
        for name in candidates:
            for ext in extensions:
                candidate = d / f"{name}{ext}"
                if candidate.is_file():
                    return candidate
    return None


def create_archive(
    input_dir: Path,
    archive_path: Path,
    password: str,
    tracks: list[tuple[Path, str]],
    pack_name: str,
    pack_id: str,
    packcover_file: Path | None = None,
) -> None:
    """Create an AES-256 encrypted ZIP archive with pack.json and hash-named audio files at the root."""
    archive_path.parent.mkdir(parents=True, exist_ok=True)

    tracks_map = {}

    with pyzipper.AESZipFile(
        archive_path,
        "w",
        compression=pyzipper.ZIP_DEFLATED,
        encryption=pyzipper.WZ_AES,
    ) as archive:
        archive.setpassword(password.encode("utf-8"))
        archive.setencryption(pyzipper.WZ_AES, nbits=256)

        for audio_file, code in tracks:
            digest = hashlib.sha256()
            with audio_file.open("rb") as f:
                for chunk in iter(lambda: f.read(65536), b""):
                    digest.update(chunk)
            file_hash = digest.hexdigest()[:8]
            ext = audio_file.suffix.lower()
            arcname = f"{file_hash}{ext}"

            archive.write(audio_file, arcname)
            tracks_map[code] = arcname

        packcover_arcname = None
        if packcover_file and packcover_file.is_file():
            ext = packcover_file.suffix.lower()
            packcover_arcname = f"packcover{ext}"
            archive.write(packcover_file, packcover_arcname)

        full_source_url = f"{PACK_BASE_URL.rstrip('/')}/{quote(archive_path.name)}"
        metadata = {
            "id": pack_id,
            "name": pack_name,
            "sourceUrl": full_source_url,
            "tracks": tracks_map,
        }
        if packcover_arcname:
            metadata["packcover"] = packcover_arcname

        metadata_bytes = json.dumps(metadata, indent=2).encode("utf-8")
        archive.writestr("pack.json", metadata_bytes)


def create_install_qr_content(archive_path: Path, password: str) -> str:
    base_url = PACK_BASE_URL.rstrip("/") + "/"
    download_url = base_url + quote(archive_path.name)
    checksum = calculate_checksum(archive_path)
    content = "qrjukebox://pack?" + urlencode(
        {"url": download_url, "checksum": checksum, "pw": password}
    )

    return content


def draw_qr(
    pdf: canvas.Canvas,
    content: str,
    center_x: float,
    center_y: float,
    size: float,
    error_correction: int,
    border: int,
) -> None:
    qr = qrcode.QRCode(
        version=None,
        error_correction=error_correction,
        box_size=8,
        border=border,
    )
    qr.add_data(content)
    qr.make(fit=True)
    image = qr.make_image(fill_color="black", back_color="white").convert("RGB")
    image_buffer = BytesIO()
    image.save(image_buffer, format="PNG")
    image_buffer.seek(0)
    pdf.drawImage(
        ImageReader(image_buffer),
        center_x - size / 2,
        center_y - size / 2,
        width=size,
        height=size,
        preserveAspectRatio=True,
        mask="auto",
    )


def create_track_pdf(
    tracks: list[tuple[Path, str]],
    input_dir: Path,
    output_path: Path,
    install_content: str,
    pack_name: str,
) -> None:
    output_path.parent.mkdir(parents=True, exist_ok=True)
    page_width, page_height = A4
    cell_width = page_width / PDF_COLUMNS
    cell_height = page_height / PDF_ROWS

    pdf = canvas.Canvas(str(output_path), pagesize=A4)
    pdf.setTitle(f"{pack_name} QR codes")

    # Put the installation QR on its own first page, followed by track QR pages.
    pdf.setFont("Helvetica-Bold", 20)
    pdf.drawCentredString(page_width / 2, page_height - 35 * mm, f"{pack_name} – QRJukebox")
    pdf.setFont("Helvetica", 11)
    pdf.drawCentredString(page_width / 2, page_height - 48 * mm, "Audiopack installieren")
    draw_qr(
        pdf,
        install_content,
        page_width / 2,
        page_height / 2 + 5 * mm,
        75 * mm,
        qrcode.constants.ERROR_CORRECT_M,
        border=4,
    )
    pdf.setFont("Helvetica", 9)
    pdf.drawCentredString(page_width / 2, 35 * mm, "Mit QRJukebox scannen, um das Audiopack herunterzuladen und zu installieren.")
    pdf.showPage()

    for index, (audio_file, code) in enumerate(tracks):
        position = index % (PDF_COLUMNS * PDF_ROWS)
        if index and position == 0:
            pdf.showPage()

        col = position % PDF_COLUMNS
        row = position // PDF_COLUMNS
        center_x = col * cell_width + cell_width / 2
        cell_top = page_height - row * cell_height

        qr_x = center_x - QR_SIZE / 2
        qr_y = cell_top - CELL_PADDING - QR_SIZE
        draw_qr(
            pdf,
            code,
            center_x,
            qr_y + QR_SIZE / 2,
            QR_SIZE,
            qrcode.constants.ERROR_CORRECT_L,
            border=1,
        )

        label_y = qr_y - 5 * mm
        pdf.setFont("Helvetica-Bold", 9)
        pdf.drawCentredString(center_x, label_y, code)
        pdf.setFont("Helvetica", 7)
        filename = audio_file.name
        max_width = cell_width - 2 * CELL_PADDING
        while pdf.stringWidth(filename, "Helvetica", 7) > max_width and len(filename) > 8:
            filename = filename[:-4] + "…" if filename.endswith(audio_file.suffix) else filename[:-1]
        pdf.drawCentredString(center_x, label_y - 4 * mm, filename)

    pdf.save()


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Create a QRJukebox .qrj pack, installation QR, and track QR PDF."
    )
    parser.add_argument(
        "input_dir",
        type=Path,
        help="Host directory containing gamepack subdirectories (e.g. ./tt)",
    )
    parser.add_argument(
        "-o", "--output-dir",
        type=Path,
        help="Directory for generated files (default: sibling 'output' directory)",
    )
    parser.add_argument(
        "-p", "--password",
        help="Archive password (if omitted, it is requested interactively)",
    )
    parser.add_argument(
        "--packcover",
        type=Path,
        help="Path to pack cover image (default: auto-detected from input_dir)",
    )
    args = parser.parse_args()

    input_dir = args.input_dir.expanduser().resolve()
    if not input_dir.is_dir():
        parser.error(f"Input directory does not exist: {input_dir}")

    password = args.password or getpass.getpass("Audio pack password: ")
    if not password:
        parser.error("The archive password must not be empty.")

    output_dir = (
        args.output_dir.expanduser().resolve()
        if args.output_dir
        else input_dir.parent / "output"
    )
    output_dir.mkdir(parents=True, exist_ok=True)

    try:
        audio_files = find_audio_files(input_dir)
        tracks = validate_track_codes(input_dir, audio_files)
        packcover_file = find_packcover(input_dir, args.packcover)

        # Prompt user for pack name with sensible default and derive safe ASCII pack_id
        gamepacks = sorted(path for path in input_dir.iterdir() if path.is_dir())
        default_pack_name = gamepacks[0].name if gamepacks else input_dir.name
        pack_name_input = input(f"Audio pack name [{default_pack_name}]: ").strip()
        pack_name = pack_name_input if pack_name_input else default_pack_name
        pack_id = slugify(pack_name)

        archive_path = output_dir / f"{pack_id}.qrj"
        track_pdf_path = output_dir / f"{pack_id}-qr-codes.pdf"

        create_archive(input_dir, archive_path, password, tracks, pack_name, pack_id, packcover_file)
        install_content = create_install_qr_content(archive_path, password)
        create_track_pdf(tracks, input_dir, track_pdf_path, install_content, pack_name)

    except (OSError, ValueError, pyzipper.zipfile.BadZipFile) as error:
        print(f"Error: {error}", file=sys.stderr)
        return 1

    print(f"Audio pack:       {archive_path}")
    print(f"Install QR:       first page of {track_pdf_path}")
    print(f"Track QR PDF:     {track_pdf_path}")
    print(f"Tracks:           {len(tracks)}")
    print(f"Download URL:     {PACK_BASE_URL.rstrip('/')}/{archive_path.name}")
    print(f"Install QR data:  {install_content}")
    print(f"Checksum:         {calculate_checksum(archive_path)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
