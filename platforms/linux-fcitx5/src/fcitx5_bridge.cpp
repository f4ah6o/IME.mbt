/*
 * Fcitx5 InputMethodEngineV2 addon that drives the shared ime.mbt C ABI.
 *
 * Each fcitx::InputContext owns its own MoonBit session; destroyed input
 * contexts are cleaned up via fcitx::Instance::watchEvent(InputContextDestroyed).
 * API usage follows the configuration verified by CI in PR #2/#3, retargeted
 * to the ime_mbt_* session ABI of this branch.
 *
 * Async requests are executed on a host worker pool (ime_mbt_host_worker_t)
 * and their results are delivered back on the fcitx event loop through
 * Instance::eventDispatcher().schedule(). Worker threads never touch fcitx UI
 * objects; only copied session/ticket/payload values cross threads.
 */
#include <fcitx-utils/key.h>
#include <fcitx-utils/eventdispatcher.h>
#include <fcitx/addonfactory.h>
#include <fcitx/addoninstance.h>
#include <fcitx/addonmanager.h>
#include <fcitx/inputcontext.h>
#include <fcitx/inputmethodengine.h>
#include <fcitx/inputpanel.h>
#include <fcitx/instance.h>
#include <fcitx/candidatelist.h>
#include <fcitx/text.h>

#include <atomic>
#include <cctype>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <memory>
#include <new>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

#include "ime_mbt.h"
#include "ime_mbt_worker_cmd.h"

#ifndef IME_MBT_ADDON_ID
#define IME_MBT_ADDON_ID "ime-mbt"
#endif

#ifndef IME_MBT_WORKER_CMD_DEFAULT
#define IME_MBT_WORKER_CMD_DEFAULT ""
#endif

namespace {

class ImeCandidateWord final : public fcitx::CandidateWord {
 public:
  ImeCandidateWord(fcitx::Text text, std::function<void()> onSelect)
      : fcitx::CandidateWord(std::move(text)), onSelect_(std::move(onSelect)) {}

  void select(fcitx::InputContext * /*ic*/) const override {
    if (onSelect_) onSelect_();
  }

 private:
  std::function<void()> onSelect_;
};

int32_t to_mbt_mods(fcitx::KeyStates states) {
  int32_t bits = 0;
  if (states.test(fcitx::KeyState::Shift)) bits |= IME_MBT_MOD_SHIFT;
  if (states.test(fcitx::KeyState::Ctrl)) bits |= IME_MBT_MOD_CTRL;
  if (states.test(fcitx::KeyState::Alt)) bits |= IME_MBT_MOD_ALT;
  if (states.test(fcitx::KeyState::Super)) bits |= IME_MBT_MOD_SUPER;
  if (states.test(fcitx::KeyState::CapsLock)) bits |= IME_MBT_MOD_CAPS_LOCK;
  return bits;
}

int hex_val(char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return 10 + (c - 'a');
  if (c >= 'A' && c <= 'F') return 10 + (c - 'A');
  return -1;
}

bool extract_json_object(const std::string &json, const std::string &key, std::string &out) {
  std::string needle = "\"" + key + "\":{";
  auto pos = json.find(needle);
  if (pos == std::string::npos) return false;
  size_t start = pos + needle.size() - 1;
  int depth = 0;
  bool in_str = false;
  bool esc = false;
  for (size_t i = start; i < json.size(); ++i) {
    char c = json[i];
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
        out = json.substr(start, i - start + 1);
        return true;
      }
    }
  }
  return false;
}

