---
title: "Notch App V1: Native Bridge Contract"
type: 🟣 reference
tags: [notch, contract]
status: 🟢 active
---

# Native Bridge

Channel `notch/core`, both directions, standard codec.

## Dart to native

| Method | Arguments | Result |
|---|---|---|
| `setPill` | `x,y,w,h` (logical hover area), `parts` list of `[x,y,w,h]` that exist, `clickThrough`, `focus` | null |
| `configure` | `tuning` map, `bindings` map, `profiles` map (exe → bindings), `excludedApps` list | null |
| `setDock` | `dock,along,fx,fy,cw,ch,pillW,pillH,monitor,hideFull` | `{pivot,cross,up}` |
| `beginMove` | none | null; emits `moved` when let go |
| `monitors` | none | list of `{w,h,primary}` |
| `listen` | bool: report triggers as `trigger{id}` instead of acting | null |
| `toolLook` | `dark,color` for tool window title bars | null |
| `windowsLook` | none | `{accent,light}` |
| `autoStart`, `setAutoStart` | none, bool | bool |
| `setCaptureExcluded` | bool | null |
| `runAction` | action string | null |
| `open` | `target` | bool |
| `paste` | `text`, `restore` | null |
| `setClipboard` | text | null |
| `watchClipboard`, `watchMedia` | bool | null |
| `mediaSeek` | milliseconds | null |
| `audioState` | none | `{volume,muted,micMuted}` |
| `setVolume`, `setMute`, `setMicMute` | double, bool, bool | null |
| `audioSessions` | none | list of `{pid,name,volume,muted}` |
| `setSession` | `pid,volume,muted` | null |
| `stats` | none | `{cpu,ramUsed,ramTotal,battery,charging}` |
| `keepAwake` | bool | null |
| `dragOut` | list of paths | null |
| `targetWindow` | none | `{title,exe,pid,pinned,ghost}` or null |
| `killTarget` | pid | bool |
| `hookStats` | none | `{count,p99us,maxus}` |
| `stickyArea` | none | `{x,y,w,h,scale}`, primary work area in physical pixels |
| `syncStickies` | `palette` (6 RGB ints), `names`, `items` list of `{id,text,title,c,x,y,w,h,folded,top}` | null |
| `commitStickies`, `raiseStickies` | none | null |
| `editSticky` | note id | null |
| `openWindow` | `id,title,w,h,minW,minH,borderless,top` | null |
| `closeWindow` | id | null |
| `postWindow` | `id,data` (JSON text) | null |
| `mediaCommand`, `openPlayer` | command, none | null |
| `clipImages` | folder for copied pictures, empty for none | null |
| `pasteImage`, `copyImage` | path | null |
| `ambient` | `sounds` list, `volume` | null |
| `snapPreview` | `zone` (`x,y,w,h` in thousandths, empty hides), `color` | null |
| `quit` | none | null |

### Files and system (island and tool windows)

| Method | Arguments | Result |
|---|---|---|
| `thumbnail` | `path,size` | PNG bytes |
| `convertImage` | `path,out,quality,scale,maxSide,rotate` | `{error,paths}` |
| `readText`, `pdfPages` | `path`; `path,stem,max,width` | `{error,paths,text}` |
| `recycle`, `mailFiles`, `copyFiles`, `shareFiles` | `paths` | `{error}` |
| `printFile`, `showInFolder`, `openWith` | `path`, and `app` | `{error}` |
| `openHandlers`, `imageSize` | `path` | list |
| `pickFolder`, `pickFiles`, `saveAs` | `title,name,pattern,file,many` | path or list |
| `protect`, `unprotect` | bytes | bytes; empty when refused |
| `networkName`, `localZone` | none | text |
| `zoneOffsets` | `zones` list, `at` list (ms) | minutes for each zone and moment; 99999 unknown |

## Native to Dart

`hover {inside}`, `ui {id}`, `clip {text,sourceExe}` or `clip {image,w,h,sourceExe}`, `media {title,artist,album,app,playing,position,duration,canSeek,shuffle,repeat,art?}` or null (`art` bytes only when the track changes), `volume {volume,muted}`, `mic {muted}`, `caps {on}`, `power {battery,charging}`, `drop {paths,x,y}`, `dragOver`, `dragMove {x,y,count}`, `dragLeave`, `collapse`, `display`, `dock {pivot,cross,up}`, `moved {dock,along,fx,fy}`, `trigger {id}`, `look`, `sticky {id,event,x,y,w,h,c,line,text}` (`place`, `fold`, `top`, `unpin`, `color`, `text`, `check`, `open`), `window {id,event,data}` (`message`, `closed`).

Tool windows use channel `notch/window`: `send`, `keepOnTop`, `hideFromCapture`, `drag`, `resize`, `minimise` and `close` out, `message` and `drop` in. Their only peer is the island.

## Actions

`keys:ctrl+c`, `media:toggle|next|prev`, `volume:up|down|mute`, `mic:toggle`, `window:pin|center|ghost|ghost-up|ghost-down|min|max|close|left|right|top|bottom`, `window:zone:x,y,w,h` (thousandths), `desktop:next|prev|taskview|show`, `sys:lock`, `ui:<panel>`, `ui:win-<window>`, `ui:open:<path>`, `ui:snippet:<title>`.

## Distill
- **Overwatch**: The only Dart/native boundary.
- **Input**: Types above.
- **Processing & Cost**: Asynchronous messages.
- **Output & Goal**: A mockable interface.
