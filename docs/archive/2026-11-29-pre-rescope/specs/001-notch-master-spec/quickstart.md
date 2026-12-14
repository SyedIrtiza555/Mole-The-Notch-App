# Quickstart: Notch App V1.0 (Windows 11)

## Prerequisites
- Windows 11 (`22H2` or newer)
- Flutter SDK (`3.24+`, Windows desktop enabled)
- Visual Studio 2022 Build Tools ("Desktop development with C++" + Windows 11 SDK)

## Run in Development (Portable Mode)
Create a `./data` directory to isolate all config/history inside the workspace:

```powershell
New-Item -ItemType Directory -Force -Path .\data
```

Run the unit & widget test suite:

```powershell
flutter test
```

Launch the Windows desktop app:

```powershell
flutter run -d windows
```

## Build Portable Release Executable
```powershell
flutter build windows --release
```

Output lives in `build\windows\x64\runner\Release\` — copy that folder anywhere alongside a `data\` subfolder for a 100% zero-installer portable setup.
