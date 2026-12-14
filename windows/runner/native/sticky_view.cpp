#include "sticky_view.h"

#include <algorithm>

namespace notch {
namespace {

using Microsoft::WRL::ComPtr;

constexpr wchar_t kOpenBox = 0x2610, kDoneBox = 0x2611;

// The bar is the paper's own colour, a shade deeper.
D2D1_COLOR_F Shade(uint32_t c, float k) {
  return D2D1::ColorF(((c >> 16) & 255) / 255.f * k,
                      ((c >> 8) & 255) / 255.f * k, (c & 255) / 255.f * k);
}

bool In(const D2D1_RECT_F& r, float x, float y) {
  return x >= r.left && x < r.right && y >= r.top && y < r.bottom;
}

}  // namespace

bool StickyPainter::Init() {
  if (icon_) return true;
  if (FAILED(D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED,
                               __uuidof(ID2D1Factory), nullptr,
                               reinterpret_cast<void**>(
                                   d2d_.ReleaseAndGetAddressOf()))))
    return false;
  if (FAILED(DWriteCreateFactory(
          DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory),
          reinterpret_cast<IUnknown**>(dw_.ReleaseAndGetAddressOf()))))
    return false;
  const auto make = [this](const wchar_t* face, DWRITE_FONT_WEIGHT w,
                           float size, ComPtr<IDWriteTextFormat>* out) {
    return SUCCEEDED(dw_->CreateTextFormat(
        face, nullptr, w, DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL,
        size, L"", out->ReleaseAndGetAddressOf()));
  };
  const wchar_t* face = L"Segoe UI Variable";
  if (!make(face, DWRITE_FONT_WEIGHT_SEMI_BOLD, 14, &title_) ||
      !make(face, DWRITE_FONT_WEIGHT_NORMAL, 13, &body_) ||
      !make(face, DWRITE_FONT_WEIGHT_SEMI_BOLD, 13, &strip_) ||
      !make(face, DWRITE_FONT_WEIGHT_NORMAL, 17, &large_) ||
      !make(L"Consolas", DWRITE_FONT_WEIGHT_NORMAL, 13, &mono_) ||
      !make(L"Segoe Fluent Icons", DWRITE_FONT_WEIGHT_NORMAL, 11, &icon_))
    return false;
  icon_->SetTextAlignment(DWRITE_TEXT_ALIGNMENT_CENTER);
  icon_->SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER);
  strip_->SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER);
  strip_->SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
  ComPtr<IDWriteInlineObject> dots;
  if (SUCCEEDED(dw_->CreateEllipsisTrimmingSign(strip_.Get(), &dots))) {
    const DWRITE_TRIMMING t{DWRITE_TRIMMING_GRANULARITY_CHARACTER, 0, 0};
    strip_->SetTrimming(&t, dots.Get());
  }
  return true;
}

D2D1_RECT_F StickyPainter::Button(const StickyModel& m, StickyHit b) {
  const int from_right = b == StickyHit::kClose  ? 0
                         : b == StickyHit::kFold ? 1
                         : b == StickyHit::kPin  ? 2
                                                 : 3;
  const float r = m.w - 4 - from_right * kStickyBtn;
  return {r - kStickyBtn, 0, r, m.folded ? kStickyFolded : kStickyBar};
}

D2D1_RECT_F StickyPainter::TextArea(const StickyModel& m,
                                    const StickyState& s) {
  const float top = kStickyBar + 8 + (s.picking ? kStickySwatchRow : 0);
  return {kStickyPad, top, m.w - kStickyPad, m.h - 8};
}

ComPtr<IDWriteTextLayout> StickyPainter::TextOf(const Line& l, float width,
                                                int style) {
  ComPtr<IDWriteTextLayout> t;
  dw_->CreateTextLayout(l.text.c_str(), (UINT32)l.text.size(),
                        l.title      ? title_.Get()
                        : style == 1 ? large_.Get()
                        : style == 2 ? mono_.Get()
                                     : body_.Get(),
                        std::max(width, 1.f), 4000, &t);
  if (t && l.done) t->SetStrikethrough(TRUE, {0, (UINT32)l.text.size()});
  return t;
}

