"""Testing sessions: read what a NOTCH_TRACE build recorded, add your notes,
hand a block to a live Claude session, or write the full report.

  python tool/session.py note "the tray jumped when I dropped"
  python tool/session.py send [minutes=3] ["comment"]   -> reports/sessions/inbox/
  python tool/session.py report                          -> reports/sessions/<session>.md

Reads the newest file in <data>\\sessions (NOTCH_DATA_DIR, else
%LOCALAPPDATA%\\NotchApp). Standard library only.
"""
import collections
import datetime as dt
import json
import os
import pathlib
import re
import sys

REPO = pathlib.Path(__file__).resolve().parent.parent
OUT = REPO / "reports" / "sessions"


def data_dir():
    d = os.environ.get("NOTCH_DATA_DIR") or os.path.join(os.environ.get("LOCALAPPDATA", ""), "NotchApp")
    return pathlib.Path(d) / "sessions"


def newest():
    files = sorted(p for p in data_dir().glob("*.jsonl") if not p.name.endswith(".notes.jsonl"))
    if not files:
        sys.exit(f"no session in {data_dir()}; run: flutter run -d windows --dart-define=NOTCH_TRACE=1")
    return files[-1]


def when(e):
    return dt.datetime.fromisoformat(e["t"].replace("Z", "+00:00"))


def load(f):
    events = []
    for p in (f, f.with_suffix(".notes.jsonl")):
        if p.exists():
            for line in p.read_text(encoding="utf-8").splitlines():
                try:
                    events.append(json.loads(line))
                except ValueError:
                    pass  # a line cut by a crash
    return sorted(events, key=when)


def where_in_code(e):
    """The project file and line an error points at, if Flutter named one."""
    m = re.search(r"file:///\S*?/(lib/\S+?\.dart):(\d+)", e.get("d", ""))
    return f"{m.group(1)}:{m.group(2)}" if m else "?"


def line(e):
    t = when(e).astimezone().strftime("%H:%M:%S")
    k = e["k"]
    if k == "tap":
        return f"{t} tap     {e['l']}"
    if k == "pill":
        return f"{t} island  {e['m']} {e.get('p', '')}"
    if k == "window":
        return f"{t} window  {e['id']} {e['e']}"
    if k == "error":
        return f"{t} ERROR   [{e.get('w', '?')}] {e['m'].splitlines()[0][:160]}  @ {where_in_code(e)}"
    if k == "slow":
        return f"{t} slow    {e['ms']} ms frame [{e.get('w', '?')}]"
    if k == "mem":
        return f"{t} memory  {e['mb']} MB"
    if k == "note":
        return f"{t} NOTE    {e['text']}"
    return f"{t} {k} {e}"


def timeline(events):
    out, last_mb = [], None
    for e in events:
        if e["k"] == "mem":  # only real moves, not every 10 s
            if last_mb is not None and abs(e["mb"] - last_mb) < 20:
                continue
            last_mb = e["mb"]
        out.append(line(e))
    return out


def errors(events):
    """Each distinct error once: count, place in code, and the taps before it."""
    seen = collections.OrderedDict()
    taps = []
    for e in events:
        if e["k"] == "tap":
            taps.append(e["l"])
        if e["k"] == "error":
            key = e["m"].splitlines()[0]
            if key not in seen:
                seen[key] = {"n": 0, "at": where_in_code(e), "after": taps[-3:], "w": e.get("w", "?")}
            seen[key]["n"] += 1
    return seen


def ranking(events):
    """Taps per control, with a tier for progressive disclosure."""
    count = collections.Counter(e["l"] for e in events if e["k"] == "tap")
    total = sum(count.values()) or 1
    rows = []
    for label, n in count.most_common():
        share = n / total
        tier = "front" if share >= .10 else "one step" if share >= .02 else "under More"
        rows.append(f"| {label} | {n} | {share:.0%} | {tier} |")
    return rows


def report(events, title):
    errs = errors(events)
    mem = [e["mb"] for e in events if e["k"] == "mem"]
    slow = [e for e in events if e["k"] == "slow"]
    md = [f"# {title}", ""]
    md += [f"- events: {len(events)}, taps: {sum(e['k'] == 'tap' for e in events)}, "
           f"errors: {sum(v['n'] for v in errs.values())} ({len(errs)} kinds), slow frames: {len(slow)}"]
    if mem:
        md += [f"- memory: {min(mem)}-{max(mem)} MB, last {mem[-1]} MB"]
    notes = [e for e in events if e["k"] == "note"]
    if notes:
        md += ["", "## Notes", *[f"- {line(e)}" for e in notes]]
    if errs:
        md += ["", "## Errors", "| Error | Times | Code | Engine | Taps before |", "|---|---|---|---|---|"]
        md += [f"| {k[:120]} | {v['n']} | {v['at']} | {v['w']} | {' > '.join(v['after'])} |" for k, v in errs.items()]
    rank = ranking(events)
    if rank:
        md += ["", "## Use (taps)", "| Control | Taps | Share | Tier |", "|---|---|---|---|", *rank]
    md += ["", "## Timeline", "```", *timeline(events), "```", ""]
    return "\n".join(md)


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "report"
    f = newest()
    now = dt.datetime.now(dt.timezone.utc)
    stamp = now.isoformat().replace("+00:00", "Z")
    if cmd == "note":
        with open(f.with_suffix(".notes.jsonl"), "a", encoding="utf-8") as n:
            n.write(json.dumps({"t": stamp, "k": "note", "text": " ".join(argv[2:])}) + "\n")
        print("noted")
    elif cmd == "send":
        minutes = int(argv[2]) if len(argv) > 2 and argv[2].isdigit() else 3
        comment = " ".join(argv[3 if len(argv) > 2 and argv[2].isdigit() else 2:])
        events = [e for e in load(f) if when(e) >= now - dt.timedelta(minutes=minutes)]
        if comment:
            events.append({"t": stamp, "k": "note", "text": comment})
        box = OUT / "inbox"
        box.mkdir(parents=True, exist_ok=True)
        out = box / f"{stamp.replace(':', '-')}.md"
        out.write_text(report(events, f"Block: last {minutes} min of {f.stem}"), encoding="utf-8")
        print(out)
    else:
        OUT.mkdir(parents=True, exist_ok=True)
        out = OUT / f"{f.stem}.md"
        out.write_text(report(load(f), f"Session {f.stem}"), encoding="utf-8")
        print(out)


if __name__ == "__main__":
    main(sys.argv)
