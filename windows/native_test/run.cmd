@echo off
setlocal
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
for /f "usebackq delims=" %%i in (`"%VSWHERE%" -products * -latest -find VC\Auxiliary\Build\vcvars64.bat`) do call "%%i" >nul
set "OUT=%TEMP%\notch_native_test"
if not exist "%OUT%" mkdir "%OUT%"
cl /nologo /std:c++17 /EHsc /W4 /WX "%~dp0gesture_core_test.cpp" /Fo"%OUT%\t.obj" /Fe"%OUT%\t.exe" || exit /b 1
"%OUT%\t.exe" || exit /b 1
cl /nologo /std:c++17 /EHsc /W4 /WX /DUNICODE /D_UNICODE /DNOMINMAX "%~dp0sticky_test.cpp" "%~dp0..\runner\native\sticky_view.cpp" /Fo"%OUT%\\" /Fe"%OUT%\s.exe" d2d1.lib dwrite.lib windowscodecs.lib ole32.lib user32.lib || exit /b 1
"%OUT%\s.exe" %1 || exit /b 1
cl /nologo /std:c++17 /EHsc /W4 /WX /DNOMINMAX "%~dp0dock_test.cpp" /Fo"%OUT%\d.obj" /Fe"%OUT%\d.exe" || exit /b 1
"%OUT%\d.exe" || exit /b 1
cl /nologo /std:c++20 /EHsc /W3 /DUNICODE /D_UNICODE /DNOMINMAX "%~dp0files_test.cpp" "%~dp0..\runner\native\files.cpp" "%~dp0..\runner\native\winrt_tools.cpp" /Fo"%OUT%\\" /Fe"%OUT%\f.exe" windowsapp.lib windowscodecs.lib icu.lib crypt32.lib shlwapi.lib shell32.lib ole32.lib oleaut32.lib user32.lib gdi32.lib winmm.lib advapi32.lib || exit /b 1
"%OUT%\f.exe"
