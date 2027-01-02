#include <initguid.h>
#include <msctf.h>
#include "tsf_dll.h"

#include <cstdio>
#include <cstring>
#include <new>

HINSTANCE g_hInst = nullptr;
LONG g_objectCount = 0;

namespace {

constexpr wchar_t kTextServiceDescription[] = L"ime.mbt Input Method";

LRESULT CALLBACK ImeMbtAsyncWndProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
  if (msg == WM_APP + 1) {
    auto *self = reinterpret_cast<CImeTextService *>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    auto *data = reinterpret_cast<AsyncDelivery *>(lParam);
    if (self && data) {
      self->HandleAsyncDelivery(data->ticket_id, data->generation, data->payload);
    }
    delete data;
    return 0;
  }
  return DefWindowProcW(hwnd, msg, wParam, lParam);
}

std::wstring Utf8ToWide(const char *utf8) {
  if (!utf8) return L"";
  int len = MultiByteToWideChar(CP_UTF8, 0, utf8, -1, nullptr, 0);
  if (len <= 0) return L"";
  std::wstring out(static_cast<size_t>(len - 1), L'\0');
  if (len > 1) MultiByteToWideChar(CP_UTF8, 0, utf8, -1, &out[0], len - 1);
  return out;
}

std::string WideToUtf8(const std::wstring &wide) {
  if (wide.empty()) return std::string();
  int len = WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()), nullptr, 0, nullptr, nullptr);
  if (len <= 0) return std::string();
  std::string out(static_cast<size_t>(len), '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()), &out[0], len, nullptr, nullptr);
  return out;
}

// Minimal extraction of top-level JSON string fields from a TurnPatch.
bool ExtractString(const std::string &json, const char *key, std::string *out) {
  std::string needle = std::string("\"") + key + "\":";
  size_t p = json.find(needle);
  if (p == std::string::npos) return false;
  p += needle.size();
  if (p >= json.size() || json[p] != '"') return false;
  p++;
  std::string result;
  while (p < json.size() && json[p] != '"') {
    if (json[p] == '\\' && p + 1 < json.size()) {
      char e = json[++p];
      switch (e) {
        case 'n': result.push_back('\n'); break;
        case 'r': result.push_back('\r'); break;
        case 't': result.push_back('\t'); break;
        case '"': result.push_back('"'); break;
        case '\\': result.push_back('\\'); break;
        default: result.push_back(e); break;
      }
    } else {
      result.push_back(json[p]);
    }
    p++;
  }
  *out = result;
  return true;
}

bool ExtractInt(const std::string &json, const char *key, int *out) {
  std::string needle = std::string("\"") + key + "\":";
  size_t p = json.find(needle);
  if (p == std::string::npos) return false;
  p += needle.size();
  while (p < json.size() && (json[p] == ' ' || json[p] == '\t')) p++;
  if (p >= json.size()) return false;
  bool neg = false;
  if (json[p] == '-') { neg = true; p++; }
  int value = 0;
  bool any = false;
  while (p < json.size() && json[p] >= '0' && json[p] <= '9') {
    value = value * 10 + (json[p] - '0');
    p++;
    any = true;
  }
  if (!any) return false;
  *out = neg ? -value : value;
  return true;
}

uint64_t ParseU64(const std::string &text) {
  uint64_t value = 0;
  for (char c : text) {
    if (c < '0' || c > '9') break;
    value = value * 10 + static_cast<uint64_t>(c - '0');
  }
  return value;
}

UINT CarbonModifiersFromKeyState(const BYTE keyboard_state[256]) {
  UINT mods = 0;
  if (keyboard_state[VK_SHIFT] & 0x80) mods |= IME_MBT_MOD_SHIFT;
  if (keyboard_state[VK_CONTROL] & 0x80) mods |= IME_MBT_MOD_CTRL;
  if (keyboard_state[VK_MENU] & 0x80) mods |= IME_MBT_MOD_ALT;
  if ((keyboard_state[VK_LWIN] & 0x80) || (keyboard_state[VK_RWIN] & 0x80)) mods |= IME_MBT_MOD_SUPER;
  if (GetKeyState(VK_CAPITAL) & 1) mods |= IME_MBT_MOD_CAPS_LOCK;
  return mods;
}