bool extract_json_string(const std::string &json, const std::string &key, std::string &out) {
  std::string needle = "\"" + key + "\":\"";
  auto pos = json.find(needle);
  if (pos == std::string::npos) return false;
  pos += needle.size();
  std::string val;
  while (pos < json.size()) {
    char c = json[pos++];
    if (c == '\\' && pos < json.size()) {
      char next = json[pos++];
      switch (next) {
        case 'n': val.push_back('\n'); break;
        case 'r': val.push_back('\r'); break;
        case 't': val.push_back('\t'); break;
        case 'b': val.push_back('\b'); break;
        case 'f': val.push_back('\f'); break;
        case '"': val.push_back('"'); break;
        case '\\': val.push_back('\\'); break;
        case '/': val.push_back('/'); break;
        case 'u':
          if (pos + 4 <= json.size()) {
            int h0 = hex_val(json[pos]);
            int h1 = hex_val(json[pos + 1]);
            int h2 = hex_val(json[pos + 2]);
            int h3 = hex_val(json[pos + 3]);
            if (h0 >= 0 && h1 >= 0 && h2 >= 0 && h3 >= 0) {
              uint32_t cp = static_cast<uint32_t>((h0 << 12) | (h1 << 8) | (h2 << 4) | h3);
              if (cp < 0x80) {
                val.push_back(static_cast<char>(cp));
              } else if (cp < 0x800) {
                val.push_back(static_cast<char>(0xC0 | (cp >> 6)));
                val.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
              } else {
                val.push_back(static_cast<char>(0xE0 | (cp >> 12)));
                val.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
                val.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
              }
              pos += 4;
            }
          }
          break;
        default: val.push_back(next); break;
      }
    } else if (c == '"') {
      out = val;
      return true;
    } else {
      val.push_back(c);
    }
  }
  return false;
}

bool extract_json_int(const std::string &json, const std::string &key, int &out) {
  std::string needle = "\"" + key + "\":";
  auto pos = json.find(needle);
  if (pos == std::string::npos) return false;
  pos += needle.size();
  bool neg = false;
  if (pos < json.size() && json[pos] == '-') {
    neg = true;
    ++pos;
  }
  int value = 0;
  bool any = false;
  while (pos < json.size() && json[pos] >= '0' && json[pos] <= '9') {
    value = value * 10 + (json[pos] - '0');
    ++pos;
    any = true;
  }
  if (!any) return false;
  out = neg ? -value : value;
  return true;
}

uint64_t parse_u64(const std::string &text) {
  uint64_t value = 0;
  for (char c : text) {
    if (c < '0' || c > '9') break;
    value = value * 10 + static_cast<uint64_t>(c - '0');
  }
  return value;
}

// Find the next top-level JSON object starting at `start` inside an array and
// return its [start, end] bounds; `end` is npos when no object is found.
bool next_json_object(const std::string &text, size_t start, size_t &obj_start, size_t &obj_end) {
  size_t i = start;
  while (i < text.size()) {
    if (text[i] == ']') return false;
    if (text[i] == '{') {
      int depth = 0;
      bool in_str = false;
      bool esc = false;
      for (size_t j = i; j < text.size(); ++j) {
        char c = text[j];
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
            obj_start = i;
            obj_end = j;
            return true;
          }
        }
      }
      return false;
    }
    ++i;
  }
  return false;
}

std::vector<std::string> extract_candidate_texts(const std::string &candidates_obj) {
  std::vector<std::string> out;
  auto items = candidates_obj.find("\"items\":");
  if (items == std::string::npos) return out;
  auto arr = candidates_obj.find('[', items);
  if (arr == std::string::npos) return out;
  size_t next = arr + 1;
  size_t start = 0;
  size_t end = 0;
  while (next_json_object(candidates_obj, next, start, end)) {
    std::string obj = candidates_obj.substr(start, end - start + 1);
    std::string text;
    if (extract_json_string(obj, "text", text)) out.push_back(text);
    next = end + 1;
  }
  return out;
}

struct PreeditSegmentJson {
  std::string text;
  std::string style;
};

