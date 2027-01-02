#include "tsf_dll.h"

#include <cstring>
#include <thread>

namespace {

// Convert UTF-16 (BSTR-compatible wchar_t) into UTF-8 for the MoonBit C ABI.
std::string WideToUtf8(const std::wstring &wide) {
  if (wide.empty()) return std::string();
  int size = WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
                                 nullptr, 0, nullptr, nullptr);
  if (size <= 0) return std::string();
  std::string out(static_cast<size_t>(size), '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
                      &out[0], size, nullptr, nullptr);
  return out;
}

}  // namespace

CImeEditSession::CImeEditSession(CImeTextService *service, const PendingEdit &edit)
    : service_(service), edit_(edit) {
  InterlockedIncrement(&g_objectCount);
  if (service_) service_->AddRef();
}

STDMETHODIMP CImeEditSession::QueryInterface(REFIID riid, void **ppv) {
  if (!ppv) return E_INVALIDARG;
  if (IsEqualIID(riid, IID_IUnknown) || IsEqualIID(riid, IID_ITfEditSession)) {
    *ppv = static_cast<ITfEditSession *>(this);
    AddRef();
    return S_OK;
  }
  *ppv = nullptr;
  return E_NOINTERFACE;
}

STDMETHODIMP_(ULONG) CImeEditSession::AddRef() {
  return static_cast<ULONG>(++ref_count_);
}

STDMETHODIMP_(ULONG) CImeEditSession::Release() {
  LONG count = --ref_count_;
  if (count == 0) {
    if (service_) service_->Release();
    InterlockedDecrement(&g_objectCount);
    delete this;
  }
  return static_cast<ULONG>(count);
}

STDMETHODIMP CImeEditSession::DoEditSession(TfEditCookie ec) {
  if (!service_) return E_FAIL;
  return service_->ApplyEdit(nullptr, edit_, ec);
}

CImeSyncSurroundingEditSession::CImeSyncSurroundingEditSession(CImeTextService *service)
    : service_(service) {
  InterlockedIncrement(&g_objectCount);
  if (service_) service_->AddRef();
}

STDMETHODIMP CImeSyncSurroundingEditSession::QueryInterface(REFIID riid, void **ppv) {
  if (!ppv) return E_INVALIDARG;
  if (IsEqualIID(riid, IID_IUnknown) || IsEqualIID(riid, IID_ITfEditSession)) {
    *ppv = static_cast<ITfEditSession *>(this);
    AddRef();
    return S_OK;
  }
  *ppv = nullptr;
  return E_NOINTERFACE;
}

STDMETHODIMP_(ULONG) CImeSyncSurroundingEditSession::AddRef() {
  return static_cast<ULONG>(++ref_count_);
}

STDMETHODIMP_(ULONG) CImeSyncSurroundingEditSession::Release() {
  LONG count = --ref_count_;
  if (count == 0) {
    if (service_) service_->Release();
    InterlockedDecrement(&g_objectCount);
    delete this;
  }
  return static_cast<ULONG>(count);
}

STDMETHODIMP CImeSyncSurroundingEditSession::DoEditSession(TfEditCookie ec) {
  if (service_) service_->SyncSurroundingText(ec);
  return S_OK;
}

