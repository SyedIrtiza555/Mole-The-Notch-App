#include "media.h"

#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.Control.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.Streams.h>

#include <atomic>
#include <chrono>
#include <cstdlib>
#include <thread>

namespace notch {

using namespace winrt::Windows::Media::Control;
using Manager = GlobalSystemMediaTransportControlsSessionManager;
using SessionT = GlobalSystemMediaTransportControlsSession;
using Status = GlobalSystemMediaTransportControlsSessionPlaybackStatus;

namespace {

constexpr uint32_t kMaxArt = 4 * 1024 * 1024;

std::vector<uint8_t> ReadArt(
    const winrt::Windows::Storage::Streams::IRandomAccessStreamReference& r) {
  std::vector<uint8_t> out;
  if (!r) return out;
  try {
    const auto s = r.OpenReadAsync().get();
    if (s.Size() == 0 || s.Size() > kMaxArt) return out;
    const auto n = (uint32_t)s.Size();
    winrt::Windows::Storage::Streams::DataReader reader(s);
    reader.LoadAsync(n).get();
    out.resize(reader.UnconsumedBufferLength());
    if (!out.empty()) reader.ReadBytes(out);
  } catch (const winrt::hresult_error&) {
    out.clear();  // no cover is fine
  }
  return out;
}

int64_t Ms(winrt::Windows::Foundation::TimeSpan t) {
  return std::chrono::duration_cast<std::chrono::milliseconds>(t).count();
}

}  // namespace

struct Media::Impl {
  std::atomic<int64_t> seek{-1};
  std::atomic<bool> shuffle{false}, repeat{false};
  std::thread thread;
  HANDLE changed = CreateEventW(nullptr, FALSE, FALSE, nullptr);
  HANDLE stop = CreateEventW(nullptr, TRUE, FALSE, nullptr);

  ~Impl() {
    CloseHandle(changed);
    CloseHandle(stop);
  }

  void Run(HWND notify) {
    winrt::init_apartment();
    try {
      Watch(notify);
    } catch (const winrt::hresult_error&) {
      // Media control is unavailable on this system; stay silent.
    }
    winrt::uninit_apartment();
  }

