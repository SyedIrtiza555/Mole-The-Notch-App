#include "speech.h"

#include <windows.h>
#include <mmsystem.h>
#include <sapi.h>

#include <array>

namespace speech {
namespace {

ISpVoice* voice = nullptr;

std::wstring Wide(const std::string& s) {
  if (s.empty()) return {};
  const int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0);
  std::wstring w(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), w.data(), n);
  return w;
}

// Eight blocks of 250 ms: two seconds of room between two takes.
constexpr int kBlock = kRate / 4;
HWAVEIN mic = nullptr;
std::array<WAVEHDR, 8> heads{};
std::array<std::array<int16_t, kBlock>, 8> blocks{};
size_t next = 0;  // the block that fills next

}  // namespace

bool Say(const std::string& text) {
  if (!voice &&
      FAILED(CoCreateInstance(CLSID_SpVoice, nullptr, CLSCTX_ALL,
                              IID_ISpVoice, reinterpret_cast<void**>(&voice))))
    return false;
  const std::wstring w = Wide(text);
  return SUCCEEDED(voice->Speak(
      w.c_str(), SPF_ASYNC | SPF_PURGEBEFORESPEAK | SPF_IS_NOT_XML, nullptr));
}

void Hush() {
  if (voice) voice->Speak(nullptr, SPF_ASYNC | SPF_PURGEBEFORESPEAK, nullptr);
}

long SayingAt() {
  SPVOICESTATUS s{};
  if (!voice || FAILED(voice->GetStatus(&s, nullptr)) ||
      s.dwRunningState == SPRS_DONE)
    return -1;
  return static_cast<long>(s.ulInputWordPos);
}

bool MicStart() {
  if (mic) return true;
  next = 0;
  WAVEFORMATEX f{};
  f.wFormatTag = WAVE_FORMAT_PCM;
  f.nChannels = 1;
  f.nSamplesPerSec = kRate;
  f.wBitsPerSample = 16;
  f.nBlockAlign = 2;
  f.nAvgBytesPerSec = kRate * 2;
  if (waveInOpen(&mic, WAVE_MAPPER, &f, 0, 0, CALLBACK_NULL) != MMSYSERR_NOERROR) {
    mic = nullptr;
    return false;
  }
  for (size_t i = 0; i < heads.size(); i++) {
    heads[i] = {};
    heads[i].lpData = reinterpret_cast<LPSTR>(blocks[i].data());
    heads[i].dwBufferLength = kBlock * 2;
    waveInPrepareHeader(mic, &heads[i], sizeof(WAVEHDR));
    waveInAddBuffer(mic, &heads[i], sizeof(WAVEHDR));
  }
  if (waveInStart(mic) != MMSYSERR_NOERROR) {
    MicStop();
    return false;
  }
  return true;
}

std::vector<uint8_t> MicTake() {
  std::vector<uint8_t> out;
  if (!mic) return out;
  // Blocks fill in the order they were added; take the done ones in turn.
  for (size_t n = 0; n < heads.size(); n++) {
    WAVEHDR& h = heads[next];
    if (!(h.dwFlags & WHDR_DONE)) break;
    const auto* p = reinterpret_cast<const uint8_t*>(h.lpData);
    out.insert(out.end(), p, p + h.dwBytesRecorded);
    h.dwFlags &= ~WHDR_DONE;
    h.dwBytesRecorded = 0;
    waveInAddBuffer(mic, &h, sizeof(WAVEHDR));
    next = (next + 1) % heads.size();
  }
  return out;
}

void MicStop() {
  if (!mic) return;
  waveInReset(mic);  // marks every block done
  for (auto& h : heads) waveInUnprepareHeader(mic, &h, sizeof(WAVEHDR));
  waveInClose(mic);
  mic = nullptr;
}

}  // namespace speech
