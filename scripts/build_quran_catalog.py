"""Build the bundled Mushaf catalog from pinned official Tanzil exports."""

from __future__ import annotations

import bisect
import hashlib
import json
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "apps/mobile/assets/quran/mushaf-catalog.json"
TEXT_URL = (
    "https://tanzil.net/pub/download/index.php?quranType=uthmani"
    "&outType=txt-2&marks=true&sajdah=true&tatweel=true&agree=true"
)
METADATA_URL = "https://tanzil.net/res/text/metadata/quran-data.xml"
TEXT_SHA256 = "6933e133dd56db778c801bf738848454e43648105a151e8d84d86a7cae39ec5f"
METADATA_SHA256 = "8867c1d88191472adec9db694b3cd9f135b1a2ef580574d32cf888dcb22c5c7a"


def fetch_pinned(url: str, expected_sha256: str) -> bytes:
    request = urllib.request.Request(
        url,
        headers={"User-Agent": "MueenApp Quran catalog source importer"},
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        content = response.read()
    actual_sha256 = hashlib.sha256(content).hexdigest()
    if actual_sha256 != expected_sha256:
        raise ValueError(
            f"Unexpected source checksum for {url}: {actual_sha256}"
        )
    return content


def parse_text(content: bytes) -> list[tuple[int, int, str]]:
    ayahs: list[tuple[int, int, str]] = []
    for line in content.decode("utf-8").splitlines():
        if not line or line.startswith("#"):
            continue
        parts = line.split("|", 2)
        if len(parts) != 3:
            raise ValueError("Tanzil text contains a malformed row.")
        surah_number, ayah_number = int(parts[0]), int(parts[1])
        text = parts[2]
        if not text:
            raise ValueError("Tanzil text contains an empty ayah.")
        ayahs.append((surah_number, ayah_number, text))
    return ayahs


def parse_metadata(content: bytes) -> tuple[ET.Element, list[ET.Element]]:
    root = ET.fromstring(content)
    if (
        root.tag != "quran"
        or root.attrib.get("type") != "metadata"
        or root.attrib.get("version") != "1.0"
        or root.attrib.get("license") != "cc-by"
    ):
        raise ValueError("Unexpected Tanzil metadata edition or license.")
    surahs = root.find("suras")
    pages = root.find("pages")
    juzs = root.find("juzs")
    if surahs is None or pages is None or juzs is None:
        raise ValueError("Tanzil metadata is missing required sections.")
    return root, [surahs, pages, juzs]


def main() -> None:
    text = parse_text(fetch_pinned(TEXT_URL, TEXT_SHA256))
    metadata_bytes = fetch_pinned(METADATA_URL, METADATA_SHA256)
    metadata_root, sections = parse_metadata(metadata_bytes)
    sura_section, page_section, juz_section = sections

    if len(text) != 6236 or len(sura_section) != 114:
        raise ValueError("Tanzil source does not contain the expected Quran.")
    if len(page_section) != 604 or len(juz_section) != 30:
        raise ValueError("Tanzil metadata has unexpected page or juz counts.")

    sura_metadata = {
        int(item.attrib["index"]): item.attrib for item in sura_section
    }
    page_starts = [
        (int(item.attrib["sura"]), int(item.attrib["aya"]))
        for item in page_section
    ]
    juz_starts = [
        (int(item.attrib["sura"]), int(item.attrib["aya"]))
        for item in juz_section
    ]
    if page_starts[0] != (1, 1) or juz_starts[0] != (1, 1):
        raise ValueError("Page and juz metadata must begin at Al-Fatiha 1:1.")
    if page_starts != sorted(set(page_starts)):
        raise ValueError("Madinah page starts are not strictly ordered.")
    if juz_starts != sorted(set(juz_starts)):
        raise ValueError("Juz starts are not strictly ordered.")

    pages = [{"number": number, "ayahs": []} for number in range(1, 605)]
    expected_surah = 1
    expected_ayah = 1
    ayah_counts = {number: 0 for number in range(1, 115)}
    for surah_number, ayah_number, canonical_text in text:
        if (surah_number, ayah_number) != (expected_surah, expected_ayah):
            raise ValueError("Tanzil ayahs are not contiguous in canonical order.")
        page_index = bisect.bisect_right(
            page_starts, (surah_number, ayah_number)
        ) - 1
        juz_index = bisect.bisect_right(
            juz_starts, (surah_number, ayah_number)
        ) - 1
        if page_index < 0 or juz_index < 0:
            raise ValueError("An ayah has no page or juz mapping.")
        pages[page_index]["ayahs"].append(
            {
                "surahNumber": surah_number,
                "ayahNumber": ayah_number,
                "juzNumber": juz_index + 1,
                "text": canonical_text,
            }
        )
        ayah_counts[surah_number] += 1
        if ayah_number == int(sura_metadata[surah_number]["ayas"]):
            expected_surah += 1
            expected_ayah = 1
        else:
            expected_ayah += 1

    if expected_surah != 115 or any(not page["ayahs"] for page in pages):
        raise ValueError("Canonical text or page mapping is incomplete.")
    if any(
        ayah_counts[number] != int(sura_metadata[number]["ayas"])
        for number in range(1, 115)
    ):
        raise ValueError("Tanzil text counts differ from surah metadata.")
    source_references = {(surah, ayah) for surah, ayah, _ in text}
    for index, (surah_number, ayah_number) in enumerate(page_starts):
        first_ayah = pages[index]["ayahs"][0]
        if (
            (surah_number, ayah_number) not in source_references
            or (
                first_ayah["surahNumber"],
                first_ayah["ayahNumber"],
            )
            != (surah_number, ayah_number)
        ):
            raise ValueError("A page boundary does not match its first ayah.")
    if any(start not in source_references for start in juz_starts):
        raise ValueError("A juz boundary does not match a canonical ayah.")

    surahs = []
    for number in range(1, 115):
        source = sura_metadata[number]
        start_page = bisect.bisect_right(
            page_starts, (number, 1)
        )
        surahs.append(
            {
                "number": number,
                "nameArabic": source["name"],
                "nameEnglish": source["ename"],
                "nameTransliteration": source["tname"],
                "ayahCount": int(source["ayas"]),
                "startPage": start_page,
                "revelationType": source["type"],
            }
        )

    juzs = [
        {
            "number": index + 1,
            "startSurah": start[0],
            "startAyah": start[1],
        }
        for index, start in enumerate(juz_starts)
    ]
    catalog = {
        "schemaVersion": 1,
        "edition": "Tanzil Uthmani 1.1",
        "textSource": {
            "url": TEXT_URL,
            "sha256": TEXT_SHA256,
            "license": "Creative Commons Attribution 3.0",
        },
        "metadataSource": {
            "url": METADATA_URL,
            "version": metadata_root.attrib["version"],
            "sha256": METADATA_SHA256,
            "license": "Creative Commons Attribution 3.0",
        },
        "copyrightNotice": (
            "Tanzil Quran Text. Copyright (C) 2007-2021 Tanzil Project. "
            "License: Creative Commons Attribution 3.0. "
            "Source: https://tanzil.net/"
        ),
        "metadataCopyrightNotice": (
            "(C) 2008-2009 Tanzil.info. Metadata license: Creative Commons "
            "Attribution 3.0. Source: https://tanzil.net/"
        ),
        "surahs": surahs,
        "juzs": juzs,
        "pages": pages,
    }
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(
        json.dumps(catalog, ensure_ascii=False, separators=(",", ":")) + "\n",
        encoding="utf-8",
    )
    output_sha256 = hashlib.sha256(OUTPUT.read_bytes()).hexdigest()
    print(
        "Built 114 surahs, 6,236 ayahs, 30 juz, and 604 pages "
        f"at {OUTPUT.relative_to(ROOT)} (sha256 {output_sha256})."
    )


if __name__ == "__main__":
    main()
