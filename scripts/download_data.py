"""Download the UCI Default of Credit Card Clients dataset into data/raw/.

Writes data/raw/MANIFEST.json with the source URL, retrieval time and
SHA-256 of every file, so the exact input can be traced later.

Run from the project root:  python scripts/download_data.py
"""
import hashlib
import json
import urllib.request
import zipfile
from datetime import datetime, timezone
from pathlib import Path

URL = "https://archive.ics.uci.edu/static/public/350/default+of+credit+card+clients.zip"
PAGE = "https://archive.ics.uci.edu/dataset/350/default+of+credit+card+clients"
RAW = Path(__file__).resolve().parent.parent / "data" / "raw"
ZIP_PATH = RAW / "default_of_credit_card_clients.zip"


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> None:
    RAW.mkdir(parents=True, exist_ok=True)
    print(f"Downloading {URL}")
    urllib.request.urlretrieve(URL, ZIP_PATH)

    extracted = []
    with zipfile.ZipFile(ZIP_PATH) as zf:
        for member in zf.infolist():
            if member.is_dir():
                continue
            # Flatten paths and refuse anything that would escape data/raw/.
            name = Path(member.filename).name
            if not name or name.startswith("."):
                continue
            target = RAW / name
            with zf.open(member) as src, target.open("wb") as dst:
                dst.write(src.read())
            extracted.append(target)

    manifest = {
        "dataset": "Default of Credit Card Clients",
        "source_page": PAGE,
        "download_url": URL,
        "licence": "CC BY 4.0",
        "citation": "Yeh, I. (2009). Default of Credit Card Clients [Dataset]. "
                    "UCI Machine Learning Repository. https://doi.org/10.24432/C55S3H",
        "retrieved_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "files": {p.name: {"bytes": p.stat().st_size, "sha256": sha256(p)}
                  for p in [ZIP_PATH, *extracted]},
    }
    (RAW / "MANIFEST.json").write_text(json.dumps(manifest, indent=2))
    for name, info in manifest["files"].items():
        print(f"  {name}: {info['bytes']:,} bytes")
    print("Wrote data/raw/MANIFEST.json")


if __name__ == "__main__":
    main()