// Parse preedit.segments: [{"text":"...","style":"..."}, ...].
std::vector<PreeditSegmentJson> extract_preedit_segments(const std::string &preedit_obj) {
  std::vector<PreeditSegmentJson> out;
  auto segs = preedit_obj.find("\"segments\":");
  if (segs == std::string::npos) return out;
  auto arr = preedit_obj.find('[', segs);
  if (arr == std::string::npos) return out;
  size_t next = arr + 1;
  size_t start = 0;
  size_t end = 0;
  while (next_json_object(preedit_obj, next, start, end)) {
    std::string obj = preedit_obj.substr(start, end - start + 1);
    PreeditSegmentJson seg;
    if (extract_json_string(obj, "text", seg.text)) {
      extract_json_string(obj, "style", seg.style);
      out.push_back(std::move(seg));
    }
    next = end + 1;
  }
  return out;
}

bool is_thick_style(const std::string &style) {
  return style == "active" || style == "highlight" || style == "selection";
}

// Convert a Unicode scalar offset (what fcitx::SurroundingText stores) into a
// UTF-8 byte offset (what the ime_mbt UTF-8 surrounding ABI expects).
int32_t utf8_byte_offset(const std::string &text, unsigned int char_offset) {
  size_t bytes = 0;
  unsigned int chars = 0;
  while (bytes < text.size() && chars < char_offset) {
    unsigned char c = static_cast<unsigned char>(text[bytes]);
    size_t step = 1;
    if ((c & 0xE0) == 0xC0) {
      step = 2;
    } else if ((c & 0xF0) == 0xE0) {
      step = 3;
    } else if ((c & 0xF8) == 0xF0) {
      step = 4;
    }
    if (bytes + step > text.size()) step = 1;
    bytes += step;
    ++chars;
  }
  return static_cast<int32_t>(bytes);
}

std::string compute_state_dir() {
  const char *override_dir = std::getenv("IME_MBT_STATE_DIR");
  if (override_dir && *override_dir) return std::string(override_dir);
  char buf[1024];
  if (ime_mbt_host_default_state_dir(IME_MBT_ADDON_ID, buf, sizeof(buf)) == 1 && buf[0] != '\0') {
    return std::string(buf);
  }
  const char *home = std::getenv("HOME");
  if (home && *home) {
    return std::string(home) + "/.local/state/ime.mbt/" + IME_MBT_ADDON_ID;
  }
  return std::string();
}

// Optional engine selection from IME_MBT_ENGINE (mime|romaji|skk|ai).
int32_t create_engine_from_env() {
  const char *value = std::getenv("IME_MBT_ENGINE");
  if (!value || !*value) return ime_mbt_engine_new();
  std::string name(value);
  for (char &c : name) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  if (name == "mime") return ime_mbt_engine_new_kind(IME_MBT_ENGINE_MIME);
  if (name == "skk") return ime_mbt_engine_new_kind(IME_MBT_ENGINE_SKK);
  if (name == "ai") return ime_mbt_engine_new_kind(IME_MBT_ENGINE_AI);
  if (name == "romaji") return ime_mbt_engine_new_kind(IME_MBT_ENGINE_ROMAJI);
  return ime_mbt_engine_new();
}

class ImeMbtEngine;

struct EngineAlive {
  std::atomic<bool> alive{true};
};

// Prefer the runtime environment override, then the worker_cmd forwarded from
// ime.toml by `ime install` as a compile definition.
void ConfigureWorkerCommand() {
  const char *env_cmd = std::getenv("IME_MBT_WORKER_CMD");
  if (env_cmd && *env_cmd) {
    ime_mbt_host_set_worker_command(env_cmd);
    return;
  }
  if (IME_MBT_WORKER_CMD_DEFAULT[0] != '\0') {
    ime_mbt_host_set_worker_command(IME_MBT_WORKER_CMD_DEFAULT);
  }
}

// Owned by the worker job and then by the scheduled event-loop callback;
// contains no fcitx UI objects other than the opaque context pointer, which
// is only dereferenced (via the session map) on the event-loop thread.
struct AsyncJob {
  std::shared_ptr<EngineAlive> alive;
  ImeMbtEngine *engine = nullptr;
  fcitx::Instance *instance = nullptr;
  fcitx::InputContext *ic = nullptr;
  int32_t sid = 0;
  uint64_t epoch = 0;
  uint64_t ticket_id = 0;
  uint64_t generation = 0;
  std::string tag;
  std::string payload;
};

