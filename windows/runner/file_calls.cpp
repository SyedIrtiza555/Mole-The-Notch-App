#include "file_calls.h"

#include "native/files.h"
#include "native/util.h"

#include <shlobj.h>

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
using notch::Narrow;
using notch::Widen;
namespace files = notch::files;

namespace {

EncodableValue Key(const char* k) { return EncodableValue(std::string(k)); }

const EncodableValue* Find(const EncodableMap& m, const char* k) {
  const auto it = m.find(Key(k));
  return it == m.end() || it->second.IsNull() ? nullptr : &it->second;
}
std::wstring Str(const EncodableMap& m, const char* k) {
  const auto* v = Find(m, k);
  const auto* s = v ? std::get_if<std::string>(v) : nullptr;
  return s ? Widen(*s) : std::wstring();
}
double Num(const EncodableMap& m, const char* k, double d) {
  const auto* v = Find(m, k);
  if (!v) return d;
  if (auto* x = std::get_if<double>(v)) return *x;
  if (auto* x = std::get_if<int32_t>(v)) return *x;
  if (auto* x = std::get_if<int64_t>(v)) return (double)*x;
  return d;
}
bool Flag(const EncodableMap& m, const char* k) {
  const auto* v = Find(m, k);
  const auto* b = v ? std::get_if<bool>(v) : nullptr;
  return b && *b;
}
std::vector<std::wstring> List(const EncodableMap& m, const char* k) {
  std::vector<std::wstring> out;
  const auto* v = Find(m, k);
  if (const auto* l = v ? std::get_if<EncodableList>(v) : nullptr)
    for (const auto& e : *l)
      if (const auto* s = std::get_if<std::string>(&e))
        out.push_back(Widen(*s));
  return out;
}
EncodableValue Strings(const std::vector<std::wstring>& l) {
  EncodableList out;
  for (const auto& s : l) out.push_back(EncodableValue(Narrow(s)));
  return EncodableValue(out);
}
EncodableValue Wrap(const files::Result& r) {
  return EncodableValue(
      EncodableMap{{Key("error"), EncodableValue(Narrow(r.error))},
                   {Key("paths"), Strings(r.paths)},
                   {Key("text"), EncodableValue(Narrow(r.text))}});
}

}  // namespace

