"""Self-check for session.py: python tool/session_test.py"""
import json
import os
import pathlib
import sys
import tempfile

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import session  # noqa: E402

tmp = pathlib.Path(tempfile.mkdtemp())
os.environ["NOTCH_DATA_DIR"] = str(tmp)
session.OUT = tmp / "out"
(tmp / "sessions").mkdir()
err = "Another exception\n#0 x (file:///C:/p/Notch%20App/lib/tray_panel.dart:188:18)"
lines = [
    {"t": "2099-01-01T10:00:00Z", "k": "mem", "mb": 100},
    {"t": "2099-01-01T10:00:01Z", "k": "tap", "l": "Open Notes"},
    {"t": "2099-01-01T10:00:02Z", "k": "tap", "l": "New note"},
    {"t": "2099-01-01T10:00:03Z", "k": "error", "w": "island", "m": "Cannot interpolate", "d": err},
    {"t": "2099-01-01T10:00:04Z", "k": "error", "w": "island", "m": "Cannot interpolate", "d": err},
    {"t": "2099-01-01T10:00:10Z", "k": "mem", "mb": 105},
    {"t": "2099-01-01T10:00:20Z", "k": "mem", "mb": 140},
]
(tmp / "sessions" / "s1.jsonl").write_text("\n".join(map(json.dumps, lines)) + "\nbroken{\n", encoding="utf-8")

session.main(["", "note", "the", "tray", "jumped"])
session.main(["", "report"])
md = (session.OUT / "s1.md").read_text(encoding="utf-8")
assert "errors: 2 (1 kinds)" in md, md
assert "| Cannot interpolate | 2 | lib/tray_panel.dart:188 | island | Open Notes > New note |" in md, md
assert "NOTE    the tray jumped" in md, md
assert "| New note | 1 | 50% | front |" in md, md
assert md.count("memory  ") == 2, md  # 105 MB is too small a move to list
assert "memory: 100-140 MB, last 140 MB" in md, md

# A block holds only recent events: these are from 2099, so it is everything after now.
session.main(["", "send", "5", "look", "here"])
box = list((session.OUT / "inbox").glob("*.md"))
assert len(box) == 1 and "NOTE    look here" in box[0].read_text(encoding="utf-8")
print("session.py ok")
