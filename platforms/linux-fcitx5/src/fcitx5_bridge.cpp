/*
 * Fcitx5 InputMethodEngineV2 addon that drives the shared ime.mbt C ABI.
 *
 * Each fcitx::InputContext owns its own MoonBit session; destroyed input
 * contexts are cleaned up via fcitx::Instance::watchEvent(InputContextDestroyed).
 * API usage follows the configuration verified by CI in PR #2/#3, retargeted
 * to the ime_mbt_* session ABI of this branch.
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

#include <cstdint>
#include <cstring>
#include <functional>
#include <memory>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

#include "ime_mbt.h"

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

std::vector<std::string> extract_candidate_texts(const std::string &candidates_obj) {
  std::vector<std::string> out;
  auto items = candidates_obj.find("\"items\":");
  if (items == std::string::npos) return out;
  auto arr = candidates_obj.find('[', items);
  if (arr == std::string::npos) return out;
  size_t i = arr + 1;
  while (i < candidates_obj.size()) {
    if (candidates_obj[i] == ']') break;
    if (candidates_obj[i] == '{') {
      // Find the matching closing brace for this item object.
      int depth = 0;
      bool in_str = false;
      bool esc = false;
      size_t start = i;
      size_t end = std::string::npos;
      for (size_t j = i; j < candidates_obj.size(); ++j) {
        char c = candidates_obj[j];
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
      std::string obj = candidates_obj.substr(start, end - start + 1);
      std::string text;
      if (extract_json_string(obj, "text", text)) out.push_back(text);
      i = end + 1;
    } else {
      ++i;
    }
  }
  return out;
}

class ImeMbtEngine final : public fcitx::InputMethodEngineV2 {
 public:
  explicit ImeMbtEngine(fcitx::Instance *instance) : instance_(instance) {
    ime_mbt_host_init();
    engine_id_ = ime_mbt_engine_new();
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
          });
    }
  }

  ~ImeMbtEngine() override {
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
    auto sid = ensure_session(event.inputContext());
    ime_mbt_session_activate(sid);
    apply_patch(event.inputContext());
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

 private:
  int32_t ensure_session(fcitx::InputContext *ic) {
    auto it = sessions_.find(ic);
    if (it != sessions_.end()) {
      return it->second;
    }
    int32_t sid = ime_mbt_session_new(engine_id_);
    sessions_[ic] = sid;
    return sid;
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
      text.append(preedit_text, fcitx::TextFormatFlag::Underline);
      int cursor_bytes = 0;
      if (extract_json_int(preedit_obj, "cursor_utf8", cursor_bytes)) {
        text.setCursor(static_cast<int>(cursor_bytes));
      } else {
        text.setCursor(static_cast<int>(preedit_text.size()));
      }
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
  }

  fcitx::Instance *instance_;
  int32_t engine_id_ = 0;
  std::unique_ptr<fcitx::HandlerTableEntry<fcitx::EventHandler>> ic_destroyed_handler_;
  std::unordered_map<fcitx::InputContext *, int32_t> sessions_;
};

class ImeMbtAddonFactory final : public fcitx::AddonFactory {
 public:
  fcitx::AddonInstance *create(fcitx::AddonManager *manager) override {
    return new ImeMbtEngine(manager->instance());
  }
};

}  // namespace

FCITX_ADDON_FACTORY(ImeMbtAddonFactory)