void run_async_job(void *user_data);

class ImeMbtEngine final : public fcitx::InputMethodEngineV2 {
 public:
  explicit ImeMbtEngine(fcitx::Instance *instance)
      : instance_(instance),
        alive_(std::make_shared<EngineAlive>()),
        state_dir_(compute_state_dir()) {
    ime_mbt_host_init();
    ConfigureWorkerCommand();
    worker_ = ime_mbt_host_worker_new(2);
    engine_id_ = create_engine_from_env();
    if (instance_ != nullptr) {
      ic_destroyed_handler_ = instance_->watchEvent(
          fcitx::EventType::InputContextDestroyed,
          fcitx::EventWatcherPhase::Default,
          [this](fcitx::Event &event) {
            auto &icEvent = static_cast<fcitx::InputContextEvent &>(event);
            auto it = sessions_.find(icEvent.inputContext());
            if (it != sessions_.end()) {
              ime_mbt_session_free(it->second);
              sessions_.erase(it);
            }
            session_epochs_.erase(icEvent.inputContext());
          });
      surrounding_handler_ = instance_->watchEvent(
          fcitx::EventType::InputContextSurroundingTextUpdated,
          fcitx::EventWatcherPhase::Default,
          [this](fcitx::Event &event) {
            auto &icEvent = static_cast<fcitx::InputContextEvent &>(event);
            auto *ic = icEvent.inputContext();
            if (!ic) return;
            auto it = sessions_.find(ic);
            if (it == sessions_.end()) return;
            sync_surrounding(ic, it->second);
            apply_patch(ic);
          });
    }
  }

  ~ImeMbtEngine() override {
    // Stop scheduling new deliveries first, then drain the worker pool so no
    // thread still references the instance/engine after destruction.
    if (alive_) alive_->alive.store(false);
    ic_destroyed_handler_.reset();
    surrounding_handler_.reset();
    if (worker_) {
      ime_mbt_host_worker_free(worker_);
      worker_ = nullptr;
    }
    ime_mbt_host_shutdown_worker();
    for (auto &kv : sessions_) {
      ime_mbt_session_free(kv.second);
    }
    sessions_.clear();
    if (engine_id_ > 0) {
      ime_mbt_engine_free(engine_id_);
      engine_id_ = 0;
    }
  }

  void activate(const fcitx::InputMethodEntry &, fcitx::InputContextEvent &event) override {
    auto *ic = event.inputContext();
    auto sid = ensure_session(ic);
    sync_surrounding(ic, sid);
    ime_mbt_session_activate(sid);
    apply_patch(ic);
  }

  void deactivate(const fcitx::InputMethodEntry &, fcitx::InputContextEvent &event) override {
    auto *ic = event.inputContext();
    auto sid = ensure_session(ic);
    ime_mbt_session_deactivate(sid);
    apply_patch(ic);
    ic->inputPanel().reset();
    ic->updatePreedit();
  }

  void reset(const fcitx::InputMethodEntry &, fcitx::InputContextEvent &event) override {
    auto *ic = event.inputContext();
    auto sid = ensure_session(ic);
    ime_mbt_session_reset(sid);
    apply_patch(ic);
    ic->inputPanel().reset();
    ic->updatePreedit();
  }

  void keyEvent(const fcitx::InputMethodEntry &, fcitx::KeyEvent &keyEvent) override {
    if (keyEvent.isRelease()) {
      return;
    }
    auto *ic = keyEvent.inputContext();
    auto sid = ensure_session(ic);
    // Keep the session's surrounding-text snapshot current before the engine
    // advances its input generation for this key.
    sync_surrounding(ic, sid);
    const fcitx::Key &key = keyEvent.key();
    uint32_t keysym = static_cast<uint32_t>(key.sym());
    uint32_t keycode = static_cast<uint32_t>(key.code());
    uint32_t mods = static_cast<uint32_t>(to_mbt_mods(key.states()));
    int32_t consumed = ime_mbt_session_process_key(
        sid,
        IME_MBT_KEY_XKB,
        keycode,
        keysym,
        0,
        mods,
        IME_MBT_PHASE_PRESS);
    apply_patch(ic);
    if (consumed) {
      keyEvent.filterAndAccept();
    }
  }

