#include <fcitx-utils/key.h>
#include <fcitx/addonfactory.h>
#include <fcitx/addoninstance.h>
#include <fcitx/addonmanager.h>
#include <fcitx/inputcontext.h>
#include <fcitx/inputmethodengine.h>
#include <fcitx/inputpanel.h>
#include <fcitx/instance.h>
#include <fcitx/text.h>

#include <cstdint>
#include <cstring>
#include <memory>
#include <string>
#include <unordered_map>

#include "ime_mbt.h"

namespace {

int32_t to_mbt_mods(fcitx::KeyStates states) {
  int32_t bits = 0;
  if (states.test(fcitx::KeyState::Shift)) bits |= IME_MBT_MOD_SHIFT;
  if (states.test(fcitx::KeyState::Ctrl)) bits |= IME_MBT_MOD_CTRL;
  if (states.test(fcitx::KeyState::Alt)) bits |= IME_MBT_MOD_ALT;
  if (states.test(fcitx::KeyState::Super)) bits |= IME_MBT_MOD_META;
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

class ImeMbtEngine final : public fcitx::InputMethodEngineV2 {
 public:
  explicit ImeMbtEngine(fcitx::Instance *instance) : instance_(instance) {
    ime_mbt_host_init();
    ime_mbt_select_engine(IME_MBT_ENGINE_ROMAJI_KANA);
    if (instance_ != nullptr) {
      ic_destroyed_handler_ = instance_->watchEvent(
          fcitx::EventType::InputContextDestroyed,
          fcitx::EventWatcherPhase::Default,
          [this](fcitx::Event &event) {
            auto &icEvent = static_cast<fcitx::InputContextEvent &>(event);
            auto it = sessions_.find(icEvent.inputContext());
            if (it != sessions_.end()) {
              ime_mbt_destroy_session(it->second);
              sessions_.erase(it);
            }
          });
    }
  }

  ~ImeMbtEngine() override {
    for (auto &kv : sessions_) {
      ime_mbt_destroy_session(kv.second);
    }
    sessions_.clear();
  }

  void activate(const fcitx::InputMethodEntry &, fcitx::InputContextEvent &event) override {
    auto sid = ensure_session(event.inputContext());
    ime_mbt_focus_in(sid);
    char buf[4096];
    ime_mbt_take_patch_json(buf, sizeof(buf));
  }

  void deactivate(const fcitx::InputMethodEntry &, fcitx::InputContextEvent &event) override {
    auto sid = ensure_session(event.inputContext());
    ime_mbt_focus_out(sid);
    char buf[4096];
    ime_mbt_take_patch_json(buf, sizeof(buf));
    event.inputContext()->inputPanel().reset();
    event.inputContext()->updatePreedit();
  }

  void reset(const fcitx::InputMethodEntry &, fcitx::InputContextEvent &event) override {
    auto sid = ensure_session(event.inputContext());
    ime_mbt_reset(sid);
    char buf[4096];
    ime_mbt_take_patch_json(buf, sizeof(buf));
    event.inputContext()->inputPanel().reset();
    event.inputContext()->updatePreedit();
  }

  void keyEvent(const fcitx::InputMethodEntry &, fcitx::KeyEvent &keyEvent) override {
    if (keyEvent.isRelease()) {
      return;
    }
    auto *ic = keyEvent.inputContext();
    auto sid = ensure_session(ic);
    int32_t keysym = static_cast<int32_t>(keyEvent.key().sym());
    int32_t mods = to_mbt_mods(keyEvent.key().states());

    int32_t len = ime_mbt_on_key_xkb(sid, keysym, mods);
    if (len <= 0) {
      return;
    }
    char buf[8192];
    int32_t n = ime_mbt_take_patch_json(buf, sizeof(buf));
    if (n <= 0) {
      return;
    }
    std::string json(buf, static_cast<size_t>(n));

    if (json.find("\"consumed\":true") != std::string::npos) {
      keyEvent.filterAndAccept();
    }

    std::string commit_text;
    if (extract_json_string(json, "commit_text", commit_text) && !commit_text.empty()) {
      ic->commitString(commit_text);
    }

    auto &panel = ic->inputPanel();
    if (json.find("\"clear_preedit\":true") != std::string::npos) {
      panel.setClientPreedit(fcitx::Text());
    }
    std::string preedit_obj;
    if (extract_json_object(json, "preedit", preedit_obj)) {
      std::string preedit_text;
      if (extract_json_string(preedit_obj, "text", preedit_text)) {
        fcitx::Text text;
        text.append(preedit_text, fcitx::TextFormatFlag::Underline);
        text.setCursor(static_cast<int>(preedit_text.size()));
        panel.setClientPreedit(text);
      }
    }
    ic->updatePreedit();
    ic->updateUserInterface(fcitx::UserInterfaceComponent::InputPanel);
  }

 private:
  uint64_t ensure_session(fcitx::InputContext *ic) {
    auto it = sessions_.find(ic);
    if (it != sessions_.end()) {
      return it->second;
    }
    uint64_t sid = ime_mbt_create_session();
    sessions_[ic] = sid;
    return sid;
  }

  fcitx::Instance *instance_;
  std::unique_ptr<fcitx::HandlerTableEntry<fcitx::EventHandler>> ic_destroyed_handler_;
  std::unordered_map<fcitx::InputContext *, uint64_t> sessions_;
};

class ImeMbtAddonFactory final : public fcitx::AddonFactory {
 public:
  fcitx::AddonInstance *create(fcitx::AddonManager *manager) override {
    return new ImeMbtEngine(manager->instance());
  }
};

}  // namespace

FCITX_ADDON_FACTORY(ImeMbtAddonFactory)
