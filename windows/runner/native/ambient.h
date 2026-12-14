#ifndef NOTCH_AMBIENT_H_
#define NOTCH_AMBIENT_H_

#include <windows.h>

#include <mmsystem.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <string>
#include <vector>

namespace notch {

// Background sounds made from noise. A loop is built once per change and
// handed to the audio device, which repeats it without any work from us.
class Ambient {
 public:
  static constexpr int kRate = 32000, kSeconds = 12;

  ~Ambient() { Stop(); }

  // `rain`, `brown` and `cafe` in any mix; an empty list is silence.
  bool Play(const std::vector<std::string>& sounds, float volume) {
    Stop();
    if (sounds.empty() || volume <= 0) return true;
    pcm_ = Build(sounds, std::clamp(volume, 0.f, 1.f));
    WAVEFORMATEX f{WAVE_FORMAT_PCM, 1, kRate, kRate * 2, 2, 16, 0};
    if (waveOutOpen(&out_, WAVE_MAPPER, &f, 0, 0, CALLBACK_NULL) !=
        MMSYSERR_NOERROR) {
      out_ = nullptr;
      return false;
    }
    head_ = {};
    head_.lpData = reinterpret_cast<LPSTR>(pcm_.data());
    head_.dwBufferLength = (DWORD)(pcm_.size() * sizeof(int16_t));
    waveOutPrepareHeader(out_, &head_, sizeof(head_));
    head_.dwFlags |= WHDR_BEGINLOOP | WHDR_ENDLOOP;
    head_.dwLoops = 0xFFFFFFFF;
    return waveOutWrite(out_, &head_, sizeof(head_)) == MMSYSERR_NOERROR;
  }

  void Stop() {
    if (!out_) return;
    waveOutReset(out_);
    waveOutUnprepareHeader(out_, &head_, sizeof(head_));
    waveOutClose(out_);
    out_ = nullptr;
    pcm_.clear();
    pcm_.shrink_to_fit();
  }

  static std::vector<int16_t> Build(const std::vector<std::string>& sounds,
                                    float volume) {
    const int n = kRate * kSeconds, fade = kRate / 2;
    std::vector<float> mix(n + fade, 0.f);
    uint32_t seed = 0x9E3779B9;
    const auto noise = [&seed] {
      seed ^= seed << 13;
      seed ^= seed >> 17;
      seed ^= seed << 5;
      return (int32_t)seed / 2147483648.f;
    };
    for (const auto& s : sounds) {
      if (s == "brown") {
        float b = 0;
        for (auto& v : mix) {
          b = b * .996f + noise() * .06f;
          v += b * 1.1f;
        }
      } else if (s == "rain") {
        // Steady hiss with drops: noise above a slow low-pass, plus ticks.
        float lp = 0, hp = 0, drop = 0;
        for (auto& v : mix) {
          const float w = noise();
          lp += (w - lp) * .35f;
          hp += (lp - hp) * .04f;
          if (noise() > .9992f) drop = .5f + noise() * .3f;
          drop *= .985f;
          v += (lp - hp) * .34f + drop * noise() * .22f;
        }
      } else if (s == "cafe") {
        // A murmur of voice-band noise that swells, and an occasional clink.
        float lo = 0, hi = 0, ring = 0, phase = 0, pitch = 2400;
        for (size_t i = 0; i < mix.size(); ++i) {
          const float t = (float)i / kRate, w = noise();
          lo += (w - lo) * .10f;
          hi += (lo - hi) * .012f;
          const float swell = .55f + .2f * std::sin(t * 6.2832f * 3 / kSeconds) +
                              .15f * std::sin(t * 6.2832f * 11 / kSeconds) +
                              .1f * std::sin(t * 6.2832f * 29 / kSeconds);
          if (noise() > .99999f) {
            ring = .12f;
            pitch = 2000 + 1400 * std::fabs(noise());
          }
          ring *= .9994f;
          phase += pitch / kRate * 6.2832f;
          if (phase > 6.2832f) phase -= 6.2832f;
          mix[i] += (lo - hi) * 1.5f * swell + ring * std::sin(phase);
        }
      }
    }
    // Fold the tail over the start so the loop has no seam.
    for (int i = 0; i < fade; ++i) {
      const float k = (float)i / fade;
      mix[i] = mix[i] * std::sqrt(k) + mix[n + i] * std::sqrt(1 - k);
    }
    float peak = .001f;
    for (int i = 0; i < n; ++i) peak = std::max(peak, std::fabs(mix[i]));
    std::vector<int16_t> out(n);
    const float gain = .8f / peak * volume * 32767;
    for (int i = 0; i < n; ++i) out[i] = (int16_t)(mix[i] * gain);
    return out;
  }

 private:
  HWAVEOUT out_ = nullptr;
  WAVEHDR head_{};
  std::vector<int16_t> pcm_;
};

}  // namespace notch

#endif  // NOTCH_AMBIENT_H_