HRESULT CImeTextService::ApplyEdit(ITfContext *context, const PendingEdit &edit, TfEditCookie ec) {
  if (!context && !context_) return E_FAIL;
  ITfContext *ctx = context ? context : context_;

  TF_SELECTION selection;
  ULONG fetched = 0;
  if (FAILED(ctx->GetSelection(ec, TF_DEFAULT_SELECTION, 1, &selection, &fetched)) || fetched == 0) {
    return E_FAIL;
  }

  if (edit.set_rect) {
    ITfContextView *view = nullptr;
    if (SUCCEEDED(ctx->GetActiveView(&view)) && view) {
      BOOL clipped = FALSE;
      RECT rect = edit.rect;
      if (FAILED(view->GetTextExt(ec, selection.range, &rect, &clipped))) {
        rect = edit.rect;
      }
      rect_ = rect;
      if (session_id_ > 0) {
        ime_mbt_session_set_cursor_rect(session_id_, rect.left, rect.top,
                                        rect.right - rect.left, rect.bottom - rect.top);
      }
      view->Release();
    }
  }

  auto collapse_caret_to_range = [&](ITfRange *source, TfAnchor anchor) {
    ITfRange *caret = nullptr;
    if (SUCCEEDED(source->Clone(&caret)) && caret) {
      caret->Collapse(ec, anchor);
      TF_SELECTION sel;
      sel.range = caret;
      sel.style.ase = TF_AE_NONE;
      sel.style.fInterimChar = FALSE;
      ctx->SetSelection(ec, 1, &sel);
      caret->Release();
    }
  };

  // Delete surrounding text (UTF-16 units relative to the caret) before
  // inserting the commit or a new preedit. During an active composition the
  // selection lives inside the marked range, so surrounding deletion is only
  // applied when idle.
  if (composition_ == nullptr && (edit.delete_before_utf16 > 0 || edit.delete_after_utf16 > 0)) {
    ITfRange *del = nullptr;
    if (SUCCEEDED(selection.range->Clone(&del)) && del) {
      LONG shifted = 0;
      if (edit.delete_before_utf16 > 0) {
        del->ShiftStart(ec, -static_cast<LONG>(edit.delete_before_utf16), &shifted, nullptr);
      }
      if (edit.delete_after_utf16 > 0) {
        del->ShiftEnd(ec, static_cast<LONG>(edit.delete_after_utf16), nullptr, nullptr);
      }
      del->SetText(ec, 0, L"", 0);
      del->Release();
    }
  }

  if (edit.has_commit && !edit.commit.empty()) {
    if (composition_) {
      ITfRange *range = nullptr;
      if (SUCCEEDED(composition_->GetRange(&range)) && range) {
        range->SetText(ec, 0, edit.commit.c_str(), static_cast<LONG>(edit.commit.size()));
        collapse_caret_to_range(range, TF_ANCHOR_END);
        range->Release();
      }
      composition_->EndComposition(ec);
      composition_->Release();
      composition_ = nullptr;
    } else {
      selection.range->SetText(ec, 0, edit.commit.c_str(), static_cast<LONG>(edit.commit.size()));
      selection.range->Collapse(ec, TF_ANCHOR_END);
      TF_SELECTION sel;
      sel.range = selection.range;
      sel.range->AddRef();
      sel.style.ase = TF_AE_NONE;
      sel.style.fInterimChar = FALSE;
      ctx->SetSelection(ec, 1, &sel);
      sel.range->Release();
    }
  }

  if (edit.has_preedit && !edit.preedit.empty()) {
    ITfRange *range = nullptr;
    if (!composition_) {
      // Start a new composition at the current caret (which may have moved
      // due to a commit in the same turn).
      TF_SELECTION fresh;
      ULONG fresh_fetched = 0;
      if (FAILED(ctx->GetSelection(ec, TF_DEFAULT_SELECTION, 1, &fresh, &fresh_fetched)) ||
          fresh_fetched == 0) {
        selection.range->Release();
        return E_FAIL;
      }
      ITfContextComposition *composition_factory = nullptr;
      if (SUCCEEDED(ctx->QueryInterface(IID_ITfContextComposition,
                                        reinterpret_cast<void **>(&composition_factory))) &&
          composition_factory) {
        if (SUCCEEDED(composition_factory->StartComposition(ec, fresh.range, this, &composition_))) {
          if (SUCCEEDED(composition_->GetRange(&range)) && range) {
            range->SetText(ec, 0, edit.preedit.c_str(), static_cast<LONG>(edit.preedit.size()));
          }
        }
        composition_factory->Release();
      }
      fresh.range->Release();
    } else {
      if (SUCCEEDED(composition_->GetRange(&range)) && range) {
        range->SetText(ec, 0, edit.preedit.c_str(), static_cast<LONG>(edit.preedit.size()));
      }
    }
    if (range) {
      // Apply per-segment display attributes: the focused clause (Active /
      // Highlight / Selection) gets the thick colored underline atom, other
      // styled segments get the single-underline atom, None clears it.
      ITfProperty *display_attr = nullptr;
      if (SUCCEEDED(ctx->GetProperty(GUID_PROP_ATTRIBUTE, &display_attr)) && display_attr) {
        display_attr->Clear(ec, range);
        const int total = static_cast<int>(edit.preedit.size());
        if (edit.segments.empty()) {
          if (underline_atom_ != 0) {
            VARIANT var;
            var.vt = VT_I4;
            var.lVal = static_cast<LONG>(underline_atom_);
            display_attr->SetValue(ec, range, &var);
          }
        } else {
          for (const PendingSegment &seg : edit.segments) {
            int start = seg.start_utf16 < 0 ? 0 : seg.start_utf16;
            int end = seg.end_utf16 > total ? total : seg.end_utf16;
            if (end <= start) continue;
            TfGuidAtom atom = 0;
            switch (seg.style) {
              case PendingSegmentStyle::None:
                atom = 0;
                break;
              case PendingSegmentStyle::Active:
              case PendingSegmentStyle::Highlight:
              case PendingSegmentStyle::Selection:
                atom = active_atom_;
                break;
              default:
                atom = underline_atom_;
                break;
            }
            if (atom == 0) continue;
            ITfRange *sub = nullptr;
            if (SUCCEEDED(range->Clone(&sub)) && sub) {
              LONG shifted = 0;
              if (start > 0) {
                sub->ShiftStart(ec, static_cast<LONG>(start), &shifted, nullptr);
              }
              int trim = total - end;
              if (trim > 0) {
                sub->ShiftEnd(ec, -static_cast<LONG>(trim), &shifted, nullptr);
              }
              VARIANT var;
              var.vt = VT_I4;
              var.lVal = static_cast<LONG>(atom);
              display_attr->SetValue(ec, sub, &var);
              sub->Release();
            }
          }
        }
        display_attr->Release();
      }
      // Place a collapsed caret at preedit_cursor_utf16 (UTF-16 code units).
      ITfRange *caret_range = nullptr;
      if (SUCCEEDED(range->Clone(&caret_range)) && caret_range) {
        LONG shifted = 0;
        if (edit.preedit_cursor > 0) {
          caret_range->ShiftStart(ec, edit.preedit_cursor, &shifted, nullptr);
        }
        caret_range->Collapse(ec, TF_ANCHOR_START);
        TF_SELECTION caret;
        caret.range = caret_range;
        caret.style.ase = TF_AE_NONE;
        caret.style.fInterimChar = FALSE;
        ctx->SetSelection(ec, 1, &caret);
        caret_range->Release();
      }
      range->Release();
    }
  } else if (composition_) {
    // Cancellation / Backspace-to-empty / Escape: remove any pending preedit
    // text from the document before closing the composition.
    ITfRange *range = nullptr;
    if (SUCCEEDED(composition_->GetRange(&range)) && range) {
      range->SetText(ec, 0, L"", 0);
      range->Release();
    }
    composition_->EndComposition(ec);
    composition_->Release();
    composition_ = nullptr;
  }

  selection.range->Release();
  OnEditFinished();
  return S_OK;
}

