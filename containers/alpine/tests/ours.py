import bz2
import gzip
import hashlib
import io
import lzma
import os
import shutil
import subprocess
import sys
import tarfile
import zipfile

look, listed, packed, sources = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
upstream = set()
for source in sources:
    if os.path.isdir(source):
        for top, _, names in os.walk(source):
            for name in names:
                path = os.path.join(top, name)
                if os.path.isfile(path) and not os.path.islink(path):
                    with open(path, "rb") as file:
                        upstream.add(hashlib.file_digest(file, "sha256").hexdigest())
    else:
        with tarfile.open(source, ignore_zeros=True) as archive:
            for entry in archive:
                if entry.isreg():
                    upstream.add(hashlib.file_digest(archive.extractfile(entry), "sha256").hexdigest())

OPENERS = [(b"\x1f\x8b\x08", gzip.decompress), (b"BZh", bz2.decompress), (b"\xfd7zXZ\x00", lzma.decompress),
           (b"\x28\xb5\x2f\xfd", lambda data: subprocess.run(["zstd", "-dcq"], input=data, stdout=subprocess.PIPE, check=True).stdout)]
opened, unopened, written = 0, [], []


def inside(data, name, depth):
    global opened
    if depth > 6:
        unopened.append(name + ": packed too deep")
        return
    parts = []
    try:
        opener = next((opener for magic, opener in OPENERS if data.startswith(magic)), None)
        if opener:
            parts = [("content", opener(data))]
        elif data.startswith(b"PK\x03\x04"):
            with zipfile.ZipFile(io.BytesIO(data)) as archive:
                parts = [(entry.filename, archive.read(entry)) for entry in archive.infolist() if not entry.is_dir()]
        elif data[257:262] == b"ustar":
            with tarfile.open(fileobj=io.BytesIO(data), mode="r:") as archive:
                parts = [(entry.name, archive.extractfile(entry).read()) for entry in archive if entry.isreg()]
    except (OSError, EOFError, ValueError, RuntimeError, zipfile.BadZipFile, tarfile.TarError, lzma.LZMAError, subprocess.CalledProcessError) as error:
        unopened.append(f"{name}: {error}")
        return
    for number, (part, content) in enumerate(parts):
        opened += 1
        place = os.path.join(packed, name, f"{number}-{part.replace('/', '_')[-100:]}")
        os.makedirs(os.path.dirname(place), exist_ok=True)
        with open(place, "wb") as file:
            file.write(content)
        written.append(place)
        inside(content, os.path.relpath(place, packed) + ".d", depth + 1)


ours = []
for layer in sorted(entry for entry in os.listdir(look) if entry.isdigit()):
    for top, _, names in os.walk(os.path.join(look, layer)):
        for name in names:
            path = os.path.join(top, name)
            if os.path.islink(path) or not os.path.isfile(path):
                continue
            with open(path, "rb") as file:
                start = file.read(262)
                file.seek(0)
                own = hashlib.file_digest(file, "sha256").hexdigest() not in upstream
                before = len(written)
                if start.startswith((b"PK\x03\x04", *(magic for magic, _ in OPENERS))) or start[257:262] == b"ustar":
                    file.seek(0)
                    inside(file.read(), os.path.relpath(path, look), 0)
            if own:
                ours += [path, *written[before:]]
with open(listed, "w") as file:
    file.writelines(os.path.relpath(path, os.path.dirname(look)) + "\0" for path in ours)
print(f"files that aren't byte for byte from Alpine's packages, its base or the release: {sum('/packed/' not in path for path in ours)}")
print(f"looked into packed files: {opened} parts")
if unopened:
    print("couldn't look into:", *unopened, sep="\n  ")
