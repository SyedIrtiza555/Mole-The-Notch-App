#ifndef NOTCH_ACTIONS_H_
#define NOTCH_ACTIONS_H_

#include <windows.h>

#include <condition_variable>
#include <deque>
#include <functional>
#include <map>
#include <mutex>
#include <set>
#include <string>
#include <thread>

namespace notch {

// Runs actions on a worker so input hooks and UI never wait for them.
class Actions {
 public:
  // Receives actions that must run on the platform thread.
  std::function<void(const std::string&)> to_main;

  void Start();
  void Stop();  // also undoes pin and ghost
  void Post(std::string action, HWND target = nullptr);
  void PostTask(std::function<void()> task);

  // The window most recently used outside this app.
  void SetLastWindow(HWND h);
  HWND LastWindow();
  static bool IsPinned(HWND h);
  bool IsGhost(HWND h);

  // False if refused (system process, self) or not permitted.
  static bool KillProcess(DWORD pid);
  static void SendKeys(const std::string& combo);
  // A zone such as "0,0,500,1000" (thousandths of the work area).
  static bool ZoneRect(HWND h, const std::string& zone, RECT* out);

 private:
  void Loop();
  void Run(const std::string& action, HWND target);
  void Window(const std::string& op, HWND target);
  void Ghost(HWND h, int alpha);
  void Snap(HWND h, const std::string& side);
  void Zone(HWND h, const std::string& zone);

  std::thread thread_;
  std::mutex mu_;
  std::condition_variable cv_;
  std::deque<std::function<void()>> queue_;
  bool stop_ = false;

  std::mutex state_mu_;
  std::set<HWND> pinned_;
  struct Saved {
    LONG_PTR ex_style;
    BYTE alpha;
    DWORD flags;
  };
  std::map<HWND, Saved> ghosts_;
  std::map<HWND, int> alpha_;
  HWND last_ = nullptr;
};

}  // namespace notch

#endif  // NOTCH_ACTIONS_H_