class ClassFactory : public IClassFactory {
 public:
  ClassFactory() { InterlockedIncrement(&g_objectCount); }
  ~ClassFactory() { InterlockedDecrement(&g_objectCount); }

  STDMETHODIMP QueryInterface(REFIID riid, void **ppv) override {
    if (!ppv) return E_INVALIDARG;
    if (IsEqualIID(riid, IID_IUnknown) || IsEqualIID(riid, IID_IClassFactory)) {
      *ppv = static_cast<IClassFactory *>(this);
      AddRef();
      return S_OK;
    }
    *ppv = nullptr;
    return E_NOINTERFACE;
  }
  STDMETHODIMP_(ULONG) AddRef() override { return static_cast<ULONG>(InterlockedIncrement(&ref_)); }
  STDMETHODIMP_(ULONG) Release() override {
    LONG c = InterlockedDecrement(&ref_);
    if (c == 0) delete this;
    return static_cast<ULONG>(c);
  }
  STDMETHODIMP CreateInstance(IUnknown *outer, REFIID riid, void **ppv) override {
    if (outer && !IsEqualIID(riid, IID_IUnknown)) return CLASS_E_NOAGGREGATION;
    if (outer) return CLASS_E_NOAGGREGATION;
    CImeTextService *service = new (std::nothrow) CImeTextService();
    if (!service) return E_OUTOFMEMORY;
    HRESULT hr = service->QueryInterface(riid, ppv);
    service->Release();
    return hr;
  }
  STDMETHODIMP LockServer(BOOL lock) override {
    if (lock) InterlockedIncrement(&g_objectCount);
    else InterlockedDecrement(&g_objectCount);
    return S_OK;
  }

 private:
  LONG ref_ = 1;
};

}  // namespace

CImeTextService::CImeTextService() {
  InterlockedIncrement(&g_objectCount);
  ime_mbt_host_init();
  engine_id_ = ime_mbt_engine_new();
  session_id_ = engine_id_ > 0 ? ime_mbt_session_new(engine_id_) : 0;
  hwnd_ = CreateWindowExW(0, L"STATIC", L"ime.mbt async", 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr, g_hInst, nullptr);
  if (hwnd_) {
    SetWindowLongPtrW(hwnd_, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(this));
    SetWindowLongPtrW(hwnd_, GWLP_WNDPROC, reinterpret_cast<LONG_PTR>(ImeMbtAsyncWndProc));
  }
}

CImeTextService::~CImeTextService() {
  if (composition_) { composition_->Release(); composition_ = nullptr; }
  if (context_) { context_->Release(); context_ = nullptr; }
  if (session_id_ > 0) ime_mbt_session_free(session_id_);
  if (engine_id_ > 0) ime_mbt_engine_free(engine_id_);
  if (hwnd_) DestroyWindow(hwnd_);
  InterlockedDecrement(&g_objectCount);
}

STDMETHODIMP CImeTextService::QueryInterface(REFIID riid, void **ppv) {
  if (!ppv) return E_INVALIDARG;
  if (IsEqualIID(riid, IID_IUnknown) || IsEqualIID(riid, IID_ITfTextInputProcessor) ||
      IsEqualIID(riid, IID_ITfTextInputProcessorEx)) {
    *ppv = static_cast<ITfTextInputProcessorEx *>(this);
  } else if (IsEqualIID(riid, IID_ITfKeyEventSink)) {
    *ppv = static_cast<ITfKeyEventSink *>(this);
  } else if (IsEqualIID(riid, IID_ITfCompositionSink)) {
    *ppv = static_cast<ITfCompositionSink *>(this);
  } else {
    *ppv = nullptr;
    return E_NOINTERFACE;
  }
  AddRef();
  return S_OK;
}

STDMETHODIMP_(ULONG) CImeTextService::AddRef() {
  return static_cast<ULONG>(ref_count_.fetch_add(1) + 1);
}

STDMETHODIMP_(ULONG) CImeTextService::Release() {
  LONG c = ref_count_.fetch_sub(1) - 1;
  if (c == 0) delete this;
  return static_cast<ULONG>(c);
}

STDMETHODIMP CImeTextService::Activate(ITfThreadMgr *ptim, TfClientId tid) {
  return ActivateEx(ptim, tid, 0);
}