  void Watch(HWND notify) {
    const auto op = Manager::RequestAsync();
    while (op.Status() == winrt::Windows::Foundation::AsyncStatus::Started)
      if (WaitForSingleObject(stop, 20) == WAIT_OBJECT_0) return;
    const Manager mgr = op.GetResults();

    const HANDLE ev = changed;
    const auto r0 = mgr.CurrentSessionChanged(
        winrt::auto_revoke, [ev](auto&&, auto&&) { SetEvent(ev); });
    SessionT session{nullptr};
    SessionT::MediaPropertiesChanged_revoker r1;
    SessionT::PlaybackInfoChanged_revoker r2;
    SessionT::TimelinePropertiesChanged_revoker r3;
    ULONGLONG sent_at = 0;
    std::wstring art_for;
    bool had_art = false;
    MediaInfo last;
    bool first = true;
    const HANDLE waits[] = {stop, changed};

    for (;;) {
      MediaInfo info;
      try {
        const SessionT cur = mgr.GetCurrentSession();
        if (cur != session) {
          session = cur;
          if (cur) {
            r1 = cur.MediaPropertiesChanged(
                winrt::auto_revoke, [ev](auto&&, auto&&) { SetEvent(ev); });
            r2 = cur.PlaybackInfoChanged(
                winrt::auto_revoke, [ev](auto&&, auto&&) { SetEvent(ev); });
            r3 = cur.TimelinePropertiesChanged(
                winrt::auto_revoke, [ev](auto&&, auto&&) { SetEvent(ev); });
          } else {
            r1.revoke();
            r2.revoke();
            r3.revoke();
          }
        }
        if (cur) {
          const int64_t to = seek.exchange(-1);
          if (to >= 0) cur.TryChangePlaybackPositionAsync(to * 10000).get();
          if (shuffle.exchange(false)) {
            const auto on = cur.GetPlaybackInfo().IsShuffleActive();
            cur.TryChangeShuffleActiveAsync(!(on && on.Value())).get();
          }
          if (repeat.exchange(false)) {
            using Mode = winrt::Windows::Media::MediaPlaybackAutoRepeatMode;
            const auto m = cur.GetPlaybackInfo().AutoRepeatMode();
            const Mode now = m ? m.Value() : Mode::None;
            cur.TryChangeAutoRepeatModeAsync(now == Mode::None   ? Mode::List
                                             : now == Mode::List ? Mode::Track
                                                                 : Mode::None)
                .get();
          }
          const auto p = cur.TryGetMediaPropertiesAsync().get();
          info.title = p.Title();
          info.artist = p.Artist();
          info.playing =
              cur.GetPlaybackInfo().PlaybackStatus() == Status::Playing;
          info.has = !info.title.empty();
          info.album = p.AlbumTitle();
          info.app = cur.SourceAppUserModelId();
          const auto pb = cur.GetPlaybackInfo();
          if (pb.Controls().IsShuffleEnabled()) {
            const auto s = pb.IsShuffleActive();
            info.shuffle = s && s.Value() ? 1 : 0;
          }
          if (pb.Controls().IsRepeatEnabled()) {
            const auto r = pb.AutoRepeatMode();
            info.repeat = r ? (int)r.Value() : 0;  // none, track, list
          }
          info.can_seek = cur.GetPlaybackInfo().Controls()
                              .IsPlaybackPositionEnabled();
          const auto tl = cur.GetTimelineProperties();
          info.duration_ms = Ms(tl.EndTime() - tl.StartTime());
          info.position_ms = Ms(tl.Position() - tl.StartTime());
          if (info.playing && info.duration_ms > 0) {
            // Players report rarely; bring the reading up to now.
            const auto age = winrt::clock::now() - tl.LastUpdatedTime();
            const int64_t ms = Ms(age);
            if (ms > 0 && ms < info.duration_ms) info.position_ms += ms;
          }
          const std::wstring key = info.title + L"\n" + info.artist;
          if (info.has && (key != art_for || !had_art)) {
            auto art = ReadArt(p.Thumbnail());
            // Some players publish the cover a moment after the title.
            if (key != art_for || !art.empty()) {
              info.new_art = true;
              had_art = !art.empty();
              info.art = std::move(art);
              art_for = key;
            }
          }
        }
      } catch (const winrt::hresult_error&) {
        info = MediaInfo{};  // the player went away mid-query
      }
      const ULONGLONG tick = GetTickCount64();
      const int64_t expect =
          last.position_ms + (last.playing ? (int64_t)(tick - sent_at) : 0);
      const bool jumped = std::llabs(info.position_ms - expect) > 1500;
      if (first || info.new_art || jumped || info.shuffle != last.shuffle ||
          info.repeat != last.repeat || info.album != last.album ||
          info.app != last.app || info.can_seek != last.can_seek ||
          info.duration_ms != last.duration_ms || info.has != last.has || info.playing != last.playing ||
          info.title != last.title || info.artist != last.artist) {
        first = false;
        sent_at = tick;
        auto* p = new MediaInfo(info);
        info.art.clear();
        last = info;
        if (!PostMessageW(notify, kMsg, 0, (LPARAM)p)) delete p;
      }
      if (WaitForMultipleObjects(2, waits, FALSE, INFINITE) == WAIT_OBJECT_0)
        return;
    }
  }
};

Media::Media() = default;
Media::~Media() { Stop(); }

void Media::Start(HWND notify) {
  if (impl_) return;
  impl_ = std::make_unique<Impl>();
  impl_->thread = std::thread([i = impl_.get(), notify] { i->Run(notify); });
}

void Media::Seek(int64_t ms) {
  if (!impl_) return;
  impl_->seek = ms;
  SetEvent(impl_->changed);
}

void Media::Command(const std::string& cmd) {
  if (!impl_) return;
  if (cmd == "shuffle") impl_->shuffle = true;
  if (cmd == "repeat") impl_->repeat = true;
  SetEvent(impl_->changed);
}

void Media::Stop() {
  if (!impl_) return;
  SetEvent(impl_->stop);
  impl_->thread.join();
  impl_.reset();
}

}  // namespace notch
