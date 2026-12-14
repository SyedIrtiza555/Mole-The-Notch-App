#ifndef RUNNER_FILE_CALLS_H_
#define RUNNER_FILE_CALLS_H_

#include <flutter/encodable_value.h>
#include <windows.h>

#include <functional>
#include <optional>
#include <string>

// File and system calls every window can make. `later` is set instead of a
// value when the work belongs on a worker thread.
struct FileCall {
  std::optional<flutter::EncodableValue> value;
  std::function<flutter::EncodableValue()> later;
  // The worker joins a single-threaded apartment, which shell objects expect.
  bool sta = true;
};
bool HandleFileCall(const std::string& name, const flutter::EncodableMap& args,
                    const flutter::EncodableValue* raw, HWND owner,
                    FileCall* out);

#endif  // RUNNER_FILE_CALLS_H_
