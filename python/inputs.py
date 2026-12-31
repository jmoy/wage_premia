import csv
import hashlib
import os
from pathlib import Path
import subprocess
import sys
from contextlib import contextmanager
from zipfile import BadZipFile, ZipFile


def inventory(root, names):
    """Match basenames without extracting archive paths."""
    found = {}

    def add(name, path, entry=None):
        if name in names:
            if name in found:
                raise ValueError(f"Duplicate input {name}: {found[name][0]} and {path}")
            found[name] = path, entry

    for path in root.rglob("*"):
        if not path.is_file():
            continue
        if path.suffix.lower() == ".zip":
            with ZipFile(path) as archive:
                for entry in archive.infolist():
                    if not entry.is_dir():
                        add(Path(entry.filename.replace("\\", "/")).name, path, entry)
        else:
            add(path.name.removesuffix(".zst"), path)
    missing = names - found.keys()
    if missing:
        raise ValueError("Missing input(s): " + ", ".join(sorted(missing)))
    return found


@contextmanager
def payload(path, entry):
    if entry is not None:
        with ZipFile(path) as archive, archive.open(entry) as stream:
            yield stream
    elif path.suffix == ".zst":
        with subprocess.Popen(["zstd", "-dc", "--", path], stdout=subprocess.PIPE) as proc:
            with proc.stdout:
                yield proc.stdout
            if proc.wait():
                raise ValueError(f"Cannot decompress {path}")
    else:
        with path.open("rb") as stream:
            yield stream


def verify(root, manifest, stage=None):
    """Hash the uncompressed bytes and optionally stage the same stream for import."""
    if not root.is_dir():
        raise ValueError(f"CPHS_RAW is not a directory: {root}")
    with manifest.open(newline="") as f:
        rows = list(csv.DictReader(f))
    expected = {row["file"]: row["sha256"] for row in rows}
    if len(rows) != len(expected) or not rows or any(
        Path(n).name != n or not n.endswith(".csv") for n in expected
    ):
        raise ValueError("Manifest needs unique CSV basenames")
    sources = inventory(root, expected.keys())
    if stage is not None:
        stage.mkdir(mode=0o700)
    for name, target in expected.items():
        h = hashlib.sha256()
        with payload(*sources[name]) as src:
            if stage is None:
                for chunk in iter(lambda: src.read(1024 * 1024), b""):
                    h.update(chunk)
            else:
                with (stage / (name + ".zst")).open("xb") as out, subprocess.Popen(
                    ["zstd", "-q", "-1", "-c"], stdin=subprocess.PIPE, stdout=out
                ) as compressor:
                    with compressor.stdin:
                        for chunk in iter(lambda: src.read(1024 * 1024), b""):
                            h.update(chunk)
                            compressor.stdin.write(chunk)
                    if compressor.wait():
                        raise ValueError(f"Could not stage {name}")
        if h.hexdigest() != target:
            raise ValueError(f"SHA-256 mismatch for {name}: expected {target}, got {h.hexdigest()}")
    return len(rows)


def main():
    for line in Path("data/inputs.sha256").read_text().splitlines():
        expected, name = line.split(maxsplit=1)
        if hashlib.sha256(Path(name).read_bytes()).hexdigest() != expected:
            raise ValueError(f"SHA-256 mismatch for {name}")
    root = os.environ.get("CPHS_RAW")
    if not root:
        raise ValueError("Set CPHS_RAW to the directory containing the licensed CPHS files")
    count = verify(Path(root), Path("data/raw_manifest.csv"), Path(sys.argv[1]) if sys.argv[1:] else None)
    print(f"Verified {count} CPHS CSVs, the manifest, CPI and labels (SHA-256)")


if __name__ == "__main__":
    try:
        main()
    except (OSError, BadZipFile, ValueError, KeyError) as error:
        sys.exit(f"Input error: {error}")
