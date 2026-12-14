#ifndef NOTCH_STICKY_VIEW_H_
#define NOTCH_STICKY_VIEW_H_

#include <windows.h>

#include <d2d1_1.h>
#include <dwrite.h>
#include <wrl/client.h>

#include <cstdint>
#include <string>
#include <vector>

namespace notch {

// Everything one sticky shows. Sizes are logical (96 dpi) units.
struct StickyModel {
  std::string id;
  std::wstring text, title;
  int color = 0;  // palette index
  int style = 0;  // normal, large, fixed width
  float w = 220, h = 180;
  bool folded = false, top = false;
};

enum class StickyHit {
  kNone, kBar, kColor, kPin, kFold, kClose, kSwatch, kCheck, kBody, kGrip
};

struct StickyPoint {
  StickyHit hit = StickyHit::kNone;
  int index = -1;  // swatch, or text line
};

struct StickyState {
  bool hover = false;    // the pointer is over the sticky
  bool picking = false;  // the colour row is open
  bool editing = false;  // an edit control covers the text
  StickyHit hot = StickyHit::kNone;
};

constexpr float kStickyBar = 18, kStickyFolded = 30, kStickyPad = 12;
constexpr float kStickyBtn = 26, kStickySwatchRow = 34;
constexpr uint32_t kStickyInk = 0x1F1B16;

// Draws stickies on any Direct2D target; holds no per-sticky state.
class StickyPainter {
 public:
  bool Init();
  void Draw(ID2D1RenderTarget* rt, const StickyModel& m, const StickyState& s,
            const std::vector<uint32_t>& palette);
  StickyPoint Hit(const StickyModel& m, const StickyState& s, float x, float y,
                  int swatches);
  // Where the text may be edited.
  static D2D1_RECT_F TextArea(const StickyModel& m, const StickyState& s);
  static D2D1_RECT_F Button(const StickyModel& m, StickyHit b);
  static float Height(const StickyModel& m) {
    return m.folded ? kStickyFolded : m.h;
  }
  ID2D1Factory* factory() { return d2d_.Get(); }

 private:
  struct Line {
    std::wstring text;
    bool title = false, check = false, done = false;
    int index = 0;
    float y = 0, h = 0;
  };
  std::vector<Line> Layout(const StickyModel& m, const StickyState& s);
  Microsoft::WRL::ComPtr<IDWriteTextLayout> TextOf(const Line& l, float width,
                                                   int style);
  void Glyph(ID2D1RenderTarget* rt, wchar_t c, D2D1_RECT_F r, ID2D1Brush* b);

  Microsoft::WRL::ComPtr<ID2D1Factory> d2d_;
  Microsoft::WRL::ComPtr<IDWriteFactory> dw_;
  Microsoft::WRL::ComPtr<IDWriteTextFormat> title_, body_, icon_, strip_, large_, mono_;
};

// Moves an edge onto the nearest guide within reach, for tidy dragging.
inline int SnapEdge(int lo, int size, const std::vector<int>& guides,
                    int reach) {
  int best = lo, gap = reach + 1;
  for (const int g : guides) {
    for (const int at : {g, g - size}) {
      const int d = at > lo ? at - lo : lo - at;
      if (d < gap) {
        gap = d;
        best = at;
      }
    }
  }
  return best;
}

}  // namespace notch

#endif  // NOTCH_STICKY_VIEW_H_
