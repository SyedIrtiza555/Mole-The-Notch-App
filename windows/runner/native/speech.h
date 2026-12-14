#ifndef RUNNER_NATIVE_SPEECH_H_
#define RUNNER_NATIVE_SPEECH_H_

#include <cstdint>
#include <string>
#include <vector>

// The teleprompter's mouth and ears, on Windows' own parts: SAPI for the
// voice (no download), the default microphone through waveIn. Call from the
// window's thread only.
namespace speech {

// Starts saying [text] in UTF-8, stopping anything said before. False when
// the PC has no voice.
bool Say(const std::string& text);
void Hush();
// Where the word being said starts, in UTF-16 units of the text (as Dart
// counts); -1 once done.
long SayingAt();

// 16 kHz, mono, 16-bit samples from the default microphone.
constexpr int kRate = 16000;
bool MicStart();
// The samples heard since the last call, as little-endian bytes.
std::vector<uint8_t> MicTake();
void MicStop();

}  // namespace speech

#endif  // RUNNER_NATIVE_SPEECH_H_
