"""Copies Hugeicons (free, Stroke Rounded, MIT, Halal Labs) path data into
lib/core/icons.dart, so Notch keeps its own light icon drawing and ships no
icon package. Run after changing MAP:

  python tool/hugeicons.py <path to hugeicons-x.y.z/lib/styles/stroke_rounded.dart>

Icons not in MAP keep their own drawing (dock diagrams, filled media keys).
"""
import re
import sys

MAP = {
    'flag': 'Flag01', 'chart': 'ChartHistogram', 'emoji': 'Smile', 'tag': 'Tag01',
    'mapPin': 'Location01', 'ring': 'CircleArrowReload01', 'funnel': 'FilterHorizontal',
    'archive': 'Archive02', 'timeline': 'Timeline', 'sort': 'Sorting01', 'download': 'Download04',
    'about': 'InformationCircle', 'record': 'Record', 'home': 'Home01', 'search': 'Search01',
    'clip': 'Clipboard', 'code': 'SourceCode', 'snippet': 'TextAlignLeft', 'note': 'Note',
    'sticky': 'StickyNote01', 'shelf': 'Inbox', 'timer': 'Timer01', 'snap': 'Layout02',
    'keys': 'Keyboard', 'settings': 'Settings01', 'plus': 'Add01', 'x': 'Cancel01',
    'check': 'Tick02', 'trash': 'Delete02', 'edit': 'PencilEdit02', 'pin': 'Pin', 'open': 'LinkSquare02',
    'again': 'Refresh', 'eye': 'View', 'eyeOff': 'ViewOff', 'fold': 'ArrowShrink02',
    'unfold': 'ArrowExpand02', 'free': 'Move', 'grid': 'GridView', 'edge': 'LayoutRight',
    'stack': 'Layers01', 'sidebar': 'SidebarLeft', 'chev': 'ArrowRight01', 'grip': 'DragDropVertical',
    'list': 'LeftToRightListBullet', 'lines': 'Menu01', 'folder': 'Folder01', 'volume': 'VolumeHigh',
    'volumeOff': 'VolumeMute02', 'mic': 'Mic01', 'micOff': 'MicOff01', 'cup': 'Coffee02',
    'wave': 'AudioWave01', 'battery': 'BatteryFull', 'plug': 'Plug01', 'leaf': 'Leaf01',
    'caps': 'ArrowUpBig', 'drop': 'Droplet', 'move': 'Move', 'centre': 'AlignBoxMiddleCenter',
    'left': 'AlignLeft', 'right': 'AlignRight', 'top': 'AlignTop', 'bottom': 'AlignBottom',
    'max': 'Maximize01', 'min': 'Remove01', 'ban': 'Cancel01', 'shield': 'Shield01',
    'palette': 'PaintBoard', 'power': 'Logout01', 'loop': 'Repeat', 'calendar': 'Calendar03',
    'palm': 'Beach', 'target': 'Target02', 'bell': 'Notification03', 'prevDay': 'ArrowLeft01',
    'nextDay': 'ArrowRight01', 'columns': 'Layout03', 'week': 'Calendar01', 'copy': 'Copy01',
    'enter': 'ArrowTurnBackward', 'globe': 'Globe02', 'zz': 'Sleeping', 'compress': 'FileZip',
    'zip': 'Archive', 'ocr': 'TextFont', 'merge': 'Merge', 'split': 'Split', 'resize': 'ResizeFieldRectangle',
    'rotate': 'Rotate01', 'noPlace': 'LocationOffline01', 'lock': 'SquareLock02', 'rename': 'TextCreation',
    'moveTo': 'FolderExport', 'path': 'Route01', 'mail': 'Mail01', 'print': 'Printer', 'dir': 'FolderOpen',
    'apps': 'DashboardSquare01', 'text': 'TextFont', 'link': 'Link01', 'share': 'Share08',
    'info': 'InformationCircle', 'image': 'Image01', 'colour': 'ColorPicker', 'paste': 'ClipboardPaste',
    'more': 'MoreHorizontal', 'small': 'Minimize01', 'wide': 'Maximize02', 'large': 'Maximize01',
    'undo': 'Undo02', 'mixer': 'SlidersVertical', 'clock': 'Clock01', 'prompter': 'Presentation01',
    'work': 'Briefcase01', 'heart': 'Favourite', 'plane': 'Airplane01', 'wifi': 'Wifi01',
    'star': 'Star', 'rain': 'CloudAngledRain', 'sun': 'Sun03', 'moon': 'Moon02', 'video': 'Video01',
    'shuffle': 'Shuffle', 'repeat': 'RepeatOne01', 'headphones': 'Headphones', 'lyrics': 'MusicNote03',
    'mini': 'PictureInPictureOn', 'offline': 'WifiOff01', 'tune': 'Settings05', 'warn': 'Alert02',
    'puzzle': 'Puzzle', 'pc': 'ComputerDesk01', 'person': 'UserCircle', 'cloud': 'Cloud',
    'google': 'Google', 'microsoft': 'Microsoft', 'github': 'Github', 'signOut': 'Logout03',
    'back': 'ArrowLeft02', 'import_': 'FileImport', 'export_': 'FileExport', 'sync': 'Exchange01',
    'taskview': 'DashboardSquare03', 'up': 'ArrowUp01', 'bold': 'TextBold', 'italic': 'TextItalic',
    'strike': 'TextStrikethrough', 'mark': 'Highlighter', 'quote': 'QuoteUp', 'heading': 'Heading',
    'file': 'File02', 'bowl': 'RiceBowl01', 'arrow': 'ArrowRight02',
}


