"""Validate the small, immutable Step 1 foundation artifacts."""

from __future__ import annotations

import json
import hashlib
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
FIXTURE = ROOT / "data/fixtures/quran/al-fatiha.json"
SCHEMA = ROOT / "prisma/schema.prisma"
MANIFEST = ROOT / "docs/source-manifest.yml"


def main() -> None:
    fixture = json.loads(FIXTURE.read_text(encoding="utf-8"))
    fixture_checksum = hashlib.sha256(FIXTURE.read_bytes()).hexdigest()
    manifest = MANIFEST.read_text(encoding="utf-8")
    assert fixture_checksum in manifest
    assert fixture["sourceId"] == "tanzil-quran-uthmani"
    assert fixture["surah"] == {
        "number": 1,
        "nameArabic": "الفاتحة",
        "ayahCount": 7,
    }
    ayahs = fixture["ayahs"]
    assert [ayah["number"] for ayah in ayahs] == list(range(1, 8))
    assert all(ayah["text"] for ayah in ayahs)
    assert "model QuranSource" in SCHEMA.read_text(encoding="utf-8")
    assert "model Ayah" in SCHEMA.read_text(encoding="utf-8")
    assert "tanzil-quran-uthmani" in manifest
    print("Foundation validation passed: 7 Al-Fatiha ayahs and schema metadata verified.")


if __name__ == "__main__":
    main()
