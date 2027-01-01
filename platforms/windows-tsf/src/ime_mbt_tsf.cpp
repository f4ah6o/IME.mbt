#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include <windows.h>
#include <initguid.h>
#include <msctf.h>
#include <olectl.h>

#include <atomic>
#include <cstdint>
#include <new>
#include <string>

#include "ime_mbt.h"

namespace {

// {4A2D8C10-5B3E-4F71-9E12-6C8A0F3B9101}
static const GUID CLSID_ImeMbtTextService = {
    0x4a2d8c10, 0x5b3e, 0x4f71, {0x9e, 0x12, 0x6c, 0x8a, 0x0f, 0x3b, 0x91, 0x01}};

// {4A2D8C10-5B3E-4F71-9E12-6C8A0F3B9102}
static const GUID GUID_ImeMbtProfile = {
    0x4a2d8c10, 0x5b3e, 0x4f71, {0x9e, 0x12, 0x6c, 0x8a, 0x0f, 0x3b, 0x91, 0x02}};

constexpr wchar_t kMsgWindowClass[] = L"ImeMbtTsfStaAsyncWindow";
constexpr UINT WM_IME_MBT_ASYNC_RESULT = WM_APP + 1;

HINSTANCE g_hInstance = nullptr;
std::atomic<long> g_dllRefCount{0};

struct AsyncPayload {
  uint64_t session_id;
  uint64_t ticket_id;
  uint64_t generation;
  std::string candidate_utf8;
};

int32_t current_win32_mods() {
  int32_t bits = 0;
  if ((GetKeyState(VK_SHIFT) & 0x8000) != 0) bits |= IME_MBT_MOD_SHIFT;
  if ((GetKeyState(VK_CONTROL) & 0x8000) != 0) bits |= IME_MBT_MOD_CTRL;
  if ((GetKeyState(VK_MENU) & 0x8000) != 0) bits |= IME_MBT_MOD_ALT;
  if (((GetKeyState(VK_LWIN) | GetKeyState(VK_RWIN)) & 0x8000) != 0) bits |= IME_MBT_MOD_META;
  if ((GetKeyState(VK_CAPITAL) & 0x0001) != 0) bits |= IME_MBT_MOD_CAPS_LOCK;
  return bits;
}

int32_t vk_to_ascii_scalar(WPARAM wParam, int32_t mods) {
  if (wParam >= 'A' && wParam <= 'Z') {
    bool shift = (mods & IME_MBT_MOD_SHIFT) != 0;
    return shift ? static_cast<int32_t>(wParam) : static_cast<int32_t>(wParam + 32);
  }
  if (wParam >= '0' && wParam <= '9') {
    return static_cast<int32_t>(wParam);
  }
  return 0;
}

class ImeMbtTextService final : public ITfTextInputProcessor, public ITfKeyEventSink {
 public:
  ImeMbtTextService() {
    g_dllRefCount.fetch_add(1, std::memory_order_relaxed);
  }

  ~ImeMbtTextService() {
    destroy_sta_window();
    if (session_id_ != 0) {
      ime_mbt_destroy_session(session_id_);
      session_id_ = 0;
    }
    if (thread_mgr_ != nullptr) {
      thread_mgr_->Release();
      thread_mgr_ = nullptr;
    }
    g_dllRefCount.fetch_sub(1, std::memory_order_relaxed);
  }

  // IUnknown
  STDMETHODIMP QueryInterface(REFIID riid, void **ppvObj) override {
    if (ppvObj == nullptr) return E_INVALIDARG;
    *ppvObj = nullptr;
    if (IsEqualIID(riid, IID_IUnknown) || IsEqualIID(riid, IID_ITfTextInputProcessor)) {
      *ppvObj = static_cast<ITfTextInputProcessor *>(this);
    } else if (IsEqualIID(riid, IID_ITfKeyEventSink)) {
      *ppvObj = static_cast<ITfKeyEventSink *>(this);
    } else {
      return E_NOINTERFACE;
    }
    AddRef();
    return S_OK;
  }

  STDMETHODIMP_(ULONG) AddRef() override {
    return static_cast<ULONG>(ref_count_.fetch_add(1, std::memory_order_relaxed) + 1);
  }