def num(a, k, d=0.0):
    v = a.get(k)
    return float(v) if v is not None else d


def as_path(kind, a):
    """One element as SVG path data Notch's parser reads (M L H V C S Q A Z)."""
    if kind == 'path':
        return a['d']
    if kind in ('circle', 'ellipse'):
        cx, cy = num(a, 'cx'), num(a, 'cy')
        rx = num(a, 'r', num(a, 'rx'))
        ry = num(a, 'r', num(a, 'ry'))
        return (f'M{cx - rx} {cy}A{rx} {ry} 0 1 0 {cx + rx} {cy}'
                f'A{rx} {ry} 0 1 0 {cx - rx} {cy}Z')
    if kind == 'rect':
        x, y, w, h = num(a, 'x'), num(a, 'y'), num(a, 'width'), num(a, 'height')
        r = min(num(a, 'rx'), w / 2, h / 2)
        if r == 0:
            return f'M{x} {y}H{x + w}V{y + h}H{x}Z'
        return (f'M{x + r} {y}H{x + w - r}A{r} {r} 0 0 1 {x + w} {y + r}V{y + h - r}'
                f'A{r} {r} 0 0 1 {x + w - r} {y + h}H{x + r}A{r} {r} 0 0 1 {x} {y + h - r}'
                f'V{y + r}A{r} {r} 0 0 1 {x + r} {y}Z')
    raise ValueError(kind)


def icons(src):
    """name -> list of (kind, attributes) from the package's generated file."""
    out = {}
    for m in re.finditer(r"static const List<List<dynamic>> strokeRounded(\w+) = \[(.*?)\n  \];", src, re.S):
        parts = []
        for e in re.finditer(r"\[\s*'(\w+)',\s*\{(.*?)\},?\s*\]", m.group(2), re.S):
            attrs = dict(re.findall(r"'([\w-]+)':\s*'([^']*)'", e.group(2)))
            parts.append((e.group(1), attrs))
        out[m.group(1)] = parts
    return out


def main(styles, target='lib/core/icons.dart'):
    found = icons(open(styles, encoding='utf-8').read())
    missing = [f'{k} -> {v}' for k, v in MAP.items() if v not in found]
    if missing:
        sys.exit('not in Hugeicons:\n  ' + '\n  '.join(missing))
    dart = open(target, encoding='utf-8', newline='').read()
    done = 0
    for ours, theirs in MAP.items():
        d = ''.join(as_path(k, a) for k, a in found[theirs] if k in ('path', 'circle', 'ellipse', 'rect'))
        pat = re.compile(r"(  static const " + re.escape(ours) + r" =\s*)IcData\(\s*(?:'[^']*'\s*)+\);", re.S)
        dart, n = pat.subn(lambda m: f"{m.group(1)}IcData('{d}'); // Hugeicons {theirs}", dart)
        done += n
    open(target, 'w', encoding='utf-8', newline='').write(dart)
    print(f'{done} of {len(MAP)} icons now Hugeicons')


if __name__ == '__main__':
    main(sys.argv[1])
