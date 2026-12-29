# Audio-Pack-Ersteller

Python-Werkzeug zum Erstellen von QRJukebox-Audiopacks,
Installations-QR-Codes und druckbaren Track-QR-Codes.

## Voraussetzungen

-   Python 3
-   pip
-   venv

## Installation

Klone das Repository und wechsle in das Verzeichnis:

``` bash
cd audiopack-tools
```

Erstelle eine virtuelle Umgebung:

``` bash
python3 -m venv .venv
```

Aktiviere sie:

``` bash
source .venv/bin/activate
```

Installiere die Abhängigkeiten:

``` bash
python -m pip install -r requirements.txt
```

Um die virtuelle Umgebung wieder zu verlassen:

``` bash
deactivate
```

## Verwendung

Das Skript erstellt ein verschlüsseltes QRJukebox-Audiopack sowie eine
PDF-Datei mit den benötigten QR-Codes.

### 1. Audiodateien vorbereiten

Ordne deine Dateien in folgender Verzeichnisstruktur an:

``` text
my-jukebox/
└── my-game/
    ├── 01_first_track.mp3
    ├── 02_second_track.mp3
    ├── 03_third_track.mp3
    └── ...
```

-   `my-jukebox` ist das Host-Verzeichnis. Sein Name wird Bestandteil
    der Track-QR-Codes.
-   `my-game` ist das Audiopack-Verzeichnis. Das Skript erwartet genau
    ein Audiopack-Verzeichnis innerhalb des Host-Verzeichnisses.
-   Die Audiodateien liegen im Audiopack-Verzeichnis. Die
    Verzeichnisstruktur wird im Archiv beibehalten.

QR Jukebox unterstützt derzeit Audiodateien mit den Endungen `.ogg`,
`.mp3`, `.wav`, `.m4a` und `.flac`.

### 2. Audiodateien benennen

Jeder Dateiname einer Audiodatei muss mit einer numerischen Track-ID
beginnen.

Zum Beispiel:

``` text
01_first_track.mp3
02_second_track.mp3
03_my_favourite_song.mp3
```

Der numerische Präfix wird als Track-ID verwendet. Alles danach dient
lediglich der Beschreibung und kann frei gewählt werden.

Die Track-IDs müssen innerhalb des Audiopacks eindeutig sein. Das Skript
meldet einen Fehler, wenn doppelte IDs gefunden werden.

Die generierten Track-QR-Codes enthalten das Host-Verzeichnis, das
Audiopack-Verzeichnis und die Track-ID, jedoch weder den Audiodateinamen
noch die Dateiendung. Zum Beispiel:

``` text
my-jukebox/my-game/01
```

### 3. Audiopack erstellen

Starte das Skript und übergib das Host-Verzeichnis als Argument:

``` bash
python create_audiopack.py ./my-jukebox
```

Das Passwort für das Archiv wird interaktiv abgefragt.

Das Skript erzeugt zwei Dateien:

-   `my-game.qrj` -- das mit AES-256 verschlüsselte Audiopack.
-   `my-game-qr-codes.pdf` -- eine PDF-Datei, die auf der ersten Seite
    den Installations-QR-Code für das Audiopack und auf den folgenden
    Seiten die einzelnen Track-QR-Codes enthält.

### 4. Audiopack zum Download bereitstellen

Bevor du dein Audiopack erstellst, passe `PACK_BASE_URL` oben in der
Datei `create_audiopack.py` an. Ersetze die Beispiel-URL durch die
Basis-URL, unter der du dein Audiopack bereitstellen möchtest.

Lade nach dem Erstellen der Dateien das `.qrj`-Archiv an diesen
Speicherort hoch. Der Installations-QR-Code in der PDF-Datei enthält
bereits die Download-URL und die Prüfsumme genau dieses Archivs.

**Wichtig:** Erstelle das Archiv nicht erneut, nachdem du die PDF-Datei
generiert hast. Durch die erneute Verschlüsselung derselben Audiodateien
entsteht ein anderes Archiv und damit auch eine andere Prüfsumme. Wenn
du das Archiv erneut erzeugst, musst du auch eine neue PDF-Datei
generieren.
