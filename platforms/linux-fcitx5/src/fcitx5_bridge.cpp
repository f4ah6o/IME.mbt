/*
 * Fcitx5 InputMethodEngineV2 addon that drives the shared ime.mbt C ABI.
 *
 * Build: `moon build --target native --release` first, then
 *   cmake -S platforms/linux-fcitx5 -B build/fcitx5 -DIME_MBT_ROOT=<root>
 *   cmake --build build/fcitx5
 * Requires: libfcitx5core-dev, pkg-config, a C++17 compiler, MoonBit runtime.
 * Linux-only; verified by CI job `linux-native`.
 */
#include <fcitx/inputmethodengine.h>
#include <fcitx/addonfactory.h>
#include <fcitx/addonmanager.h>
#include <fcitx/inputcontext.h>
#include <fcitx/inputpanel.h>
#include <fcitx/candidatelist.h>
#include <fcitx/text.h>
#include <fcitx-utils/key.h>
#include <fcitx-utils/keysym.h>
#include <fcitx-utils/log.h>

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

#include "ime_mbt.h"

namespace {

/* ---- minimal JSON string/number extraction for TurnPatch --------------- */

void append_utf8(std::string &out, unsigned int cp) {
  if (cp <= 0x7F) {
    out.push_back(static_cast<char>(cp));
  } else if (cp <= 0x7FF) {
    out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
    out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
  } else if (cp <= 0xFFFF) {
    out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
    out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
    out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
  } else if (cp <= 0x10FFFF) {
    out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
    out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
    out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
    out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
  }
}

std::string parse_json_string(const std::string &json, size_t pos) {
  std::string out;
  if (pos >= json.size() || json[pos] != '"') return out;
  pos++;
  while (pos < json.size()) {
    char c = json[pos++];
    if (c == '"') break;
    if (c != '\\') {
      out.push_back(c);
      continue;
    }
    if (pos >= json.size()) break;
    char e = json[pos++];
    switch (e) {
      case 'n': out.push_back('\n'); break;
      case 'r': out.push_back('\r'); break;
      case 't': out.push_back('\t'); break;
      case 'b': out.push_back('\b'); break;
      case 'f': out.push_back('\f'); break;
      case '"': out.push_back('"'); break;
      case '\\': out.push_back('\\'); break;
      case '/': out.push_back('/'); break;
      case 'u': {
        if (pos + 4 > json.size()) break;
        unsigned int cp = 0;
        for (int i = 0; i < 4; i++) {
          char h = json[pos++];
          cp <<= 4;
          if (h >= '0' && h <= '9') cp |= static_cast<unsigned int>(h - '0');
          else if (h >= 'a' && h <= 'f') cp |= static_cast<unsigned int>(h - 'a' + 10);
          else if (h >= 'A' && h <= 'F') cp |= static_cast<unsigned int>(h - 'A' + 10);
        }
        if (cp >= 0xD800 && cp <= 0xDBFF && pos + 6 <= json.size() && json[pos] == '\\' && json[pos + 1] == 'u') {
          pos += 2;
          unsigned int lo = 0;
          for (int i = 0; i < 4; i++) {
            char h = json[pos++];
            lo <<= 4;
            if (h >= '0' && h <= '9') lo |= static_cast<unsigned int>(h - '0');
            else if (h >= 'a' && h <= 'f') lo |= static_cast<unsigned int>(h - 'a' + 10);
            else if (h >= 'A' && h <= 'F') lo |= static_cast<unsigned int>(h - 'A' + 10);
          }
          cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
        }
        append_utf8(out, cp);
        break;
      }
      default: out.push_back(e); break;
    }
  }
  return out;
}

bool find_key(const std::string &json, const std::string &key, size_t *value_pos) {
  std::string needle = "\"" + key + "\":";
  size_t p = json.find(needle);
  if (p == std::string::npos) return false;
  p += needle.size();
  while (p < json.size() && json[p] == ' ') p++;
  *value_pos = p;
  return true;
}

bool extract_string(const std::string &json, const std::string &key, std::string *out) {
  size_t p = 0;
  if (!find_key(json, key, &p)) return false;
  if (p >= json.size() || json[p] != '"') return false;
  *out = parse_json_string(json, p);
  return true;
}

bool extract_int(const std::string &json, const std::string &key, int *out) {
  size_t p = 0;
  if (!find_key(json, key, &p)) return false;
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

std::vector<std::string> extract_candidate_texts(const std::string &json) {
  std::vector<std::string> out;
  size_t p = 0;
  if (!find_key(json, "candidates", &p)) return out;
  if (p >= json.size() || json[p] != '{') return out;
  size_t items = json.find("\"items\":", p);
  if (items == std::string::npos) return out;
  size_t arr = json.find('[', items);
  if (arr == std::string::npos) return out;
  size_t i = arr + 1;
  while (i < json.size()) {
    if (json[i] == ']') break;
    if (json[i] == '{') {
      size_t next = json.find('}', i);
      if (next == std::string::npos) break;
      std::string obj = json.substr(i, next - i + 1);
      std::string text;
      if (extract_string(obj, "text", &text)) out.push_back(text);
      i = next + 1;
    } else {
      i++;
    }
  }
  return out;
}

uint32_t fcitx_modifiers(const fcitx::Key &key) {
  fcitx::KeyStates states = key.states();
  uint32_t mods = 0;
  if (states.test(fcitx::KeyState::Shift)) mods |= IME_MBT_MOD_SHIFT;
  if (states.test(fcitx::KeyState::Ctrl)) mods |= IME_MBT_MOD_CTRL;
  if (states.test(fcitx::KeyState::Alt)) mods |= IME_MBT_MOD_ALT;
  if (states.test(fcitx::KeyState::Super)) mods |= IME_MBT_MOD_SUPER;
  if (states.test(fcitx::KeyState::CapsLock)) mods |= IME_MBT_MOD_CAPS_LOCK;
  return mods;
}

class ImeMbtEngine : public fcitx::InputMethodEngineV2 {
 public:
  ImeMbtEngine() {
    engine_id_ = ime_mbt_engine_new();
    session_id_ = ime_mbt_session_new(engine_id_);
  }
  ~ImeMbtEngine() override {
    if (session_id_ > 0) ime_mbt_session_free(session_id_);
    if (engine_id_ > 0) ime_mbt_engine_free(engine_id_);
  }

  void keyEvent(const fcitx::InputMethodEntry &, fcitx::KeyEvent &keyEvent) override {
    if (!keyEvent.isRelease()) return;
    const fcitx::Key &key = keyEvent.key();
    uint32_t sym = static_cast<uint32_t>(key.sym());
    uint32_t code = static_cast<uint32_t>(key.code());
    uint32_t mods = fcitx_modifiers(key);
    int consumed = ime_mbt_session_process_key(
        session_id_, IME_MBT_KEY_XKB, code, sym, 0, mods, IME_MBT_PHASE_PRESS);
    apply_patch(keyEvent.inputContext());
    if (consumed) keyEvent.filterAndAccept();
  }

  void activate(const fcitx::InputMethodEntry &, fcitx::InputContextEvent &event) override {
    ime_mbt_session_activate(session_id_);
    apply_patch(event.inputContext());
  }

  void deactivate(const fcitx::InputMethodEntry &, fcitx::InputContextEvent &event) override {
    ime_mbt_session_deactivate(session_id_);
    apply_patch(event.inputContext());
  }

  void reset(const fcitx::InputMethodEntry &, fcitx::InputContextEvent &event) override {
    ime_mbt_session_reset(session_id_);
    apply_patch(event.inputContext());
  }

  void select_candidate(int index) {
    ime_mbt_session_select_candidate(session_id_, index);
  }

 private:
  void apply_patch(fcitx::InputContext *ic) {
    int32_t len = 0;
    char *json = ime_mbt_host_patch_to_cstr(session_id_, &len);
    if (!json) return;
    std::string patch(json, static_cast<size_t>(len));
    ime_mbt_host_free_cstr(json);
    auto *panel = ic->inputPanel();

    std::string commit;
    if (extract_string(patch, "commit_text", &commit) && !commit.empty()) {
      ic->commitString(commit);
    }

    std::string preedit;
    bool has_preedit = extract_string(patch, "preedit", &preedit);
    size_t preedit_pos = 0;
    if (!has_preedit || preedit.empty()) {
      // The preedit field is an object when active; look for plain_text inside it.
      size_t p = 0;
      if (find_key(patch, "preedit", &p) && p < patch.size() && patch[p] == '{') {
        size_t next = patch.find('}', p);
        if (next != std::string::npos) {
          std::string preedit_obj = patch.substr(p, next - p + 1);
          if (extract_string(preedit_obj, "plain_text", &preedit)) has_preedit = true;
        }
      }
    }
    if (has_preedit && !preedit.empty()) {
      fcitx::Text text(preedit);
      text.setAttribute(0, preedit.size(), fcitx::AttributeList::Underline);
      int cursor_bytes = 0;
      if (extract_int(patch, "preedit_cursor_utf8", &cursor_bytes)) {
        text.setCursor(static_cast<int>(cursor_bytes));
      }
      panel->setClientPreedit(text);
    } else {
      panel->setClientPreedit(fcitx::Text());
    }

    std::vector<std::string> candidates = extract_candidate_texts(patch);
    if (!candidates.empty()) {
      auto list = std::make_unique<fcitx::CommonCandidateList>();
      list->setPageSize(9);
      for (const std::string &cand : candidates) {
        list->append<fcitx::CandidateWord>(fcitx::Text(cand));
      }
      int selected = 0;
      if (extract_int(patch, "selected", &selected)) list->setCursorPosition(selected);
      panel->setCandidateList(std::move(list));
    } else {
      panel->setCandidateList(nullptr);
    }
    panel->setAuxDown(fcitx::Text());
    ic->updatePreedit();
    ic->updateUserInterface(fcitx::UserInterfaceComponent::InputPanel);
  }

  int32_t engine_id_ = 0;
  int32_t session_id_ = 0;
};

class ImeMbtEngineFactory : public fcitx::AddonFactory {
 public:
  fcitx::AddonInstance *create(fcitx::AddonManager *) override {
    return new ImeMbtEngine();
  }
};

}  // namespace

FCITX_ADDON_FACTORY(ImeMbtEngineFactory)
