import json
import re
from pathlib import Path

ROOT = Path(r"c:/Users/deric/translation_app_ui")
SINAMA_PATH = ROOT / "lib/data/sinama_data.dart"
CEBUANO_PATH = ROOT / "lib/data/cebuano_data.dart"
TAGALOG_PATH = ROOT / "lib/data/tagalog_data.dart"
ENGLISH_PATH = ROOT / "lib/data/english_data.dart"

changes = json.loads((ROOT / "red_changes.json").read_text(encoding="utf-8"))

sinama_text = SINAMA_PATH.read_text(encoding="utf-8")

entry_pattern = re.compile(
    r"Sinama\(\s*\n"
    r"\s*falsiID:\s*(\d+),\s*\n"
    r"\s*word:\s*\"(.*?)\",\s*\n"
    r"\s*vLocation:\s*\"(.*?)\",\s*\n"
    r"\s*translation:\s*<int>\[(.*?)\],",
    re.DOTALL,
)

entries = []
for m in entry_pattern.finditer(sinama_text):
    ids_raw = [x.strip() for x in m.group(4).split(",") if x.strip()]
    entries.append(
        {
            "falsiID": int(m.group(1)),
            "word": m.group(2),
            "translation": [int(x) for x in ids_raw],
        }
    )


def escape_dart(value: str) -> str:
    return value.replace("\\", "\\\\").replace('"', '\\"')


def update_sinama_word(text: str, falsi_id: int, new_word: str) -> str:
    pattern = re.compile(
        rf"(falsiID:\s*{falsi_id},\s*\n\s*word:\s*\")(.*?)(\",)",
        re.MULTILINE,
    )
    replacement = rf"\1{escape_dart(new_word)}\3"
    new_text, count = pattern.subn(replacement, text, count=1)
    if count != 1:
        raise RuntimeError(f"Failed to update sinama falsiID={falsi_id}")
    return new_text


def parse_map(path: Path) -> dict[int, str]:
    text = path.read_text(encoding="utf-8")
    result: dict[int, str] = {}
    for m in re.finditer(r'^\s*(\d+):\s*"(.*?)",\s*$', text, re.MULTILINE):
        result[int(m.group(1))] = m.group(2)
    return result


def update_map_value(text: str, key_id: int, new_value: str, map_name: str) -> str:
    pattern = re.compile(rf'(^\s*{key_id}:\s*\")(.*?)(\",\s*$)', re.MULTILINE)
    replacement = rf"\1{escape_dart(new_value)}\3"
    new_text, count = pattern.subn(replacement, text, count=1)
    if count != 1:
        raise RuntimeError(f"Failed to update {map_name} key={key_id}")
    return new_text


def pick_target_id(candidate_ids: list[int], language_map: dict[int, str], new_value: str, falsi_id: int) -> int:
    for key in candidate_ids:
        if language_map.get(key) == new_value:
            return key
    if candidate_ids:
        return candidate_ids[0]
    raise RuntimeError(f"No translation IDs for falsiID={falsi_id}")


cebuano_map = parse_map(CEBUANO_PATH)
tagalog_map = parse_map(TAGALOG_PATH)
english_map = parse_map(ENGLISH_PATH)

cebuano_text = CEBUANO_PATH.read_text(encoding="utf-8")
tagalog_text = TAGALOG_PATH.read_text(encoding="utf-8")
english_text = ENGLISH_PATH.read_text(encoding="utf-8")

skipped_rows: list[int] = []

# Excel row 2 corresponds to the first Sinama entry in order.
for item in changes:
    row = item["row"]
    idx = row - 2
    if idx < 0 or idx >= len(entries):
        skipped_rows.append(row)
        continue

    entry = entries[idx]
    falsi_id = entry["falsiID"]
    candidate_ids = entry["translation"]

    sinama_text = update_sinama_word(sinama_text, falsi_id, item["sinama"])

    cebuano_id = pick_target_id(candidate_ids, cebuano_map, item["cebuano"], falsi_id)
    tagalog_id = pick_target_id(candidate_ids, tagalog_map, item["tagalog"], falsi_id)
    english_id = pick_target_id(candidate_ids, english_map, item["english"], falsi_id)

    cebuano_text = update_map_value(cebuano_text, cebuano_id, item["cebuano"], "cebuano")
    tagalog_text = update_map_value(tagalog_text, tagalog_id, item["tagalog"], "tagalog")
    english_text = update_map_value(english_text, english_id, item["english"], "english")

    cebuano_map[cebuano_id] = item["cebuano"]
    tagalog_map[tagalog_id] = item["tagalog"]
    english_map[english_id] = item["english"]

SINAMA_PATH.write_text(sinama_text, encoding="utf-8")
CEBUANO_PATH.write_text(cebuano_text, encoding="utf-8")
TAGALOG_PATH.write_text(tagalog_text, encoding="utf-8")
ENGLISH_PATH.write_text(english_text, encoding="utf-8")

applied_count = len(changes) - len(skipped_rows)
if skipped_rows:
    print(
        f"Applied {applied_count} red-font changes to the 4 language files. "
        f"Skipped rows with no matching code entry: {skipped_rows}"
    )
else:
    print(f"Applied {applied_count} red-font changes to the 4 language files.")
