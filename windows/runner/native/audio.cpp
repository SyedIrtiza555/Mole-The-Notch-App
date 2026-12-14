#include "audio.h"

#include <audiopolicy.h>
#include <wrl/implements.h>

#include <algorithm>
#include <set>

#include "util.h"

using Microsoft::WRL::ComPtr;

namespace notch {
namespace {

template <typename I>
using Com = Microsoft::WRL::RuntimeClass<
    Microsoft::WRL::RuntimeClassFlags<Microsoft::WRL::ClassicCom>, I>;

class VolumeCallback : public Com<IAudioEndpointVolumeCallback> {
 public:
  explicit VolumeCallback(HWND h) : hwnd_(h) {}
  STDMETHODIMP OnNotify(PAUDIO_VOLUME_NOTIFICATION_DATA) override {
    PostMessageW(hwnd_, Audio::kMsgVolume, 0, 0);
    return S_OK;
  }

 private:
  HWND hwnd_;
};

class DeviceCallback : public Com<IMMNotificationClient> {
 public:
  explicit DeviceCallback(HWND h) : hwnd_(h) {}
  STDMETHODIMP OnDefaultDeviceChanged(EDataFlow flow, ERole role,
                                      LPCWSTR) override {
    if (flow == eRender && role == eConsole)
      PostMessageW(hwnd_, Audio::kMsgDevice, 0, 0);
    return S_OK;
  }
  STDMETHODIMP OnDeviceAdded(LPCWSTR) override { return S_OK; }
  STDMETHODIMP OnDeviceRemoved(LPCWSTR) override { return S_OK; }
  STDMETHODIMP OnDeviceStateChanged(LPCWSTR, DWORD) override { return S_OK; }
  STDMETHODIMP OnPropertyValueChanged(LPCWSTR, const PROPERTYKEY) override {
    return S_OK;
  }

 private:
  HWND hwnd_;
};

template <typename F>
void EachSession(IMMDeviceEnumerator* en, F f) {
  ComPtr<IMMDevice> dev;
  ComPtr<IAudioSessionManager2> mgr;
  ComPtr<IAudioSessionEnumerator> list;
  if (!en || FAILED(en->GetDefaultAudioEndpoint(eRender, eConsole, &dev)) ||
      FAILED(dev->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr,
                           &mgr)) ||
      FAILED(mgr->GetSessionEnumerator(&list)))
    return;
  int n = 0;
  list->GetCount(&n);
  for (int i = 0; i < n; ++i) {
    ComPtr<IAudioSessionControl> c;
    ComPtr<IAudioSessionControl2> c2;
    ComPtr<ISimpleAudioVolume> v;
    if (FAILED(list->GetSession(i, &c)) || FAILED(c.As(&c2)) ||
        FAILED(c.As(&v)))
      continue;
    AudioSessionState state;
    DWORD pid = 0;
    if (FAILED(c->GetState(&state)) || state == AudioSessionStateExpired ||
        FAILED(c2->GetProcessId(&pid)) || c2->IsSystemSoundsSession() == S_OK)
      continue;
    f(pid, v.Get());
  }
}

}  // namespace

void Audio::Start(HWND notify) {
  notify_ = notify;
  if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                              IID_PPV_ARGS(&enum_))))
    return;
  dev_cb_ = Microsoft::WRL::Make<DeviceCallback>(notify);
  enum_->RegisterEndpointNotificationCallback(dev_cb_.Get());
  Rebind();
}

void Audio::Rebind() {
  if (out_ && vol_cb_) out_->UnregisterControlChangeNotify(vol_cb_.Get());
  out_.Reset();
  ComPtr<IMMDevice> dev;
  if (!enum_ ||
      FAILED(enum_->GetDefaultAudioEndpoint(eRender, eConsole, &dev)) ||
      FAILED(dev->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr,
                           &out_)))
    return;
  vol_cb_ = Microsoft::WRL::Make<VolumeCallback>(notify_);
  out_->RegisterControlChangeNotify(vol_cb_.Get());
}

void Audio::Stop() {
  if (out_ && vol_cb_) out_->UnregisterControlChangeNotify(vol_cb_.Get());
  if (enum_ && dev_cb_)
    enum_->UnregisterEndpointNotificationCallback(dev_cb_.Get());
  out_.Reset();
  enum_.Reset();
}

bool Audio::Get(float* volume, bool* muted) {
  BOOL m = FALSE;
  if (!out_ || FAILED(out_->GetMasterVolumeLevelScalar(volume)) ||
      FAILED(out_->GetMute(&m)))
    return false;
  *muted = m != FALSE;
  return true;
}

void Audio::SetVolume(float v) {
  if (out_)
    out_->SetMasterVolumeLevelScalar(std::clamp(v, 0.0f, 1.0f), nullptr);
}

void Audio::Step(float delta) {
  float v = 0;
  bool m = false;
  if (!Get(&v, &m)) return;
  if (m && delta > 0) SetMute(false);
  SetVolume(v + delta);
}

void Audio::SetMute(bool m) {
  if (out_) out_->SetMute(m, nullptr);
}

ComPtr<IAudioEndpointVolume> Audio::Mic() {
  ComPtr<IMMDevice> dev;
  ComPtr<IAudioEndpointVolume> v;
  if (enum_ &&
      SUCCEEDED(
          enum_->GetDefaultAudioEndpoint(eCapture, eCommunications, &dev)))
    dev->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr, &v);
  return v;
}

bool Audio::MicMuted() {
  auto v = Mic();
  BOOL m = FALSE;
  return v && SUCCEEDED(v->GetMute(&m)) && m;
}

void Audio::SetMicMute(bool m) {
  for (ERole role : {eCommunications, eConsole}) {
    ComPtr<IMMDevice> dev;
    ComPtr<IAudioEndpointVolume> v;
    if (enum_ &&
        SUCCEEDED(enum_->GetDefaultAudioEndpoint(eCapture, role, &dev)) &&
        SUCCEEDED(dev->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL,
                                nullptr, &v)))
      v->SetMute(m, nullptr);
  }
}

std::vector<Session> Audio::Sessions() {
  std::vector<Session> out;
  std::set<DWORD> seen;
  EachSession(enum_.Get(), [&](DWORD pid, ISimpleAudioVolume* v) {
    if (!seen.insert(pid).second) return;
    Session s{pid, ProcessExe(pid), 1.0f, false};
    BOOL m = FALSE;
    v->GetMasterVolume(&s.volume);
    v->GetMute(&m);
    s.muted = m != FALSE;
    if (!s.name.empty()) out.push_back(s);
  });
  return out;
}

void Audio::SetSession(DWORD pid, float volume, bool muted) {
  EachSession(enum_.Get(), [&](DWORD p, ISimpleAudioVolume* v) {
    if (p != pid) return;
    v->SetMasterVolume(std::clamp(volume, 0.0f, 1.0f), nullptr);
    v->SetMute(muted, nullptr);
  });
}

}  // namespace notch
