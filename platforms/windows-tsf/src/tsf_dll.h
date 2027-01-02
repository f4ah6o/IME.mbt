#pragma once

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <msctf.h>
#include <atomic>
#include <mutex>
#include <string>
#include <vector>

#include "ime_mbt.h"

#if defined(__has_include)
#  if __has_include("ime_mbt_generated_ids.h")
#    include "ime_mbt_generated_ids.h"
#  endif
#endif

// Defaults match platforms/windows-tsf/CMakeLists.txt when no ime.toml is
// available. With a project manifest, CMake generates ime_mbt_generated_ids.h
// from its tsf_clsid / tsf_profile_guid values so multiple ime.mbt IMEs can
// coexist on one Windows machine.
#ifndef IME_MBT_CLSID_INIT
#define IME_MBT_CLSID_INIT {0x7a5b1c2d, 0x3e4f, 0x4a5b, {0x8c, 0x6d, 0x7e, 0x8f, 0x90, 0x12, 0x34, 0x56}}
#endif
#ifndef IME_MBT_PROFILE_GUID_INIT
#define IME_MBT_PROFILE_GUID_INIT {0x8b6c2d3e, 0x4f50, 0x4b6c, {0x9d, 0x7e, 0x8f, 0x90, 0xa1, 0x23, 0x45, 0x67}}
#endif

// {7A5B1C2D-3E4F-4A5B-8C6D-7E8F90123456} by default.
static const CLSID CLSID_ImeMbtTextService = IME_MBT_CLSID_INIT;
// {8B6C2D3E-4F50-4B6C-9D7E-8F90A1234567} by default.
static const GUID GUID_ImeMbtProfile = IME_MBT_PROFILE_GUID_INIT;

extern HINSTANCE g_hInst;
extern LONG g_objectCount;

class CImeTextService;

struct PendingEdit {
  bool has_commit = false;
  std::wstring commit;
  bool has_preedit = false;
  std::wstring preedit;
  int preedit_cursor = 0;
  int delete_before_utf16 = 0;
  int delete_after_utf16 = 0;
  bool set_rect = false;
  RECT rect = {0, 0, 0, 0};
};

struct AsyncDelivery {
  uint64_t ticket_id = 0;
  uint64_t generation = 0;
  std::string payload;
};

// One edit session applies one pending transaction synchronously on the UI
// thread (TF_ES_SYNC).
class CImeEditSession : public ITfEditSession {
 public:
  CImeEditSession(CImeTextService *service, const PendingEdit &edit);
  STDMETHODIMP QueryInterface(REFIID riid, void **ppv) override;
  STDMETHODIMP_(ULONG) AddRef() override;
  STDMETHODIMP_(ULONG) Release() override;
  STDMETHODIMP DoEditSession(TfEditCookie ec) override;

 private:
  std::atomic<LONG> ref_count_{1};
  CImeTextService *service_;
  PendingEdit edit_;
};

class CImeTextService : public ITfTextInputProcessorEx,
                        public ITfKeyEventSink,
                        public ITfCompositionSink {
 public:
  CImeTextService();
  ~CImeTextService();

  // IUnknown
  STDMETHODIMP QueryInterface(REFIID riid, void **ppv) override;
  STDMETHODIMP_(ULONG) AddRef() override;
  STDMETHODIMP_(ULONG) Release() override;

  // ITfTextInputProcessor
  STDMETHODIMP Activate(ITfThreadMgr *ptim, TfClientId tid) override;
  STDMETHODIMP Deactivate() override;

  // ITfTextInputProcessorEx
  STDMETHODIMP ActivateEx(ITfThreadMgr *ptim, TfClientId tid, DWORD dwFlags) override;

  // ITfKeyEventSink
  STDMETHODIMP OnSetFocus(BOOL fForeground) override;
  STDMETHODIMP OnTestKeyDown(ITfContext *pic, WPARAM wParam, LPARAM lParam, BOOL *pfEaten) override;
  STDMETHODIMP OnTestKeyUp(ITfContext *pic, WPARAM wParam, LPARAM lParam, BOOL *pfEaten) override;
  STDMETHODIMP OnKeyDown(ITfContext *pic, WPARAM wParam, LPARAM lParam, BOOL *pfEaten) override;
  STDMETHODIMP OnKeyUp(ITfContext *pic, WPARAM wParam, LPARAM lParam, BOOL *pfEaten) override;
  STDMETHODIMP OnPreservedKey(ITfContext *pic, REFGUID rguid, BOOL *pfEaten) override;

  // ITfCompositionSink
  STDMETHODIMP OnCompositionTerminated(TfEditCookie ecWrite, ITfComposition *pComposition) override;

  // Helpers used by the edit session
  HRESULT ApplyEdit(ITfContext *context, const PendingEdit &edit, TfEditCookie ec);
  void OnEditFinished();
  void QueueAsyncResult(uint64_t ticket_id, uint64_t generation, const std::string &tag,
                        const std::string &payload);
  void HandleAsyncDelivery(uint64_t ticket_id, uint64_t generation, const std::string &payload);
  static std::string GenerateAsyncPayload(const std::string &tag, const std::string &payload);

 private:
  void ApplyPatch(ITfContext *context);
  void DispatchAsyncRequests(const std::string &patch);
  UINT ModifiersFor(WPARAM wParam);

  std::atomic<LONG> ref_count_{1};
  ITfThreadMgr *thread_mgr_ = nullptr;
  TfClientId client_id_ = 0;
  DWORD cookie_ = TF_INVALID_COOKIE;
  ITfContext *context_ = nullptr;
  ITfComposition *composition_ = nullptr;
  int32_t session_id_ = 0;
  int32_t engine_id_ = 0;
  RECT rect_ = {0, 0, 0, 0};
  HWND hwnd_ = nullptr;
  std::mutex queue_lock_;
  std::vector<PendingEdit> pending_;
};