std::vector<StickyPainter::Line> StickyPainter::Layout(const StickyModel& m,
                                                       const StickyState& s) {
  std::vector<Line> out;
  const auto area = TextArea(m, s);
  float y = area.top;
  size_t at = 0;
  for (int i = 0; at <= m.text.size(); ++i) {
    const size_t end = std::min(m.text.find(L'\n', at), m.text.size());
    Line l;
    l.index = i;
    l.title = i == 0;
    l.text = m.text.substr(at, end - at);
    if (!l.title && l.text.size() >= 2 && l.text[1] == L' ' &&
        (l.text[0] == kOpenBox || l.text[0] == kDoneBox)) {
      l.check = true;
      l.done = l.text[0] == kDoneBox;
      l.text.erase(0, 2);
    }
    l.y = y;
    const float w = area.right - area.left - (l.check ? 24 : 0);
    DWRITE_TEXT_METRICS tm{};
    if (auto t = TextOf(l, w, m.style)) t->GetMetrics(&tm);
    l.h = std::max(tm.height, 17.f) + (l.check || l.title ? 6 : 0);
    y += l.h;
    out.push_back(std::move(l));
    if (y > area.bottom) break;  // the rest cannot show
    at = end + 1;
  }
  return out;
}

void StickyPainter::Glyph(ID2D1RenderTarget* rt, wchar_t c, D2D1_RECT_F r,
                          ID2D1Brush* b) {
  rt->DrawText(&c, 1, icon_.Get(), r, b);
}