  // Called on the fcitx event-loop thread once a worker query has finished.
  // The monotonic epoch rejects late results after an InputContext address or
  // FFI session slot has been reused by a different input context.
  void complete_async(fcitx::InputContext *ic, int32_t sid, uint64_t epoch,
                      uint64_t ticket_id, uint64_t generation,
                      const std::string &payload) {
    auto it = sessions_.find(ic);
    if (it == sessions_.end() || it->second != sid) return;
    auto epoch_it = session_epochs_.find(ic);
    if (epoch_it == session_epochs_.end() || epoch_it->second != epoch) return;
    ime_mbt_host_deliver_async(sid, ticket_id, generation, payload.c_str());
    apply_patch(ic);
  }

 private:
  int32_t ensure_session(fcitx::InputContext *ic) {
    auto it = sessions_.find(ic);
    if (it != sessions_.end()) {
      return it->second;
    }
    int32_t sid = ime_mbt_session_new(engine_id_);
    if (sid <= 0) return 0;
    sessions_[ic] = sid;
    session_epochs_[ic] = ++next_session_epoch_;
    if (!state_dir_.empty()) {
      // Restore persisted history (Zstd or raw fallback) before activation.
      ime_mbt_host_autoload_session_key(sid, state_dir_.c_str(), "history");
    }
    return sid;
  }

  // fcitx::SurroundingText reports cursor/anchor in characters while the
  // UTF-8 ABI expects byte offsets.
  void sync_surrounding(fcitx::InputContext *ic, int32_t sid) {
    if (!ic || sid <= 0) return;
    const fcitx::SurroundingText &st = ic->surroundingText();
    if (!st.isValid()) return;
    const std::string &text = st.text();
    int32_t cursor = utf8_byte_offset(text, st.cursor());
    int32_t anchor = utf8_byte_offset(text, st.anchor());
    ime_mbt_host_set_surrounding_utf8(sid, text.c_str(), cursor, anchor);
  }

  void dispatch_async_requests(fcitx::InputContext *ic, int32_t sid, const std::string &patch) {
    uint64_t epoch = 0;
    auto epoch_it = session_epochs_.find(ic);
    if (epoch_it != session_epochs_.end()) epoch = epoch_it->second;
    size_t pos = patch.find("\"async_requests\":");
    if (pos == std::string::npos) return;
    auto arr_start = patch.find('[', pos);
    if (arr_start == std::string::npos) return;
    bool any_inline = false;
    size_t next = arr_start + 1;
    size_t start = 0;
    size_t end = 0;
    while (next_json_object(patch, next, start, end)) {
      std::string obj = patch.substr(start, end - start + 1);
      next = end + 1;
      std::string id_str;
      std::string gen_str;
      std::string tag;
      std::string payload;
      if (!extract_json_string(obj, "id", id_str) ||
          !extract_json_string(obj, "generation", gen_str)) {
        continue;
      }
      if (!extract_json_string(obj, "request_tag", tag)) {
        extract_json_string(obj, "tag", tag);
      }
      extract_json_string(obj, "payload", payload);
      uint64_t ticket = parse_u64(id_str);
      uint64_t generation = parse_u64(gen_str);
      AsyncJob *job = new (std::nothrow) AsyncJob();
      if (job) {
        job->alive = alive_;
        job->engine = this;
        job->instance = instance_;
        job->ic = ic;
        job->sid = sid;
        job->epoch = epoch;
        job->ticket_id = ticket;
        job->generation = generation;
        job->tag = std::move(tag);
        job->payload = std::move(payload);
        if (worker_ && ime_mbt_host_worker_submit(worker_, &run_async_job, job)) {
          continue;
        }
        std::string job_tag = job->tag;
        std::string job_payload = job->payload;
        delete job;
        // Worker pool unavailable: fall back to an inline query so the ticket
        // is still resolved (this only happens if the pool failed to start).
        char *result = ime_mbt_host_run_async_query(job_tag.c_str(), job_payload.c_str());
        std::string response;
        if (result) {
          response.assign(result);
          ime_mbt_host_free_cstr(result);
        }
        ime_mbt_host_deliver_async(sid, ticket, generation, response.c_str());
        any_inline = true;
      }
    }
    if (any_inline) apply_patch(ic);
  }