bool HandleFileCall(const std::string& name, const EncodableMap& m,
                    const EncodableValue* raw, HWND owner, FileCall* out) {
  const std::wstring path = Str(m, "path");
  const auto paths = List(m, "paths");
  if (name == "thumbnail") {
    const int size = (int)Num(m, "size", 160);
    out->later = [=] { return EncodableValue(files::Thumbnail(path, size)); };
  } else if (name == "convertImage") {
    files::ImageJob j;
    j.out = Str(m, "out");
    j.scale = Num(m, "scale", 1);
    j.max_side = (int)Num(m, "maxSide", 0);
    j.rotate = (int)Num(m, "rotate", 0);
    j.quality = Num(m, "quality", .8);
    out->later = [=] { return Wrap(files::ConvertImage(path, j)); };
  } else if (name == "readText") {
    out->sta = false;
    out->later = [=] { return Wrap(notch::tools::ReadText(path)); };
  } else if (name == "pdfPages") {
    const std::wstring stem = Str(m, "stem");
    const int max = (int)Num(m, "max", 0), width = (int)Num(m, "width", 0);
    out->sta = false;
    out->later = [=] {
      return Wrap(notch::tools::PdfPages(path, stem, max, width));
    };
  } else if (name == "recycle") {
    out->later = [=] { return Wrap(files::Recycle(owner, paths)); };
  } else if (name == "printFile") {
    out->later = [=] { return Wrap(files::Print(path)); };
  } else if (name == "mailFiles") {
    out->later = [=] { return Wrap(files::Mail(paths)); };
  } else if (name == "copyFiles") {
    out->later = [=] { return Wrap(files::CopyFiles(paths)); };
  } else if (name == "showInFolder") {
    out->later = [=] { return Wrap(files::ShowInFolder(path)); };
  } else if (name == "openHandlers") {
    out->later = [=] { return Strings(files::Handlers(path)); };
  } else if (name == "openWith") {
    const std::wstring app = Str(m, "app");
    out->later = [=] { return Wrap(files::OpenWith(owner, path, app)); };
  } else if (name == "shareFiles") {
    out->value = Wrap(notch::tools::Share(owner, paths));
  } else if (name == "pickFolder") {
    const std::wstring title = Str(m, "title");
    out->later = [=] {
      return EncodableValue(Narrow(files::PickFolder(nullptr, title)));
    };
  } else if (name == "pickFiles") {
    const std::wstring title = Str(m, "title"), label = Str(m, "name"),
                       pattern = Str(m, "pattern");
    const bool many = Flag(m, "many");
    out->later = [=] {
      return Strings(files::PickFiles(nullptr, title, label, pattern, many));
    };
  } else if (name == "saveAs") {
    const std::wstring title = Str(m, "title"), label = Str(m, "name"),
                       pattern = Str(m, "pattern"), file = Str(m, "file");
    out->later = [=] {
      return EncodableValue(
          Narrow(files::SaveAs(nullptr, title, label, pattern, file)));
    };
  } else if (name == "imageSize") {
    out->later = [=] {
      const SIZE s = files::ImageSize(path);
      return EncodableValue(EncodableList{EncodableValue((int)s.cx),
                                          EncodableValue((int)s.cy)});
    };
  } else if (name == "protect" || name == "unprotect") {
    const auto* b = raw ? std::get_if<std::vector<uint8_t>>(raw) : nullptr;
    out->value = EncodableValue(!b ? std::vector<uint8_t>()
                                : name == "protect" ? files::Protect(*b)
                                                    : files::Unprotect(*b));
  } else if (name == "documentsDir") {
    // The signed-in user's Documents, wherever Windows keeps it.
    out->later = [] {
      PWSTR p = nullptr;
      std::wstring s;
      if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_Documents, 0, nullptr, &p))) s = p;
      CoTaskMemFree(p);
      return EncodableValue(Narrow(s));
    };
  } else if (name == "networkName") {
    out->later = [] { return EncodableValue(Narrow(files::NetworkName())); };
  } else if (name == "windowsLook") {
    const auto l = files::WindowsLook();
    out->value = EncodableValue(
        EncodableMap{{EncodableValue(std::string("accent")),
                      EncodableValue((int)l.accent)},
                     {EncodableValue(std::string("light")),
                      EncodableValue(l.light)}});
  } else if (name == "autoStart") {
    out->value = EncodableValue(files::AutoStart());
  } else if (name == "setAutoStart") {
    const auto* b = raw ? std::get_if<bool>(raw) : nullptr;
    out->value = EncodableValue(files::SetAutoStart(b && *b));
  } else if (name == "stickyVerb") {
    out->value = EncodableValue(files::StickyVerb());
  } else if (name == "setStickyVerb") {
    out->value =
        EncodableValue(files::SetStickyVerb(Flag(m, "on"), Str(m, "applies")));
  } else if (name == "localZone") {
    out->value = EncodableValue(Narrow(files::LocalZone()));
  } else if (name == "zoneOffsets") {
    // One answer per zone and moment, in minutes.
    const auto zones = List(m, "zones");
    std::vector<int64_t> at;
    if (const auto* v = Find(m, "at"))
      if (const auto* l = std::get_if<EncodableList>(v))
        for (const auto& e : *l) at.push_back(e.LongValue());
    EncodableList list;
    for (const auto& z : zones)
      for (const int64_t t : at)
        list.push_back(EncodableValue(files::ZoneOffset(z, t)));
    out->value = EncodableValue(list);
  } else {
    return false;
  }
  return true;
}
