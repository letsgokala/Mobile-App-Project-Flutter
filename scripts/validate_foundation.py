"""Validate the small, immutable Step 1 foundation artifacts."""

from __future__ import annotations

import json
import hashlib
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
FIXTURE = ROOT / "data/fixtures/quran/al-fatiha.json"
MUSHAF = ROOT / "apps/mobile/assets/quran/mushaf-catalog.json"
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
    mushaf = json.loads(MUSHAF.read_text(encoding="utf-8"))
    mushaf_checksum = hashlib.sha256(MUSHAF.read_bytes()).hexdigest()
    assert mushaf_checksum in manifest
    assert len(mushaf["surahs"]) == 114
    assert len(mushaf["juzs"]) == 30
    assert len(mushaf["pages"]) == 604
    all_mushaf_ayahs = [
        ayah for page in mushaf["pages"] for ayah in page["ayahs"]
    ]
    assert len(all_mushaf_ayahs) == 6236
    assert all(
        ayah["text"]
        and 1 <= ayah["surahNumber"] <= 114
        and 1 <= ayah["juzNumber"] <= 30
        for ayah in all_mushaf_ayahs
    )
    assert all(
        mushaf["surahs"][index]["number"] == index + 1
        for index in range(114)
    )
    assert all(
        mushaf["pages"][index]["number"] == index + 1
        and mushaf["pages"][index]["ayahs"]
        for index in range(604)
    )
    assert [
        ayah["text"]
        for ayah in mushaf["pages"][0]["ayahs"]
        if ayah["surahNumber"] == 1
    ] == [ayah["text"] for ayah in ayahs]
    assert "model QuranSource" in SCHEMA.read_text(encoding="utf-8")
    assert "model Ayah" in SCHEMA.read_text(encoding="utf-8")
    assert "tanzil-quran-uthmani" in manifest
    print(
        "Foundation validation passed: Al-Fatiha fixture, complete "
        "114-surah/6,236-ayah/30-juz/604-page catalog, and schema metadata."
    )


if __name__ == "__main__":
    main()