  void apply_patch(fcitx::InputContext *ic) {
    if (!ic) return;
    // The session id is stored per IC; apply_patch is always called after
    // ensure_session(), so look it up again.
    int32_t sid = 0;
    {
      auto it = sessions_.find(ic);
      if (it == sessions_.end()) return;
      sid = it->second;
    }
    int32_t len = 0;
    char *json = ime_mbt_host_patch_to_cstr(sid, &len);
    if (!json) return;
    std::string patch(json, static_cast<size_t>(len));
    ime_mbt_host_free_cstr(json);

    // Protocol order: delete surrounding text, then insert commit text, then
    // update preedit.
    int delete_after = 0;
    int delete_before = 0;
    extract_json_int(patch, "delete_after_utf8", delete_after);
    extract_json_int(patch, "delete_before_utf8", delete_before);
    if (delete_after > 0) {
      ic->deleteSurroundingText(0, static_cast<unsigned int>(delete_after));
    }
    if (delete_before > 0) {
      ic->deleteSurroundingText(-delete_before, static_cast<unsigned int>(delete_before));
    }

    std::string commit_text;
    if (extract_json_string(patch, "commit_text", commit_text) && !commit_text.empty()) {
      ic->commitString(commit_text);
    }

    auto &panel = ic->inputPanel();
    std::string preedit_obj;
    std::string preedit_text;
    if (extract_json_object(patch, "preedit", preedit_obj) &&
        extract_json_string(preedit_obj, "plain_text", preedit_text)) {
      fcitx::Text text;
      std::vector<PreeditSegmentJson> segments = extract_preedit_segments(preedit_obj);
      std::string joined;
      if (!segments.empty()) {
        // Keep one attribute run per segment: Active/Highlight/Selection are
        // highlighted and underlined; None has no decoration; every other
        // style (Underline/Inactive/Incorrect/Default) gets a plain underline.
        for (const auto &seg : segments) {
          if (seg.text.empty()) continue;
          fcitx::TextFormatFlags flags;
          if (is_thick_style(seg.style)) {
            flags |= fcitx::TextFormatFlag::HighLight;
            flags |= fcitx::TextFormatFlag::Underline;
          } else if (seg.style != "none") {
            flags |= fcitx::TextFormatFlag::Underline;
          }
          text.append(seg.text, flags);
          joined += seg.text;
        }
        preedit_text = joined;
      } else {
        text.append(preedit_text, fcitx::TextFormatFlag::Underline);
      }
      int cursor_bytes = static_cast<int>(preedit_text.size());
      if (extract_json_int(preedit_obj, "cursor_utf8", cursor_bytes)) {
        if (cursor_bytes < 0) cursor_bytes = 0;
        int max_cursor = static_cast<int>(preedit_text.size());
        if (cursor_bytes > max_cursor) cursor_bytes = max_cursor;
      } else {
        cursor_bytes = static_cast<int>(preedit_text.size());
      }
      text.setCursor(cursor_bytes);
      panel.setClientPreedit(text);
    } else {
      panel.setClientPreedit(fcitx::Text());
    }

    std::string candidates_obj;
    if (extract_json_object(patch, "candidates", candidates_obj)) {
      std::vector<std::string> texts = extract_candidate_texts(candidates_obj);
      if (!texts.empty()) {
        auto list = std::make_unique<fcitx::CommonCandidateList>();
        list->setPageSize(9);
        for (size_t i = 0; i < texts.size(); ++i) {
          int index = static_cast<int>(i);
          int32_t sid_for_click = sid;
          fcitx::Instance *instance_for_click = instance_;
          auto *ic_for_click = ic;
          auto on_select = [this, instance_for_click, ic_for_click, sid_for_click, index]() {
            // Defer so resetting the candidate list does not destroy the word
            // while its select() callback is still on the stack.
            if (instance_for_click != nullptr) {
              instance_for_click->eventDispatcher().schedule([this, ic_for_click, sid_for_click, index]() {
                // The input context may have been destroyed (and its slot
                // reused) between scheduling and dispatch.
                auto current = sessions_.find(ic_for_click);
                if (current == sessions_.end() || current->second != sid_for_click) {
                  return;
                }
                sync_surrounding(ic_for_click, sid_for_click);
                ime_mbt_session_select_candidate(sid_for_click, index);
                apply_patch(ic_for_click);
              });
            }
          };
          list->append<ImeCandidateWord>(fcitx::Text(texts[i]), std::move(on_select));
        }
        int selected = 0;
        if (extract_json_int(candidates_obj, "selected", selected) && selected >= 0) {
          list->setGlobalCursorIndex(selected);
        }
        panel.setCandidateList(std::move(list));
      } else {
        panel.setCandidateList(nullptr);
      }
    } else {
      panel.setCandidateList(nullptr);
    }

    ic->updatePreedit();
    ic->updateUserInterface(fcitx::UserInterfaceComponent::InputPanel);

    // Persist any storage_writes (e.g. MIME history) carried by this patch.
    if (!state_dir_.empty()) {
      ime_mbt_host_apply_patch_storage(sid, patch.c_str(), state_dir_.c_str());
    }
    dispatch_async_requests(ic, sid, patch);
  }