STDMETHODIMP CImeTextService::ActivateEx(ITfThreadMgr *ptim, TfClientId tid, DWORD) {
  if (!ptim) return E_INVALIDARG;
  thread_mgr_ = ptim;
  thread_mgr_->AddRef();
  client_id_ = tid;
  ITfKeystrokeMgr *keystroke_mgr = nullptr;
  if (SUCCEEDED(ptim->QueryInterface(IID_ITfKeystrokeMgr, reinterpret_cast<void **>(&keystroke_mgr))) && keystroke_mgr) {
    keystroke_mgr->AdviseKeyEventSink(tid, static_cast<ITfKeyEventSink *>(this), TRUE);
    keystroke_mgr->Release();
  }
  if (session_id_ > 0) ime_mbt_session_activate(session_id_);
  return S_OK;
}

STDMETHODIMP CImeTextService::Deactivate() {
  if (thread_mgr_) {
    ITfKeystrokeMgr *keystroke_mgr = nullptr;
    if (SUCCEEDED(thread_mgr_->QueryInterface(IID_ITfKeystrokeMgr, reinterpret_cast<void **>(&keystroke_mgr))) && keystroke_mgr) {
      keystroke_mgr->UnadviseKeyEventSink(client_id_);
      keystroke_mgr->Release();
    }
    thread_mgr_->Release();
    thread_mgr_ = nullptr;
  }
  if (context_) { context_->Release(); context_ = nullptr; }
  if (composition_) { composition_->Release(); composition_ = nullptr; }
  if (session_id_ > 0) ime_mbt_session_deactivate(session_id_);
  return S_OK;
}

STDMETHODIMP CImeTextService::OnSetFocus(BOOL) { return S_OK; }

UINT CImeTextService::ModifiersFor(WPARAM) {
  BYTE keyboard_state[256];
  GetKeyboardState(keyboard_state);
  return CarbonModifiersFromKeyState(keyboard_state);
}

STDMETHODIMP CImeTextService::OnTestKeyDown(ITfContext *, WPARAM wParam, LPARAM, BOOL *pfEaten) {
  if (!pfEaten) return E_INVALIDARG;
  int32_t mods = ModifiersFor(wParam);
  // While idle, only claim conversion-starting keys (letters and mode keys).
  // Claiming Space/Enter/arrows/Delete while idle makes TSF rewrite WM_KEYDOWN
  // to VK_PROCESSKEY and breaks those keys in the application even though
  // OnKeyDown would forward them. Once composing, claim editing keys too.
  bool is_letter = (wParam >= 'A' && wParam <= 'Z');
  // JIS 106/109 mode keys: VK_KANA(0x15) and VK_DBE_HIRAGANA(0xF2) map to Kana;
  // VK_KANJI(0x19) and VK_DBE_ALPHANUMERIC(0xF0) map to Eisu in key.mbt.
  bool is_mode_key = (wParam == VK_KANA || wParam == 0x0F2 || wParam == 0x019 ||
                      wParam == VK_CONVERT || wParam == VK_NONCONVERT ||
                      wParam == VK_OEM_AUTO || wParam == VK_OEM_ENLW || wParam == 0x0F0);
  bool handled = false;
  if (is_letter || is_mode_key) {
    handled = true;
  } else if (composition_ != nullptr) {
    handled = (wParam >= '0' && wParam <= '9') ||
              wParam == VK_SPACE || wParam == VK_RETURN || wParam == VK_BACK ||
              wParam == VK_ESCAPE || wParam == VK_TAB || wParam == VK_DELETE ||
              wParam == VK_LEFT || wParam == VK_RIGHT || wParam == VK_UP ||
              wParam == VK_DOWN || wParam == VK_HOME || wParam == VK_END ||
              wParam == VK_PRIOR || wParam == VK_NEXT ||
              wParam == VK_OEM_1 || wParam == VK_OEM_2 || wParam == VK_OEM_3 ||
              wParam == VK_OEM_4 || wParam == VK_OEM_5 || wParam == VK_OEM_6 ||
              wParam == VK_OEM_7 || wParam == VK_OEM_MINUS || wParam == VK_OEM_PLUS ||
              wParam == VK_OEM_COMMA || wParam == VK_OEM_PERIOD ||
              (wParam >= VK_NUMPAD0 && wParam <= VK_NUMPAD9);
  }
  if ((mods & (IME_MBT_MOD_CTRL | IME_MBT_MOD_ALT | IME_MBT_MOD_SUPER)) != 0) {
    handled = false;
  }
  *pfEaten = handled ? TRUE : FALSE;
  return S_OK;
}

