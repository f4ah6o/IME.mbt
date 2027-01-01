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
  return static_cast<ULONG>(InterlockedIncrement(&ref_count_));
}

STDMETHODIMP_(ULONG) CImeTextService::Release() {
  LONG c = InterlockedDecrement(&ref_count_);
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

STDMETHODIMP CImeTextService::OnTestKeyDown(ITfContext *, WPARAM, LPARAM, BOOL *pfEaten) {
  if (!pfEaten) return E_INVALIDARG;
  *pfEaten = FALSE;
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
  const uint32_t raw_code = static_cast<uint32_t>(lParam & 0xFFFF);
  LPARAM sc = MapVirtualKeyW(raw_code, MAPVK_VK_TO_CHAR);
  uint32_t scalar = (sc > 0 && sc < 0x110000) ? static_cast<uint32_t>(sc) : 0;
  int consumed = ime_mbt_session_process_key(session_id_, IME_MBT_KEY_WIN32_VK, raw_code, 0, scalar, mods, IME_MBT_PHASE_PRESS);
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
  {
    std::lock_guard<std::mutex> lock(queue_lock_);
    pending_.push_back(edit);
  }
  OnEditFinished();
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
  wchar_t key[256];
  swprintf_s(key, L"CLSID\\%s", clsid_str);
  HKEY hkey = nullptr;
  if (RegCreateKeyExW(HKEY_CLASSES_ROOT, key, 0, nullptr, 0, KEY_WRITE, nullptr, &hkey, nullptr) != ERROR_SUCCESS) return E_FAIL;
  RegSetValueExW(hkey, nullptr, 0, REG_SZ, reinterpret_cast<const BYTE *>(kTextServiceDescription), sizeof(kTextServiceDescription));
  wchar_t module[MAX_PATH];
  GetModuleFileNameW(g_hInst, module, MAX_PATH);
  RegSetValueExW(hkey, L"InprocServer32", 0, REG_SZ, reinterpret_cast<const BYTE *>(module), static_cast<DWORD>((wcslen(module) + 1) * sizeof(wchar_t)));
  RegSetValueExW(hkey, L"ThreadingModel", 0, REG_SZ, reinterpret_cast<const BYTE *>(L"Apartment"), sizeof(L"Apartment"));
  RegCloseKey(hkey);

  ITfInputProcessorProfileMgr *profile_mgr = nullptr;
  if (SUCCEEDED(CoCreateInstance(CLSID_TF_InputProcessorProfiles, nullptr, CLSCTX_INPROC_SERVER,
                                 IID_ITfInputProcessorProfileMgr, reinterpret_cast<void **>(&profile_mgr))) && profile_mgr) {
    profile_mgr->RegisterProfile(CLSID_ImeMbtTextService, 0x0411, GUID_ImeMbtProfile,
                                 kTextServiceDescription, static_cast<ULONG>(wcslen(kTextServiceDescription)),
                                 module, static_cast<ULONG>(wcslen(module)), 0, nullptr, 0, 0, TRUE, 0);
    profile_mgr->Release();
  }
  return S_OK;
}

extern "C" HRESULT WINAPI DllUnregisterServer() {
  wchar_t clsid_str[64];
  StringFromGUID2(CLSID_ImeMbtTextService, clsid_str, 64);
  wchar_t key[256];
  swprintf_s(key, L"CLSID\\%s", clsid_str);
  RegDeleteTreeW(HKEY_CLASSES_ROOT, key);
  ITfInputProcessorProfileMgr *profile_mgr = nullptr;
  if (SUCCEEDED(CoCreateInstance(CLSID_TF_InputProcessorProfiles, nullptr, CLSCTX_INPROC_SERVER,
                                 IID_ITfInputProcessorProfileMgr, reinterpret_cast<void **>(&profile_mgr))) && profile_mgr) {
    profile_mgr->UnregisterProfile(CLSID_ImeMbtTextService, 0x0411, GUID_ImeMbtProfile, 0);
    profile_mgr->Release();
  }
  return S_OK;
}