void CImeTextService::OnEditFinished() {
  // Drain the next queued transaction by requesting another sync edit
  // session. This keeps the UI thread free of MoonBit calls outside edit
  // sessions.
  if (!context_) return;
  PendingEdit next;
  {
    std::lock_guard<std::mutex> lock(queue_lock_);
    if (pending_.empty()) return;
    next = pending_.front();
    pending_.erase(pending_.begin());
  }
  CImeEditSession *session = new CImeEditSession(this, next);
  if (session) {
    HRESULT hrSession = S_OK;
    HRESULT hr = context_->RequestEditSession(client_id_, session, TF_ES_SYNC | TF_ES_READWRITE, &hrSession);
    if (FAILED(hr) || FAILED(hrSession)) {
      std::lock_guard<std::mutex> lock(queue_lock_);
      pending_.insert(pending_.begin(), next);
    }
    session->Release();
  }
}

std::string CImeTextService::GenerateAsyncPayload(const std::string &tag, const std::string &payload) {
  // Blocking host query: prefers a registered C handler, otherwise talks to
  // the warm stdio JSONL worker (worker_cmd / IME_MBT_WORKER_CMD). Returns a
  // malloc'ed UTF-8 string or NULL when no worker is available.
  char *result = ime_mbt_host_run_async_query(tag.c_str(), payload.c_str());
  if (!result) return std::string();
  std::string out(result);
  ime_mbt_host_free_cstr(result);
  return out;
}

void CImeTextService::QueueAsyncResult(uint64_t ticket_id, uint64_t generation,
                                       const std::string &tag, const std::string &payload) {
  // Run the host worker off the STA UI thread, then post the result to the
  // hidden message window (WM_APP + 1) for delivery on the UI thread.
  AddRef();
  std::thread([this, ticket_id, generation, tag, payload]() {
    std::string result = GenerateAsyncPayload(tag, payload);
    auto *data = new AsyncDelivery{ticket_id, generation, result};
    if (!PostMessageW(hwnd_, WM_APP + 1, reinterpret_cast<WPARAM>(this), reinterpret_cast<LPARAM>(data))) {
      delete data;
    }
    Release();
  }).detach();
}

void CImeTextService::HandleAsyncDelivery(uint64_t ticket_id, uint64_t generation,
                                          const std::string &payload) {
  if (session_id_ <= 0) return;
  ime_mbt_host_deliver_async(session_id_, ticket_id, generation, payload.c_str());
  if (context_) ApplyPatch(context_);
}