  fcitx::Instance *instance_;
  std::shared_ptr<EngineAlive> alive_;
  std::string state_dir_;
  int32_t engine_id_ = 0;
  ime_mbt_host_worker_t *worker_ = nullptr;
  std::unique_ptr<fcitx::HandlerTableEntry<fcitx::EventHandler>> ic_destroyed_handler_;
  std::unique_ptr<fcitx::HandlerTableEntry<fcitx::EventHandler>> surrounding_handler_;
  std::unordered_map<fcitx::InputContext *, int32_t> sessions_;
  std::unordered_map<fcitx::InputContext *, uint64_t> session_epochs_;
  uint64_t next_session_epoch_ = 0;
};

void run_async_job(void *user_data) {
  std::unique_ptr<AsyncJob> job(static_cast<AsyncJob *>(user_data));
  if (!job) return;
  // Skip queued jobs immediately once the addon is shutting down.
  if (!job->alive || !job->alive->alive.load()) return;
  // Bounded query; the host serializes subprocess-worker access and runs any
  // registered C handler first. Result is a malloc'ed UTF-8 string or NULL.
  char *result = ime_mbt_host_run_async_query(job->tag.c_str(), job->payload.c_str());
  std::string response;
  if (result) {
    response.assign(result);
    ime_mbt_host_free_cstr(result);
  }
  if (!job->alive || !job->alive->alive.load()) return;
  fcitx::Instance *instance = job->instance;
  if (!instance) return;
  std::shared_ptr<AsyncJob> shared(std::move(job));
  // schedule() is thread-safe; the callback itself runs on the fcitx loop.
  instance->eventDispatcher().schedule([shared, response = std::move(response)]() {
    if (!shared->alive || !shared->alive->alive.load()) return;
    ImeMbtEngine *engine = shared->engine;
    if (!engine) return;
    engine->complete_async(shared->ic, shared->sid, shared->epoch,
                           shared->ticket_id, shared->generation, response);
  });
}

class ImeMbtAddonFactory final : public fcitx::AddonFactory {
 public:
  fcitx::AddonInstance *create(fcitx::AddonManager *manager) override {
    return new ImeMbtEngine(manager->instance());
  }
};

}  // namespace

FCITX_ADDON_FACTORY(ImeMbtAddonFactory)