void StickyPainter::Draw(ID2D1RenderTarget* rt, const StickyModel& m,
                         const StickyState& s,
                         const std::vector<uint32_t>& palette) {
  const uint32_t paper =
      palette.empty()
          ? 0xFFE066
          : palette[std::clamp(m.color, 0, (int)palette.size() - 1)];
  ComPtr<ID2D1SolidColorBrush> ink, soft, bar, edge;
  rt->CreateSolidColorBrush(D2D1::ColorF(kStickyInk), &ink);
  rt->CreateSolidColorBrush(D2D1::ColorF(kStickyInk, .66f), &soft);
  rt->CreateSolidColorBrush(Shade(paper, .94f), &bar);
  rt->CreateSolidColorBrush(D2D1::ColorF(kStickyInk, .12f), &edge);
  if (!ink || !soft || !bar || !edge) return;
  rt->Clear(D2D1::ColorF(paper));
  rt->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);

  const float bar_h = m.folded ? kStickyFolded : kStickyBar;
  if (!m.folded)
    rt->FillRectangle(D2D1::RectF(0, 0, m.w, bar_h), bar.Get());

  // The bar stays empty until the pointer arrives, apart from a set pin.
  const bool tools = s.hover || s.picking;
  if (m.folded) {
    const float right = tools   ? Button(m, StickyHit::kColor).left
                        : m.top ? Button(m, StickyHit::kPin).left
                                : m.w - kStickyPad;
    rt->DrawText(m.title.c_str(), (UINT32)m.title.size(), strip_.Get(),
                 D2D1::RectF(kStickyPad, 0, right, bar_h), ink.Get(),
                 D2D1_DRAW_TEXT_OPTIONS_ENABLE_COLOR_FONT |
                     D2D1_DRAW_TEXT_OPTIONS_CLIP);
  }
  const auto tool = [&](StickyHit b, wchar_t c) {
    const auto r = Button(m, b);
    if (s.hot == b) rt->FillRectangle(r, edge.Get());
    Glyph(rt, c, r, s.hot == b ? ink.Get() : soft.Get());
  };
  if (tools) {
    tool(StickyHit::kColor, 0xE790);
    tool(StickyHit::kPin, m.top ? 0xE842 : 0xE718);
    tool(StickyHit::kFold, m.folded ? 0xE70D : 0xE70E);
    tool(StickyHit::kClose, 0xE711);
  } else if (m.top) {
    Glyph(rt, 0xE842, Button(m, StickyHit::kPin), soft.Get());
  }
  if (m.folded) return;

  if (s.picking && !palette.empty()) {
    const float step = (m.w - 2 * kStickyPad) / palette.size();
    const float d = std::min(20.f, step - 6);
    for (size_t i = 0; i < palette.size(); ++i) {
      const float cx = kStickyPad + step * (i + .5f), cy = kStickyBar + 20;
      const D2D1_ROUNDED_RECT r{
          {cx - d / 2, cy - d / 2, cx + d / 2, cy + d / 2}, 6, 6};
      ComPtr<ID2D1SolidColorBrush> b;
      rt->CreateSolidColorBrush(D2D1::ColorF(palette[i]), &b);
      if (b) rt->FillRoundedRectangle(r, b.Get());
      const bool on = (int)i == m.color;
      rt->DrawRoundedRectangle(r, on ? ink.Get() : soft.Get(), on ? 2.f : 1.f);
    }
  }

  if (!s.editing) {
    const auto area = TextArea(m, s);
    rt->PushAxisAlignedClip(area, D2D1_ANTIALIAS_MODE_ALIASED);
    for (const auto& l : Layout(m, s)) {
      float x = area.left;
      if (l.check) {
        const D2D1_ROUNDED_RECT r{
            {x + .5f, l.y + 2.5f, x + 15.5f, l.y + 17.5f}, 4.5f, 4.5f};
        if (l.done) {
          rt->FillRoundedRectangle(r, ink.Get());
          ComPtr<ID2D1SolidColorBrush> p;
          rt->CreateSolidColorBrush(D2D1::ColorF(paper), &p);
          if (p) {
            rt->DrawLine({x + 4, l.y + 10}, {x + 7, l.y + 13}, p.Get(), 1.75f);
            rt->DrawLine({x + 7, l.y + 13}, {x + 12, l.y + 7}, p.Get(), 1.75f);
          }
        } else {
          rt->DrawRoundedRectangle(r, soft.Get(), 1.25f);
        }
        x += 24;
      }
      if (auto t = TextOf(l, area.right - x, m.style))
        rt->DrawTextLayout({x, l.y + (l.check ? 1.f : 0.f)}, t.Get(),
                           l.done ? soft.Get() : ink.Get(),
                           D2D1_DRAW_TEXT_OPTIONS_ENABLE_COLOR_FONT);
    }
    rt->PopAxisAlignedClip();
  }

  if (s.hover) {  // resize grip
    for (const float k : {5.f, 9.f})
      rt->DrawLine({m.w - 4 - k, m.h - 4}, {m.w - 4, m.h - 4 - k}, soft.Get(),
                   1.f);
  }
}

StickyPoint StickyPainter::Hit(const StickyModel& m, const StickyState& s,
                               float x, float y, int swatches) {
  if (x < 0 || y < 0 || x >= m.w || y >= Height(m)) return {};
  for (const auto b : {StickyHit::kColor, StickyHit::kPin, StickyHit::kFold,
                       StickyHit::kClose})
    if (In(Button(m, b), x, y)) return {b, -1};
  if (m.folded || y < kStickyBar) return {StickyHit::kBar, -1};
  if (x > m.w - 14 && y > m.h - 14) return {StickyHit::kGrip, -1};
  if (s.picking && y < kStickyBar + kStickySwatchRow) {
    const float step = (m.w - 2 * kStickyPad) / std::max(swatches, 1);
    const int i = (int)((x - kStickyPad) / step);
    if (x >= kStickyPad && i < swatches) return {StickyHit::kSwatch, i};
    return {StickyHit::kBar, -1};
  }
  const auto area = TextArea(m, s);
  for (const auto& l : Layout(m, s))
    if (l.check && x >= area.left - 4 && x < area.left + 22 && y >= l.y &&
        y < l.y + 24)
      return {StickyHit::kCheck, l.index};
  return {StickyHit::kBody, -1};
}

}  // namespace notch
