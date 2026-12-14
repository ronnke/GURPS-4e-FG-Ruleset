"""Create and verify a separate Phase 4 test package from committed Git files."""
import hashlib
import io
from pathlib import Path
import subprocess
import sys
from zipfile import ZipFile

from validate import ROOT_FILES, RUNTIME_DIRS

ROOT = Path(__file__).resolve().parents[1]


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT)


def build():
    commit = git("rev-parse", "HEAD").decode().strip()
    paths = (*ROOT_FILES, *RUNTIME_DIRS)
    data = git("archive", "--format=zip", commit, "--", *paths)
    expected = set(git("ls-tree", "-r", "--name-only", commit, "--", *paths).decode().splitlines())
    with ZipFile(io.BytesIO(data)) as pak:
        names = [p for p in pak.namelist() if not p.endswith("/")]
        if pak.testzip() or pak.comment.decode() != commit:
            raise ValueError("Archive integrity or commit mismatch")
        if len(names) != len(expected) or set(names) != expected or not set(ROOT_FILES) <= expected:
            raise ValueError("Incomplete or duplicate runtime files")
        for name in names:
            if name not in ROOT_FILES and Path(name).suffix not in {".lua", ".xml", ".png", ".ttf", ".fgf"}:
                raise ValueError(f"Unexpected runtime asset {name}")

    folder = ROOT / "build" / f"phase-4-test-{commit[:12]}"
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / "GURPS.pak"
    if path.exists():
        if path.read_bytes() != data:
            raise FileExistsError(f"Refusing to replace a different build at {path}")
    else:
        with path.open("xb") as output:
            output.write(data)

    subprocess.run([sys.executable, "tests/run.py", "--package", str(path)], cwd=ROOT, check=True)
    print(f"Verified {len(names)} files from {commit} in {path}")
    print(f"SHA256 {hashlib.sha256(path.read_bytes()).hexdigest()}")


if __name__ == "__main__":
    build()
