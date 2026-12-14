// Renders stickies off screen and checks hit areas. No window is created.
#include "../runner/native/sticky_view.h"

#include <wincodec.h>

#include <cstdio>

using namespace notch;
using Microsoft::WRL::ComPtr;

static int fails = 0;
#define CHECK(c)                                     \
  if (!(c)) {                                        \
    ++fails;                                         \
    printf("FAIL line %d: %s\n", __LINE__, #c);      \
  }

int wmain(int argc, wchar_t** argv) {
  if (FAILED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED))) return 2;
  {
    StickyPainter p;
    CHECK(p.Init());
    const std::vector<uint32_t> soft{0xFFE066, 0xFFB38A, 0xFF9EC4,
                                     0xC9A7FF, 0x8FD0FF, 0x8FE3B8};
    const std::vector<uint32_t> pastel{0xFFF3B8, 0xFFDCC8, 0xFFD3E4,
                                       0xE2D6FF, 0xCFE6FF, 0xCDF2DE};
    StickyModel a;
    a.text =
        L"Launch post\nShort demo, no voiceover.\n\nOpen on the idle pill, "
        L"then wait two seconds.";
    a.title = L"Launch post";
    StickyModel b;
    b.text =
        L"Groceries\n\x2611 Rice\n\x2610 Coriander and a longer line that "
        L"wraps once\n\x2610 Milk";
    b.title = L"Groceries";
    b.color = 5;
    StickyModel c;
    c.text = L"\xD83D\xDCA1 Ideas";
    c.title = L"\xD83D\xDCA1 Ideas, and a long title that must be trimmed";
    c.color = 4;
    c.folded = true;
    StickyModel d = a;
    d.color = 2;
    d.top = true;
    StickyState rest, hover, pick;
    hover.hover = true;
    hover.hot = StickyHit::kPin;
    pick.hover = pick.picking = true;

    for (const auto h : {StickyHit::kColor, StickyHit::kPin, StickyHit::kFold,
                         StickyHit::kClose}) {
      const auto r = StickyPainter::Button(a, h);
      CHECK(p.Hit(a, rest, (r.left + r.right) / 2, 9, 6).hit == h);
    }
    CHECK(p.Hit(a, rest, 20, 5, 6).hit == StickyHit::kBar);
    CHECK(p.Hit(a, rest, 60, 60, 6).hit == StickyHit::kBody);
    CHECK(p.Hit(a, rest, a.w - 3, a.h - 3, 6).hit == StickyHit::kGrip);
    CHECK(p.Hit(a, rest, -1, 5, 6).hit == StickyHit::kNone);
    CHECK(p.Hit(a, pick, 20, kStickyBar + 20, 6).index == 0);
    CHECK(p.Hit(a, pick, a.w - 20, kStickyBar + 20, 6).index == 5);
    CHECK(p.Hit(c, rest, 20, 20, 6).hit == StickyHit::kBar);
    CHECK(p.Hit(c, rest, 20, 40, 6).hit == StickyHit::kNone);
    const auto k = p.Hit(b, rest, 20, 60, 6);
    CHECK(k.hit == StickyHit::kCheck && k.index == 1);
    CHECK(p.Hit(b, rest, 60, 60, 6).hit == StickyHit::kBody);
    CHECK(SnapEdge(103, 50, {100, 400}, 8) == 100);
    CHECK(SnapEdge(353, 50, {100, 400}, 8) == 350);
    CHECK(SnapEdge(200, 50, {100, 400}, 8) == 200);

    if (argc > 1) {  // write each state as a PNG into the given folder
      ComPtr<IWICImagingFactory> wic;
      CHECK(SUCCEEDED(CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                                       CLSCTX_INPROC_SERVER,
                                       IID_PPV_ARGS(&wic))));
      struct Cell {
        StickyModel* m;
        StickyState* s;
        const std::vector<uint32_t>* p;
      };
      Cell cells[] = {{&a, &rest, &soft}, {&d, &hover, &soft},
                      {&b, &rest, &soft}, {&a, &pick, &pastel},
                      {&c, &rest, &soft}, {&c, &hover, &pastel}};
      int n = 0;
      for (auto& x : cells) {
        const UINT w = (UINT)(x.m->w * 2);
        const UINT h = (UINT)(StickyPainter::Height(*x.m) * 2);
        ComPtr<IWICBitmap> bmp;
        wic->CreateBitmap(w, h, GUID_WICPixelFormat32bppPBGRA,
                          WICBitmapCacheOnLoad, &bmp);
        ComPtr<ID2D1RenderTarget> rt;
        auto props = D2D1::RenderTargetProperties();
        props.dpiX = props.dpiY = 192;
        CHECK(SUCCEEDED(
            p.factory()->CreateWicBitmapRenderTarget(bmp.Get(), props, &rt)));
        rt->BeginDraw();
        p.Draw(rt.Get(), *x.m, *x.s, *x.p);
        CHECK(SUCCEEDED(rt->EndDraw()));
        wchar_t path[MAX_PATH];
        swprintf_s(path, L"%s\\sticky%d.png", argv[1], n++);
        ComPtr<IWICStream> st;
        wic->CreateStream(&st);
        st->InitializeFromFilename(path, GENERIC_WRITE);
        ComPtr<IWICBitmapEncoder> enc;
        wic->CreateEncoder(GUID_ContainerFormatPng, nullptr, &enc);
        enc->Initialize(st.Get(), WICBitmapEncoderNoCache);
        ComPtr<IWICBitmapFrameEncode> f;
        enc->CreateNewFrame(&f, nullptr);
        f->Initialize(nullptr);
        f->WriteSource(bmp.Get(), nullptr);
        f->Commit();
        enc->Commit();
      }
    }
  }
  CoUninitialize();
  if (fails)
    printf("%d failed\n", fails);
  else
    printf("sticky tests passed\n");
  return fails ? 1 : 0;
}
