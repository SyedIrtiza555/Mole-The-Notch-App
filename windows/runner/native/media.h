#ifndef NOTCH_MEDIA_H_
#define NOTCH_MEDIA_H_

#include <windows.h>

#include <memory>
#include <string>
#include <vector>

namespace notch {

struct MediaInfo {
  bool has = false, playing = false;
  std::wstring title, artist, album, app;
  int shuffle = -1, repeat = -1;  // -1 when the player has no such control
  int64_t position_ms = 0, duration_ms = 0;
  bool can_seek = false;
  bool new_art = false;  // art below replaces what was sent before
  std::vector<uint8_t> art;
};

// Event-driven Now Playing watcher on its own MTA thread.
class Media {
 public:
  // lparam: MediaInfo*, owned by the receiver.
  static constexpr UINT kMsg = WM_APP + 30;

  Media();
  ~Media();
  void Start(HWND notify);
  void Stop();
  void Seek(int64_t ms);
  // shuffle or repeat: moves to the next state.
  void Command(const std::string& cmd);

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

}  // namespace notch

#endif  // NOTCH_MEDIA_H_