  STDMETHODIMP_(ULONG) Release() override {
    long remaining = ref_count_.fetch_sub(1, std::memory_order_acq_rel) - 1;
    if (remaining == 0) {
      delete this;
    }
    return static_cast<ULONG>(remaining);
  }

  // ITfTextInputProcessor
  STDMETHODIMP Activate(ITfThreadMgr *ptim, TfClientId tid) override {
    if (ptim == nullptr) return E_INVALIDARG;
    thread_mgr_ = ptim;
    thread_mgr_->AddRef();
    client_id_ = tid;

    ime_mbt_host_init();
    ime_mbt_select_engine(IME_MBT_ENGINE_ROMAJI_KANA);
    session_id_ = ime_mbt_create_session();
    create_sta_window();

    ITfKeystrokeMgr *keystroke_mgr = nullptr;
    if (SUCCEEDED(thread_mgr_->QueryInterface(IID_ITfKeystrokeMgr, reinterpret_cast<void **>(&keystroke_mgr))) &&
        keystroke_mgr != nullptr) {
      keystroke_mgr->AdviseKeyEventSink(client_id_, static_cast<ITfKeyEventSink *>(this), TRUE);
      keystroke_mgr->Release();
    }
    return S_OK;
  }

  STDMETHODIMP Deactivate() override {
    if (thread_mgr_ != nullptr) {
      ITfKeystrokeMgr *keystroke_mgr = nullptr;
      if (SUCCEEDED(thread_mgr_->QueryInterface(IID_ITfKeystrokeMgr, reinterpret_cast<void **>(&keystroke_mgr))) &&
          keystroke_mgr != nullptr) {
        keystroke_mgr->UnadviseKeyEventSink(client_id_);
        keystroke_mgr->Release();
      }
      thread_mgr_->Release();
      thread_mgr_ = nullptr;
    }
    destroy_sta_window();
    if (session_id_ != 0) {
      ime_mbt_destroy_session(session_id_);
      session_id_ = 0;
    }
    client_id_ = TF_CLIENTID_NULL;
    return S_OK;
  }

  // ITfKeyEventSink
  STDMETHODIMP OnSetFocus(BOOL fForeground) override {
    if (session_id_ != 0) {
      if (fForeground) {
        ime_mbt_focus_in(session_id_);
      } else {
        ime_mbt_focus_out(session_id_);
      }
      char buf[4096];
      ime_mbt_take_patch_json(buf, sizeof(buf));
    }
    return S_OK;
  }

  STDMETHODIMP OnTestKeyDown(ITfContext *, WPARAM wParam, LPARAM, BOOL *pfEaten) override {
    if (pfEaten == nullptr) return E_INVALIDARG;
    *pfEaten = (wParam >= 'A' && wParam <= 'Z') || wParam == VK_RETURN || wParam == VK_BACK ||
               wParam == VK_ESCAPE || wParam == VK_SPACE;
    return S_OK;
  }

  STDMETHODIMP OnTestKeyUp(ITfContext *, WPARAM, LPARAM, BOOL *pfEaten) override {
    if (pfEaten == nullptr) return E_INVALIDARG;
    *pfEaten = FALSE;
    return S_OK;
  }

  STDMETHODIMP OnKeyDown(ITfContext *, WPARAM wParam, LPARAM, BOOL *pfEaten) override {
    if (pfEaten == nullptr) return E_INVALIDARG;
    *pfEaten = FALSE;
    if (session_id_ == 0) return S_OK;

    int32_t mods = current_win32_mods();
    int32_t scalar = vk_to_ascii_scalar(wParam, mods);
    int32_t len = ime_mbt_on_key_win32(session_id_, static_cast<int32_t>(wParam), mods, scalar);
    if (len <= 0) return S_OK;

    char buf[8192];
    int32_t n = ime_mbt_take_patch_json(buf, sizeof(buf));
    if (n > 0) {
      std::string json(buf, static_cast<size_t>(n));
      if (json.find("\"consumed\":true") != std::string::npos) {
        *pfEaten = TRUE;
      }
    }
    return S_OK;
  }

  STDMETHODIMP OnKeyUp(ITfContext *, WPARAM, LPARAM, BOOL *pfEaten) override {
    if (pfEaten == nullptr) return E_INVALIDARG;
    *pfEaten = FALSE;
    return S_OK;
  }