STDMETHODIMP CImeTextService::OnTestKeyUp(ITfContext *, WPARAM, LPARAM, BOOL *pfEaten) {
  if (!pfEaten) return E_INVALIDARG;
  *pfEaten = FALSE;
  return S_OK;
}

STDMETHODIMP CImeTextService::OnKeyDown(ITfContext *pic, WPARAM wParam, LPARAM lParam, BOOL *pfEaten) {
  if (!pfEaten || !pic) return E_INVALIDARG;
  *pfEaten = FALSE;
  if (context_ != pic) {
    if (context_) context_->Release();
    context_ = pic;
    context_->AddRef();
  }
  uint32_t mods = ModifiersFor(wParam);
  // wParam is the virtual-key code; lParam contains repeat count, scan code,
  // and key transition flags. Pass wParam as the VK to the MoonBit key table.
  const uint32_t vk = static_cast<uint32_t>(wParam);
  BYTE keyboard_state[256];
  GetKeyboardState(keyboard_state);
  wchar_t chars[4];
  // Flag 0x4 (WIN32 ToUnicodeEx "do not modify keyboard state") keeps dead-key
  // state intact for the application while we translate the VK.
  int char_count = ToUnicodeEx(vk, static_cast<UINT>((lParam >> 16) & 0xFF), keyboard_state, chars, 4, 0x4, GetKeyboardLayout(0));
  uint32_t scalar = (char_count > 0 && chars[0] != 0) ? static_cast<uint32_t>(chars[0]) : 0;
  int consumed = ime_mbt_session_process_key(session_id_, IME_MBT_KEY_WIN32_VK, vk, 0, scalar, mods, IME_MBT_PHASE_PRESS);
  if (consumed) {
    *pfEaten = TRUE;
    ApplyPatch(pic);
  }
  return S_OK;
}

STDMETHODIMP CImeTextService::OnKeyUp(ITfContext *, WPARAM, LPARAM, BOOL *pfEaten) {
  if (pfEaten) *pfEaten = FALSE;
  return S_OK;
}

STDMETHODIMP CImeTextService::OnPreservedKey(ITfContext *, REFGUID, BOOL *pfEaten) {
  if (pfEaten) *pfEaten = FALSE;
  return S_OK;
}

STDMETHODIMP CImeTextService::OnCompositionTerminated(TfEditCookie, ITfComposition *composition) {
  if (composition_) { composition_->Release(); composition_ = nullptr; }
  if (session_id_ > 0) ime_mbt_session_reset(session_id_);
  return S_OK;
}

void CImeTextService::ApplyPatch(ITfContext *context) {
  int32_t len = 0;
  char *json = ime_mbt_host_patch_to_cstr(session_id_, &len);
  if (!json) return;
  std::string patch(json, static_cast<size_t>(len));
  ime_mbt_host_free_cstr(json);

  PendingEdit edit;
  std::string commit;
  if (ExtractString(patch, "commit_text", &commit) && !commit.empty()) {
    edit.has_commit = true;
    edit.commit = Utf8ToWide(commit.c_str());
  }
  size_t preedit_pos = patch.find("\"preedit\":");
  if (preedit_pos != std::string::npos && patch.find('{', preedit_pos) != std::string::npos) {
    std::string preedit;
    if (ExtractString(patch, "plain_text", &preedit) && !preedit.empty()) {
      edit.has_preedit = true;
      edit.preedit = Utf8ToWide(preedit.c_str());
    }
  }
  edit.has_preedit = edit.has_preedit || (preedit_pos != std::string::npos && patch.find("\"preedit\":null", preedit_pos) == std::string::npos);
  int preedit_cursor = 0;
  if (ExtractInt(patch, "preedit_cursor_utf16", &preedit_cursor) && preedit_cursor >= 0) {
    edit.preedit_cursor = preedit_cursor;
  }
  int delete_before = 0;
  int delete_after = 0;
  if (ExtractInt(patch, "delete_before_utf16", &delete_before) && delete_before > 0) {
    edit.delete_before_utf16 = delete_before;
  }
  if (ExtractInt(patch, "delete_after_utf16", &delete_after) && delete_after > 0) {
    edit.delete_after_utf16 = delete_after;
  }
  {
    std::lock_guard<std::mutex> lock(queue_lock_);
    pending_.push_back(edit);
  }
  OnEditFinished();
  DispatchAsyncRequests(patch);
}

