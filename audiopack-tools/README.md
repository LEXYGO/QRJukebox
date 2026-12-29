# Audio Pack Creator

Python tool to create QRJukebox audio packs,
installation QR codes and printable track QR codes.

## Requirements

- Python 3
- pip
- venv

## Installation

Clone the repository and enter the directory:

    cd audiopack-tools

Create a virtual environment:

    python3 -m venv .venv

Activate it:

    source .venv/bin/activate

Install dependencies:

    python -m pip install -r requirements.txt

To leave the virtual environment:

    deactivate

## Usage

The script creates an encrypted QRJukebox audio pack and a PDF containing the QR codes needed to use it.

### 1. Prepare your audio files

Organize your files in the following directory structure:

```text
my-jukebox/
└── my-game/
    ├── 01_first_track.mp3
    ├── 02_second_track.mp3
    ├── 03_third_track.mp3
    └── ...
```

- `my-jukebox` is the host directory. Its name becomes part of the track QR codes.
- `my-game` is the game pack directory. The script expects exactly one game pack directory inside the host directory.
- Audio files are stored inside the game pack directory. The directory structure is preserved in the archive.

QR Jukebox currently supports `.ogg`, `.mp3`, `.wav`, `.m4a` and `.flac` audio files.

### 2. Name your audio files

Each audio filename must start with a numeric track ID.

For example:

```text
01_first_track.mp3
02_second_track.mp3
03_my_favourite_song.mp3
```

The numeric prefix is used as the track ID. Everything after it is only descriptive and can be chosen freely.

Track IDs must be unique within the game pack. The script will report an error if duplicate IDs are found.

The generated track QR codes contain the host directory, game pack directory and track ID, but not the audio filename or file extension. For example:

```text
my-jukebox/my-game/01
```

### 3. Generate the audio pack

Run the script and pass the host directory as an argument:

```bash
python create_audiopack.py ./my-jukebox
```

The archive password will be requested interactively.

The script generates two files:

- `my-game.qrj` – the AES-256 encrypted audio pack.
- `my-game-qr-codes.pdf` – a PDF containing the pack installation QR code on the first page and individual track QR codes on the following pages.

### 4. Make the pack available for download

Before generating your pack, edit `PACK_BASE_URL` near the top of `create_audiopack.py` and replace the example URL with the base URL where you intend to host your audio pack.

After generating the files, upload the `.qrj` archive to that location. The installation QR code in the PDF already contains the download URL and checksum for that exact archive.

**Important:** Do not recreate the archive after generating the PDF. Re-encrypting the same audio files produces a different archive and therefore a different checksum. If you regenerate the archive, generate a new PDF as well.