  STDMETHODIMP OnPreservedKey(ITfContext *, REFGUID, BOOL *pfEaten) override {
    if (pfEaten == nullptr) return E_INVALIDARG;
    *pfEaten = FALSE;
    return S_OK;
  }

  // Posts an async result from any background thread to the TSF STA message-only window.
  bool post_async_result(uint64_t ticket_id, uint64_t generation, const std::string &candidate_utf8) {
    if (msg_hwnd_ == nullptr || session_id_ == 0) return false;
    auto *payload = new (std::nothrow) AsyncPayload{session_id_, ticket_id, generation, candidate_utf8};
    if (payload == nullptr) return false;
    if (!PostMessageW(msg_hwnd_, WM_IME_MBT_ASYNC_RESULT, 0, reinterpret_cast<LPARAM>(payload))) {
      delete payload;
      return false;
    }
    return true;
  }

 private:
  static LRESULT CALLBACK StaWndProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    if (msg == WM_NCCREATE) {
      auto *cs = reinterpret_cast<CREATESTRUCTW *>(lParam);
      SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(cs->lpCreateParams));
      return TRUE;
    }
    if (msg == WM_IME_MBT_ASYNC_RESULT) {
      auto *self = reinterpret_cast<ImeMbtTextService *>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
      auto *payload = reinterpret_cast<AsyncPayload *>(lParam);
      if (payload != nullptr) {
        if (self != nullptr && self->session_id_ == payload->session_id) {
          ime_mbt_host_dispatch_async(
              payload->session_id,
              payload->ticket_id,
              payload->generation,
              payload->candidate_utf8.c_str());
          char buf[8192];
          ime_mbt_take_patch_json(buf, sizeof(buf));
        }
        delete payload;
      }
      return 0;
    }
    return DefWindowProcW(hwnd, msg, wParam, lParam);
  }

  void create_sta_window() {
    if (msg_hwnd_ != nullptr) return;
    WNDCLASSW wc{};
    wc.lpfnWndProc = &ImeMbtTextService::StaWndProc;
    wc.hInstance = g_hInstance;
    wc.lpszClassName = kMsgWindowClass;
    RegisterClassW(&wc);
    msg_hwnd_ = CreateWindowExW(
        0,
        kMsgWindowClass,
        L"ImeMbtAsyncSink",
        0,
        0,
        0,
        0,
        0,
        HWND_MESSAGE,
        nullptr,
        g_hInstance,
        this);
  }

  void destroy_sta_window() {
    if (msg_hwnd_ != nullptr) {
      MSG msg{};
      while (PeekMessageW(&msg, msg_hwnd_, WM_IME_MBT_ASYNC_RESULT, WM_IME_MBT_ASYNC_RESULT, PM_REMOVE)) {
        auto *payload = reinterpret_cast<AsyncPayload *>(msg.lParam);
        delete payload;
      }
      DestroyWindow(msg_hwnd_);
      msg_hwnd_ = nullptr;
    }
  }

  std::atomic<long> ref_count_{1};
  ITfThreadMgr *thread_mgr_ = nullptr;
  TfClientId client_id_ = TF_CLIENTID_NULL;
  uint64_t session_id_ = 0;
  HWND msg_hwnd_ = nullptr;
};

class ImeMbtClassFactory final : public IClassFactory {
 public:
  ImeMbtClassFactory() {
    g_dllRefCount.fetch_add(1, std::memory_order_relaxed);
  }

  ~ImeMbtClassFactory() {
    g_dllRefCount.fetch_sub(1, std::memory_order_relaxed);
  }

  STDMETHODIMP QueryInterface(REFIID riid, void **ppvObj) override {
    if (ppvObj == nullptr) return E_INVALIDARG;
    *ppvObj = nullptr;
    if (IsEqualIID(riid, IID_IUnknown) || IsEqualIID(riid, IID_IClassFactory)) {
      *ppvObj = static_cast<IClassFactory *>(this);
      AddRef();
      return S_OK;
    }
    return E_NOINTERFACE;
  }

  STDMETHODIMP_(ULONG) AddRef() override {
    return static_cast<ULONG>(ref_count_.fetch_add(1, std::memory_order_relaxed) + 1);
  }

  STDMETHODIMP_(ULONG) Release() override {
    long remaining = ref_count_.fetch_sub(1, std::memory_order_acq_rel) - 1;
    if (remaining == 0) {
      delete this;
    }
    return static_cast<ULONG>(remaining);
  }