void CImeTextService::DispatchAsyncRequests(const std::string &patch) {
  size_t pos = patch.find("\"async_requests\":");
  if (pos == std::string::npos) return;
  size_t arr_start = patch.find('[', pos);
  if (arr_start == std::string::npos) return;
  size_t i = arr_start + 1;
  while (i < patch.size()) {
    if (patch[i] == ']') break;
    if (patch[i] != '{') {
      ++i;
      continue;
    }
    int depth = 0;
    bool in_str = false;
    bool esc = false;
    size_t end = std::string::npos;
    for (size_t j = i; j < patch.size(); ++j) {
      char c = patch[j];
      if (in_str) {
        if (esc) {
          esc = false;
        } else if (c == '\\') {
          esc = true;
        } else if (c == '"') {
          in_str = false;
        }
        continue;
      }
      if (c == '"') {
        in_str = true;
      } else if (c == '{') {
        ++depth;
      } else if (c == '}') {
        --depth;
        if (depth == 0) {
          end = j;
          break;
        }
      }
    }
    if (end == std::string::npos) break;
    std::string obj = patch.substr(i, end - i + 1);
    std::string id_str;
    std::string gen_str;
    std::string tag;
    std::string payload;
    if (ExtractString(obj, "id", &id_str) && ExtractString(obj, "generation", &gen_str)) {
      if (!ExtractString(obj, "request_tag", &tag)) {
        ExtractString(obj, "tag", &tag);
      }
      ExtractString(obj, "payload", &payload);
      QueueAsyncResult(ParseU64(id_str), ParseU64(gen_str), tag, payload);
    }
    i = end + 1;
  }
}

// ---- DLL exports -------------------------------------------------------

extern "C" BOOL WINAPI DllMain(HINSTANCE hinst, DWORD reason, LPVOID) {
  if (reason == DLL_PROCESS_ATTACH) {
    g_hInst = hinst;
    DisableThreadLibraryCalls(hinst);
  }
  return TRUE;
}

extern "C" HRESULT WINAPI DllGetClassObject(REFCLSID rclsid, REFIID riid, void **ppv) {
  if (!ppv) return E_INVALIDARG;
  if (!IsEqualCLSID(rclsid, CLSID_ImeMbtTextService)) return CLASS_E_CLASSNOTAVAILABLE;
  ClassFactory *factory = new (std::nothrow) ClassFactory();
  if (!factory) return E_OUTOFMEMORY;
  HRESULT hr = factory->QueryInterface(riid, ppv);
  factory->Release();
  return hr;
}

extern "C" HRESULT WINAPI DllCanUnloadNow() {
  return g_objectCount == 0 ? S_OK : S_FALSE;
}

