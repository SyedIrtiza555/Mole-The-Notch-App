cmake_minimum_required(VERSION 3.14)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
# C++/WinRT needs exceptions, which the standard settings turn off.
add_library(notch_media STATIC "native/media.cpp" "native/winrt_tools.cpp")
target_compile_features(notch_media PUBLIC cxx_std_20)
target_compile_options(notch_media PRIVATE /EHsc /W3)
target_compile_definitions(notch_media PRIVATE "NOMINMAX")
target_link_libraries(notch_media PUBLIC "windowsapp.lib")

add_executable(${BINARY_NAME} WIN32
  "flutter_window.cpp"
  "main.cpp"
  "tool_window.cpp"
  "native/actions.cpp"
  "native/audio.cpp"
  "file_calls.cpp"
  "native/files.cpp"
  "native/input_engine.cpp"
  "native/speech.cpp"
  "native/stickies.cpp"
  "native/sticky_view.cpp"
  "utils.cpp"
  "win32_window.cpp"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
  "Runner.rc"
  "runner.exe.manifest"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the build version.
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION=\"${FLUTTER_VERSION}\"")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MAJOR=${FLUTTER_VERSION_MAJOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MINOR=${FLUTTER_VERSION_MINOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_PATCH=${FLUTTER_VERSION_PATCH}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_BUILD=${FLUTTER_VERSION_BUILD}")

# Disable Windows macros that collide with C++ standard library functions.
target_compile_definitions(${BINARY_NAME} PRIVATE "NOMINMAX")

# Add dependency libraries and include directories. Add any application-specific
# dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
target_link_libraries(${BINARY_NAME} PRIVATE notch_media "dwmapi.lib" "wtsapi32.lib" "shell32.lib" "ole32.lib" "d2d1.lib" "dwrite.lib" "comctl32.lib" "winmm.lib" "windowscodecs.lib" "crypt32.lib" "shlwapi.lib" "icu.lib" "sapi.lib")
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)