  STDMETHODIMP CreateInstance(IUnknown *pUnkOuter, REFIID riid, void **ppvObj) override {
    if (ppvObj == nullptr) return E_INVALIDARG;
    *ppvObj = nullptr;
    if (pUnkOuter != nullptr) return CLASS_E_NOAGGREGATION;
    auto *svc = new (std::nothrow) ImeMbtTextService();
    if (svc == nullptr) return E_OUTOFMEMORY;
    HRESULT hr = svc->QueryInterface(riid, ppvObj);
    svc->Release();
    return hr;
  }

  STDMETHODIMP LockServer(BOOL fLock) override {
    if (fLock) {
      g_dllRefCount.fetch_add(1, std::memory_order_relaxed);
    } else {
      g_dllRefCount.fetch_sub(1, std::memory_order_relaxed);
    }
    return S_OK;
  }

 private:
  std::atomic<long> ref_count_{1};
};

}  // namespace

BOOL WINAPI DllMain(HINSTANCE hInstance, DWORD dwReason, LPVOID) {
  if (dwReason == DLL_PROCESS_ATTACH) {
    g_hInstance = hInstance;
    DisableThreadLibraryCalls(hInstance);
  }
  return TRUE;
}

STDAPI DllCanUnloadNow(void) {
  return g_dllRefCount.load(std::memory_order_acquire) == 0 ? S_OK : S_FALSE;
}

STDAPI DllGetClassObject(REFCLSID rclsid, REFIID riid, LPVOID *ppv) {
  if (ppv == nullptr) return E_INVALIDARG;
  *ppv = nullptr;
  if (!IsEqualCLSID(rclsid, CLSID_ImeMbtTextService)) {
    return CLASS_E_CLASSNOTAVAILABLE;
  }
  auto *factory = new (std::nothrow) ImeMbtClassFactory();
  if (factory == nullptr) return E_OUTOFMEMORY;
  HRESULT hr = factory->QueryInterface(riid, ppv);
  factory->Release();
  return hr;
}

STDAPI DllRegisterServer(void) {
  wchar_t module_path[MAX_PATH];
  DWORD path_len = GetModuleFileNameW(g_hInstance, module_path, MAX_PATH);
  if (path_len == 0) {
    return HRESULT_FROM_WIN32(GetLastError());
  }
  if (path_len >= MAX_PATH) {
    return HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER);
  }
  const wchar_t *clsid_key = L"CLSID\\{4A2D8C10-5B3E-4F71-9E12-6C8A0F3B9101}\\InprocServer32";
  HKEY hKey = nullptr;
  LONG status = RegCreateKeyExW(HKEY_CLASSES_ROOT, clsid_key, 0, nullptr, 0, KEY_WRITE, nullptr, &hKey, nullptr);
  if (status != ERROR_SUCCESS) {
    return HRESULT_FROM_WIN32(status);
  }
  status = RegSetValueExW(
      hKey,
      nullptr,
      0,
      REG_SZ,
      reinterpret_cast<const BYTE *>(module_path),
      static_cast<DWORD>((wcslen(module_path) + 1) * sizeof(wchar_t)));
  if (status != ERROR_SUCCESS) {
    RegCloseKey(hKey);
    return HRESULT_FROM_WIN32(status);
  }
  const wchar_t *threading = L"Apartment";
  status = RegSetValueExW(
      hKey,
      L"ThreadingModel",
      0,
      REG_SZ,
      reinterpret_cast<const BYTE *>(threading),
      static_cast<DWORD>((wcslen(threading) + 1) * sizeof(wchar_t)));
  RegCloseKey(hKey);
  if (status != ERROR_SUCCESS) {
    return HRESULT_FROM_WIN32(status);
  }
  (void)GUID_ImeMbtProfile;
  return S_OK;
}

STDAPI DllUnregisterServer(void) {
  LONG status = RegDeleteTreeW(HKEY_CLASSES_ROOT, L"CLSID\\{4A2D8C10-5B3E-4F71-9E12-6C8A0F3B9101}");
  if (status != ERROR_SUCCESS && status != ERROR_FILE_NOT_FOUND) {
    return HRESULT_FROM_WIN32(status);
  }
  return S_OK;
}