extern "C" HRESULT WINAPI DllRegisterServer() {
  wchar_t clsid_str[64];
  StringFromGUID2(CLSID_ImeMbtTextService, clsid_str, 64);
  wchar_t module[MAX_PATH];
  DWORD path_len = GetModuleFileNameW(g_hInst, module, MAX_PATH);
  if (path_len == 0) return HRESULT_FROM_WIN32(GetLastError());
  if (path_len >= MAX_PATH) return HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER);

  // Register the CLSID key (description) and the InprocServer32 subkey
  // (module path + ThreadingModel=Apartment), matching PR #3's verified
  // registration layout.
  wchar_t clsid_key[256];
  swprintf_s(clsid_key, L"CLSID\\%s", clsid_str);
  HKEY hkey = nullptr;
  LONG status = RegCreateKeyExW(HKEY_CLASSES_ROOT, clsid_key, 0, nullptr, 0, KEY_WRITE, nullptr, &hkey, nullptr);
  if (status != ERROR_SUCCESS) return HRESULT_FROM_WIN32(status);
  status = RegSetValueExW(hkey, nullptr, 0, REG_SZ, reinterpret_cast<const BYTE *>(kTextServiceDescription), static_cast<DWORD>(sizeof(kTextServiceDescription)));
  RegCloseKey(hkey);
  if (status != ERROR_SUCCESS) return HRESULT_FROM_WIN32(status);

  wchar_t inproc_key[320];
  swprintf_s(inproc_key, L"CLSID\\%s\\InprocServer32", clsid_str);
  HKEY hkey_inproc = nullptr;
  status = RegCreateKeyExW(HKEY_CLASSES_ROOT, inproc_key, 0, nullptr, 0, KEY_WRITE, nullptr, &hkey_inproc, nullptr);
  if (status != ERROR_SUCCESS) return HRESULT_FROM_WIN32(status);
  status = RegSetValueExW(hkey_inproc, nullptr, 0, REG_SZ, reinterpret_cast<const BYTE *>(module), static_cast<DWORD>((wcslen(module) + 1) * sizeof(wchar_t)));
  if (status == ERROR_SUCCESS) {
    status = RegSetValueExW(hkey_inproc, L"ThreadingModel", 0, REG_SZ, reinterpret_cast<const BYTE *>(L"Apartment"), static_cast<DWORD>(sizeof(L"Apartment")));
  }
  RegCloseKey(hkey_inproc);
  if (status != ERROR_SUCCESS) return HRESULT_FROM_WIN32(status);

  ITfInputProcessorProfileMgr *profile_mgr = nullptr;
  if (SUCCEEDED(CoCreateInstance(CLSID_TF_InputProcessorProfiles, nullptr, CLSCTX_INPROC_SERVER,
                                 IID_ITfInputProcessorProfileMgr, reinterpret_cast<void **>(&profile_mgr))) && profile_mgr) {
    profile_mgr->RegisterProfile(CLSID_ImeMbtTextService, 0x0411, GUID_ImeMbtProfile,
                                 kTextServiceDescription, static_cast<ULONG>(wcslen(kTextServiceDescription)),
                                 module, static_cast<ULONG>(wcslen(module)), 0, nullptr, 0, TRUE, 0);
    profile_mgr->Release();
  }
  // Register the text service in the keyboard TIP category so it appears in
  // the Windows 10/11 keyboard / input-method list.
  ITfCategoryMgr *category_mgr = nullptr;
  if (SUCCEEDED(CoCreateInstance(CLSID_TF_CategoryMgr, nullptr, CLSCTX_INPROC_SERVER,
                                 IID_ITfCategoryMgr, reinterpret_cast<void **>(&category_mgr))) && category_mgr) {
    category_mgr->RegisterCategory(CLSID_ImeMbtTextService, GUID_TFCAT_TIP_KEYBOARD, CLSID_ImeMbtTextService);
    category_mgr->Release();
  }
  return S_OK;
}

extern "C" HRESULT WINAPI DllUnregisterServer() {
  wchar_t clsid_str[64];
  StringFromGUID2(CLSID_ImeMbtTextService, clsid_str, 64);
  wchar_t key[256];
  swprintf_s(key, L"CLSID\\%s", clsid_str);
  LONG del = RegDeleteTreeW(HKEY_CLASSES_ROOT, key);
  if (del != ERROR_SUCCESS && del != ERROR_FILE_NOT_FOUND) return HRESULT_FROM_WIN32(del);
  ITfInputProcessorProfileMgr *profile_mgr = nullptr;
  if (SUCCEEDED(CoCreateInstance(CLSID_TF_InputProcessorProfiles, nullptr, CLSCTX_INPROC_SERVER,
                                 IID_ITfInputProcessorProfileMgr, reinterpret_cast<void **>(&profile_mgr))) && profile_mgr) {
    profile_mgr->UnregisterProfile(CLSID_ImeMbtTextService, 0x0411, GUID_ImeMbtProfile, 0);
    profile_mgr->Release();
  }
  ITfCategoryMgr *category_mgr = nullptr;
  if (SUCCEEDED(CoCreateInstance(CLSID_TF_CategoryMgr, nullptr, CLSCTX_INPROC_SERVER,
                                 IID_ITfCategoryMgr, reinterpret_cast<void **>(&category_mgr))) && category_mgr) {
    category_mgr->UnregisterCategory(CLSID_ImeMbtTextService, GUID_TFCAT_TIP_KEYBOARD, CLSID_ImeMbtTextService);
    category_mgr->Release();
  }
  return S_OK;
}
