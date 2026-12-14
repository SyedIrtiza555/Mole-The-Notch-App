#ifndef NOTCH_AUDIO_H_
#define NOTCH_AUDIO_H_

#include <windows.h>

#include <endpointvolume.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>

#include <string>
#include <vector>

namespace notch {

struct Session {
  DWORD pid;
  std::string name;
  float volume;
  bool muted;
};

// Platform-thread only, except the OS notifications, which just post.
class Audio {
 public:
  static constexpr UINT kMsgVolume = WM_APP + 20;
  static constexpr UINT kMsgDevice = WM_APP + 21;

  void Start(HWND notify);
  void Stop();
  void Rebind();  // after the default device changed

  bool Get(float* volume, bool* muted);
  void SetVolume(float v);
  void Step(float delta);
  void SetMute(bool m);
  bool MicMuted();
  void SetMicMute(bool m);
  std::vector<Session> Sessions();
  void SetSession(DWORD pid, float volume, bool muted);

 private:
  Microsoft::WRL::ComPtr<IAudioEndpointVolume> Mic();

  HWND notify_ = nullptr;
  Microsoft::WRL::ComPtr<IMMDeviceEnumerator> enum_;
  Microsoft::WRL::ComPtr<IAudioEndpointVolume> out_;
  Microsoft::WRL::ComPtr<IAudioEndpointVolumeCallback> vol_cb_;
  Microsoft::WRL::ComPtr<IMMNotificationClient> dev_cb_;
};

}  // namespace notch

#endif  // NOTCH_AUDIO_H_
