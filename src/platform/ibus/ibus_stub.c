/*
 * IBus D-Bus engine shim for ime.mbt (libdbus-1, resolved via dlopen).
 *
 * The process owns the object path /org/freedesktop/IBus/Engine/0 (or the
 * path given in IME_MBT_IBUS_PATH) and requests a well-known bus name. It
 * exposes org.freedesktop.IBus.Engine methods (ProcessKeyEvent, FocusIn,
 * FocusOut, Reset, SetCursorLocation, SetSurroundingText, PageUp, PageDown,
 * CandidateClicked, ...) and sends real IBus-wire-format signals:
 *   CommitText(v IBusText)
 *   UpdatePreeditText(v IBusText, u cursor_pos, b visible, u mode)
 *   UpdateLookupTable(v IBusLookupTable, b visible)
 *   HideLookupTable()
 *
 * IBusText serializes as (sa{sv}sv) where the trailing variant wraps an
 * IBusAttrList (sa{sv}av). IBusLookupTable serializes as
 * (sa{sv}uubbiavav): type, attachments, page_size, cursor_pos, cursor_visible,
 * round, orientation, candidates, labels.
 */
#include <stdint.h>

#ifdef _WIN32
int32_t ibus_ime_connect(const char *name, const char *path) { (void)name; (void)path; return 0; }
int32_t ibus_ime_next_event(void) { return -1; }
void ibus_ime_event_pop(void) {}
int32_t ibus_ime_event_u32(int32_t i) { (void)i; return 0; }
int32_t ibus_ime_event_text_len(void) { return 0; }
int32_t ibus_ime_event_text_byte(int32_t i) { (void)i; return 0; }
void ibus_ime_reply_key(int32_t consumed) { (void)consumed; }
void ibus_ime_commit_text(const uint8_t *t, int32_t n) { (void)t; (void)n; }
void ibus_ime_update_preedit(const uint8_t *t, int32_t n, int32_t cursor, int32_t visible, const uint8_t *starts, const uint8_t *ends, const uint8_t *kinds, int32_t attr_count) { (void)t; (void)n; (void)cursor; (void)visible; (void)starts; (void)ends; (void)kinds; (void)attr_count; }
void ibus_ime_lookup_begin(int32_t page_size, int32_t cursor_pos, int32_t visible) { (void)page_size; (void)cursor_pos; (void)visible; }
void ibus_ime_lookup_append(const uint8_t *t, int32_t n) { (void)t; (void)n; }
void ibus_ime_lookup_end(void) {}
void ibus_ime_hide_candidates(void) {}
void ibus_ime_disconnect(void) {}
#else

#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { uint64_t opaque[16]; } dbus_error_t;
typedef struct { uint64_t opaque[16]; } dbus_iter_t;

typedef void *(*dbus_bus_get_fn)(int, dbus_error_t *);
typedef void (*dbus_error_init_fn)(dbus_error_t *);
typedef void (*dbus_error_free_fn)(dbus_error_t *);
typedef int (*dbus_error_is_set_fn)(dbus_error_t *);
typedef int (*dbus_bus_request_name_fn)(void *, const char *, unsigned int, dbus_error_t *);
typedef void (*dbus_connection_set_exit_on_disconnect_fn)(void *, int);
typedef int (*dbus_connection_add_filter_fn)(void *, int (*)(void *, void *, void *), void *, void (*)(void *));
typedef int (*dbus_connection_read_write_dispatch_fn)(void *, int);
typedef int (*dbus_connection_send_fn)(void *, void *, uint32_t *);
typedef void (*dbus_connection_flush_fn)(void *);
typedef void *(*dbus_message_new_method_return_fn)(void *);
typedef void *(*dbus_message_new_signal_fn)(const char *, const char *, const char *);
typedef void *(*dbus_message_ref_fn)(void *);
typedef void (*dbus_message_unref_fn)(void *);
typedef const char *(*dbus_message_get_member_fn)(void *);
typedef const char *(*dbus_message_get_interface_fn)(void *);
typedef const char *(*dbus_message_get_path_fn)(void *);
typedef int (*dbus_message_get_type_fn)(void *);
typedef int (*dbus_message_iter_init_fn)(void *, dbus_iter_t *);
typedef int (*dbus_message_iter_get_arg_type_fn)(dbus_iter_t *);
typedef void (*dbus_message_iter_get_basic_fn)(dbus_iter_t *, void *);
typedef void (*dbus_message_iter_recurse_fn)(dbus_iter_t *, dbus_iter_t *);
typedef int (*dbus_message_iter_next_fn)(dbus_iter_t *);
typedef void (*dbus_message_iter_init_append_fn)(void *, dbus_iter_t *);
typedef int (*dbus_message_iter_append_basic_fn)(dbus_iter_t *, int, const void *);
typedef int (*dbus_message_iter_open_container_fn)(dbus_iter_t *, int, const char *, dbus_iter_t *);
typedef int (*dbus_message_iter_close_container_fn)(dbus_iter_t *, dbus_iter_t *);

static dbus_bus_get_fn p_dbus_bus_get = 0;
static dbus_error_init_fn p_dbus_error_init = 0;
static dbus_error_free_fn p_dbus_error_free = 0;
static dbus_error_is_set_fn p_dbus_error_is_set = 0;
static dbus_bus_request_name_fn p_dbus_bus_request_name = 0;
static dbus_connection_set_exit_on_disconnect_fn p_dbus_connection_set_exit_on_disconnect = 0;
static dbus_connection_add_filter_fn p_dbus_connection_add_filter = 0;
static dbus_connection_read_write_dispatch_fn p_dbus_connection_read_write_dispatch = 0;
static dbus_connection_send_fn p_dbus_connection_send = 0;
static dbus_connection_flush_fn p_dbus_connection_flush = 0;
static dbus_message_new_method_return_fn p_dbus_message_new_method_return = 0;
static dbus_message_new_signal_fn p_dbus_message_new_signal = 0;
static dbus_message_ref_fn p_dbus_message_ref = 0;
static dbus_message_unref_fn p_dbus_message_unref = 0;
static dbus_message_get_member_fn p_dbus_message_get_member = 0;
static dbus_message_get_interface_fn p_dbus_message_get_interface = 0;
static dbus_message_get_path_fn p_dbus_message_get_path = 0;
static dbus_message_get_type_fn p_dbus_message_get_type = 0;
static dbus_message_iter_init_fn p_dbus_message_iter_init = 0;
static dbus_message_iter_get_arg_type_fn p_dbus_message_iter_get_arg_type = 0;
static dbus_message_iter_get_basic_fn p_dbus_message_iter_get_basic = 0;
static dbus_message_iter_recurse_fn p_dbus_message_iter_recurse = 0;
static dbus_message_iter_next_fn p_dbus_message_iter_next = 0;
static dbus_message_iter_init_append_fn p_dbus_message_iter_init_append = 0;
static dbus_message_iter_append_basic_fn p_dbus_message_iter_append_basic = 0;
static dbus_message_iter_open_container_fn p_dbus_message_iter_open_container = 0;
static dbus_message_iter_close_container_fn p_dbus_message_iter_close_container = 0;

static void *conn = 0;
static char engine_path_buf[512];
static const char *engine_path = "/org/freedesktop/IBus/Engine/0";
static int connected = 0;

#define DBUS_HANDLED 0
#define DBUS_NOT_YET_HANDLED 1

#define IBUS_TYPE_METHOD_CALL 1
#define IBUS_TYPE_SIGNAL 4
#define IBUS_TYPE_STRING 115
#define IBUS_TYPE_UINT32 117
#define IBUS_TYPE_INT32 105
#define IBUS_TYPE_BOOLEAN 98
#define IBUS_TYPE_VARIANT 118
#define IBUS_TYPE_STRUCT 114
#define IBUS_TYPE_ARRAY 97
#define IBUS_TYPE_DICT_ENTRY 101

#define IBUS_SIGNAL_IFACE "org.freedesktop.IBus.Engine"

typedef struct {
  int32_t kind;
  uint32_t a, b, c, d;
  char *text;
  int32_t text_len;
  void *reply_msg;
} ibus_event_t;

#define IBUS_EVENT_CAPACITY 128
static ibus_event_t ibus_queue[IBUS_EVENT_CAPACITY];
static int32_t ibus_head = 0;
static int32_t ibus_tail = 0;
static int32_t ibus_count = 0;

static void ibus_send_bool_reply(void *msg, int value);

static void ibus_push(int32_t kind, uint32_t a, uint32_t b, uint32_t c, uint32_t d, const char *text, int32_t text_len, void *reply_msg) {
  if (ibus_count >= IBUS_EVENT_CAPACITY) {
    // Queue full: answer any pending key call immediately with "not consumed"
    // instead of overwriting an existing event's reply message.
    if (reply_msg) {
      ibus_send_bool_reply(reply_msg, 0);
      p_dbus_message_unref(reply_msg);
      if (conn && p_dbus_connection_flush) p_dbus_connection_flush(conn);
    }
    return;
  }
  ibus_event_t *ev = &ibus_queue[ibus_tail];
  ev->kind = kind; ev->a = a; ev->b = b; ev->c = c; ev->d = d;
  ev->text = 0; ev->text_len = 0;
  ev->reply_msg = reply_msg;
  if (text && text_len > 0) {
    ev->text = (char *)malloc((size_t)text_len + 1);
    if (ev->text) { memcpy(ev->text, text, (size_t)text_len); ev->text[text_len] = 0; ev->text_len = text_len; }
  }
  ibus_tail = (ibus_tail + 1) % IBUS_EVENT_CAPACITY;
  ibus_count++;
}

static void ibus_send_reply(void *msg) {
  if (!conn || !msg) return;
  void *reply = p_dbus_message_new_method_return(msg);
  if (reply) {
    p_dbus_connection_send(conn, reply, 0);
    p_dbus_message_unref(reply);
  }
}

static void ibus_send_bool_reply(void *msg, int value) {
  if (!conn || !msg) return;
  void *reply = p_dbus_message_new_method_return(msg);
  if (!reply) return;
  dbus_iter_t it;
  p_dbus_message_iter_init_append(reply, &it);
  uint32_t b = value ? 1u : 0u;
  p_dbus_message_iter_append_basic(&it, IBUS_TYPE_BOOLEAN, &b);
  p_dbus_connection_send(conn, reply, 0);
  p_dbus_message_unref(reply);
}

/* Extract the text string from an IBusText variant (v) wrapping
 * (sa{sv}sv): type name, attachments, text, attrs. */
static void ibus_extract_text_variant(dbus_iter_t *it, char *out, size_t out_cap) {
  out[0] = 0;
  if (p_dbus_message_iter_get_arg_type(it) != IBUS_TYPE_VARIANT) return;
  dbus_iter_t var, st, arr;
  p_dbus_message_iter_recurse(it, &var);
  if (p_dbus_message_iter_get_arg_type(&var) != IBUS_TYPE_STRUCT) return;
  p_dbus_message_iter_recurse(&var, &st);
  /* child 0: type name string */
  if (p_dbus_message_iter_get_arg_type(&st) == IBUS_TYPE_STRING) {
    const char *type_name = "";
    p_dbus_message_iter_get_basic(&st, &type_name);
    (void)type_name;
  }
  /* child 1: attachments a{sv} */
  if (p_dbus_message_iter_next(&st) && p_dbus_message_iter_get_arg_type(&st) == IBUS_TYPE_ARRAY) {
    /* skip attachments */
  }
  /* child 2: text string */
  if (p_dbus_message_iter_next(&st) && p_dbus_message_iter_get_arg_type(&st) == IBUS_TYPE_STRING) {
    const char *text = "";
    p_dbus_message_iter_get_basic(&st, &text);
    if (text) {
      snprintf(out, out_cap, "%s", text);
    }
  }
  (void)arr;
}

static int ibus_filter(void *connection, void *msg, void *data) {
  (void)connection; (void)data;
  if (!msg || p_dbus_message_get_type(msg) != IBUS_TYPE_METHOD_CALL) return DBUS_NOT_YET_HANDLED;
  const char *iface = p_dbus_message_get_interface(msg);
  const char *member = p_dbus_message_get_member(msg);
  const char *path = p_dbus_message_get_path(msg);
  if (!member) return DBUS_NOT_YET_HANDLED;
  if (!iface || strcmp(iface, IBUS_SIGNAL_IFACE) != 0) return DBUS_NOT_YET_HANDLED;
  if (!path || !engine_path || strcmp(path, engine_path) != 0) return DBUS_NOT_YET_HANDLED;

  dbus_iter_t it;
  int has_args = p_dbus_message_iter_init(msg, &it);
  if (strcmp(member, "ProcessKeyEvent") == 0) {
    uint32_t keyval = 0, keycode = 0, state = 0;
    if (has_args) {
      uint32_t v = 0;
      if (p_dbus_message_iter_get_arg_type(&it) == IBUS_TYPE_UINT32) { p_dbus_message_iter_get_basic(&it, &v); keyval = v; }
      if (p_dbus_message_iter_next(&it)) { p_dbus_message_iter_get_basic(&it, &v); keycode = v; }
      if (p_dbus_message_iter_next(&it)) { p_dbus_message_iter_get_basic(&it, &v); state = v; }
    }
    // Each queued key event owns a reference to its own D-Bus call message so
    // concurrent ProcessKeyEvent calls receive the matching reply.
    ibus_push(1, keyval, keycode, state, 0, 0, 0, p_dbus_message_ref(msg));
    return DBUS_HANDLED;
  }
  if (strcmp(member, "FocusIn") == 0) { ibus_push(2, 0, 0, 0, 0, 0, 0, 0); ibus_send_reply(msg); return DBUS_HANDLED; }
  if (strcmp(member, "FocusOut") == 0) { ibus_push(3, 0, 0, 0, 0, 0, 0, 0); ibus_send_reply(msg); return DBUS_HANDLED; }
  if (strcmp(member, "Reset") == 0) { ibus_push(4, 0, 0, 0, 0, 0, 0, 0); ibus_send_reply(msg); return DBUS_HANDLED; }
  if (strcmp(member, "Enable") == 0 || strcmp(member, "Disable") == 0 ||
      strcmp(member, "SetCapabilities") == 0 || strcmp(member, "CursorUp") == 0 ||
      strcmp(member, "CursorDown") == 0) {
    ibus_send_reply(msg);
    return DBUS_HANDLED;
  }
  if (strcmp(member, "SetCursorLocation") == 0) {
    uint32_t x = 0, y = 0, w = 0, h = 0;
    if (has_args) {
      uint32_t v = 0;
      p_dbus_message_iter_get_basic(&it, &v); x = v;
      if (p_dbus_message_iter_next(&it)) { p_dbus_message_iter_get_basic(&it, &v); y = v; }
      if (p_dbus_message_iter_next(&it)) { p_dbus_message_iter_get_basic(&it, &v); w = v; }
      if (p_dbus_message_iter_next(&it)) { p_dbus_message_iter_get_basic(&it, &v); h = v; }
    }
    ibus_push(5, x, y, w, h, 0, 0, 0);
    ibus_send_reply(msg);
    return DBUS_HANDLED;
  }
  if (strcmp(member, "SetSurroundingText") == 0) {
    char text[4096];
    text[0] = 0;
    uint32_t cursor = 0, anchor = 0;
    if (has_args) {
      /* arg 0: variant holding IBusText */
      if (p_dbus_message_iter_get_arg_type(&it) == IBUS_TYPE_VARIANT) {
        ibus_extract_text_variant(&it, text, sizeof(text));
      }
      uint32_t v = 0;
      if (p_dbus_message_iter_next(&it)) { p_dbus_message_iter_get_basic(&it, &v); cursor = v; }
      if (p_dbus_message_iter_next(&it)) { p_dbus_message_iter_get_basic(&it, &v); anchor = v; }
    }
    ibus_push(6, cursor, anchor, 0, 0, text, (int32_t)strlen(text), 0);
    ibus_send_reply(msg);
    return DBUS_HANDLED;
  }
  if (strcmp(member, "PageUp") == 0) { ibus_push(7, 0, 0, 0, 0, 0, 0, 0); ibus_send_reply(msg); return DBUS_HANDLED; }
  if (strcmp(member, "PageDown") == 0) { ibus_push(8, 0, 0, 0, 0, 0, 0, 0); ibus_send_reply(msg); return DBUS_HANDLED; }
  if (strcmp(member, "CandidateClicked") == 0) {
    uint32_t index = 0, button = 0, state = 0;
    if (has_args) {
      uint32_t v = 0;
      p_dbus_message_iter_get_basic(&it, &v); index = v;
      if (p_dbus_message_iter_next(&it)) { p_dbus_message_iter_get_basic(&it, &v); button = v; }
      if (p_dbus_message_iter_next(&it)) { p_dbus_message_iter_get_basic(&it, &v); state = v; }
    }
    ibus_push(9, index, button, state, 0, 0, 0, 0);
    ibus_send_reply(msg);
    return DBUS_HANDLED;
  }
  return DBUS_NOT_YET_HANDLED;
}

static int load_ibus_symbols(void) {
  void *lib = dlopen("libdbus-1.so.3", RTLD_LAZY | RTLD_LOCAL);
  if (!lib) lib = dlopen("libdbus-1.so", RTLD_LAZY | RTLD_LOCAL);
  if (!lib) lib = dlopen("libdbus-1.dylib", RTLD_LAZY | RTLD_LOCAL);
  if (!lib) {
    fprintf(stderr, "ime.mbt/ibus: libdbus-1 not found\n");
    return 0;
  }
  p_dbus_bus_get = (dbus_bus_get_fn)dlsym(lib, "dbus_bus_get");
  p_dbus_error_init = (dbus_error_init_fn)dlsym(lib, "dbus_error_init");
  p_dbus_error_free = (dbus_error_free_fn)dlsym(lib, "dbus_error_free");
  p_dbus_error_is_set = (dbus_error_is_set_fn)dlsym(lib, "dbus_error_is_set");
  p_dbus_bus_request_name = (dbus_bus_request_name_fn)dlsym(lib, "dbus_bus_request_name");
  p_dbus_connection_set_exit_on_disconnect = (dbus_connection_set_exit_on_disconnect_fn)dlsym(lib, "dbus_connection_set_exit_on_disconnect");
  p_dbus_connection_add_filter = (dbus_connection_add_filter_fn)dlsym(lib, "dbus_connection_add_filter");
  p_dbus_connection_read_write_dispatch = (dbus_connection_read_write_dispatch_fn)dlsym(lib, "dbus_connection_read_write_dispatch");
  p_dbus_connection_send = (dbus_connection_send_fn)dlsym(lib, "dbus_connection_send");
  p_dbus_connection_flush = (dbus_connection_flush_fn)dlsym(lib, "dbus_connection_flush");
  p_dbus_message_new_method_return = (dbus_message_new_method_return_fn)dlsym(lib, "dbus_message_new_method_return");
  p_dbus_message_new_signal = (dbus_message_new_signal_fn)dlsym(lib, "dbus_message_new_signal");
  p_dbus_message_ref = (dbus_message_ref_fn)dlsym(lib, "dbus_message_ref");
  p_dbus_message_unref = (dbus_message_unref_fn)dlsym(lib, "dbus_message_unref");
  p_dbus_message_get_member = (dbus_message_get_member_fn)dlsym(lib, "dbus_message_get_member");
  p_dbus_message_get_interface = (dbus_message_get_interface_fn)dlsym(lib, "dbus_message_get_interface");
  p_dbus_message_get_path = (dbus_message_get_path_fn)dlsym(lib, "dbus_message_get_path");
  p_dbus_message_get_type = (dbus_message_get_type_fn)dlsym(lib, "dbus_message_get_type");
  p_dbus_message_iter_init = (dbus_message_iter_init_fn)dlsym(lib, "dbus_message_iter_init");
  p_dbus_message_iter_get_arg_type = (dbus_message_iter_get_arg_type_fn)dlsym(lib, "dbus_message_iter_get_arg_type");
  p_dbus_message_iter_get_basic = (dbus_message_iter_get_basic_fn)dlsym(lib, "dbus_message_iter_get_basic");
  p_dbus_message_iter_recurse = (dbus_message_iter_recurse_fn)dlsym(lib, "dbus_message_iter_recurse");
  p_dbus_message_iter_next = (dbus_message_iter_next_fn)dlsym(lib, "dbus_message_iter_next");
  p_dbus_message_iter_init_append = (dbus_message_iter_init_append_fn)dlsym(lib, "dbus_message_iter_init_append");
  p_dbus_message_iter_append_basic = (dbus_message_iter_append_basic_fn)dlsym(lib, "dbus_message_iter_append_basic");
  p_dbus_message_iter_open_container = (dbus_message_iter_open_container_fn)dlsym(lib, "dbus_message_iter_open_container");
  p_dbus_message_iter_close_container = (dbus_message_iter_close_container_fn)dlsym(lib, "dbus_message_iter_close_container");
  return p_dbus_bus_get && p_dbus_bus_request_name && p_dbus_connection_add_filter &&
         p_dbus_message_new_signal && p_dbus_message_ref && p_dbus_message_iter_recurse &&
         p_dbus_message_iter_open_container && p_dbus_message_iter_close_container;
}

int32_t ibus_ime_connect(const char *service_name, const char *path) {
  if (connected) return 1;
  if (!load_ibus_symbols()) return 0;
  dbus_error_t err;
  p_dbus_error_init(&err);
  conn = p_dbus_bus_get(0, &err); /* DBUS_BUS_SESSION = 0 */
  if (!conn) {
    if (p_dbus_error_is_set(&err)) fprintf(stderr, "ime.mbt/ibus: cannot connect to session bus\n");
    return 0;
  }
  p_dbus_connection_set_exit_on_disconnect(conn, 0);
  if (path) {
    // `path` is borrowed from MoonBit and may be released right after this
    // call, so copy it into a stable buffer owned by the shim.
    snprintf(engine_path_buf, sizeof(engine_path_buf), "%s", path);
    engine_path = engine_path_buf;
  }
  p_dbus_bus_request_name(conn, service_name, 0, &err);
  p_dbus_connection_add_filter(conn, ibus_filter, 0, 0);
  connected = 1;
  return 1;
}

int32_t ibus_ime_next_event(void) {
  if (!conn) return -1;
  if (ibus_count == 0) {
    if (!p_dbus_connection_read_write_dispatch(conn, 50)) return -1;
  }
  if (ibus_count == 0) return 0;
  return ibus_queue[ibus_head].kind;
}

void ibus_ime_event_pop(void) {
  if (ibus_count == 0) return;
  if (ibus_queue[ibus_head].reply_msg) {
    ibus_send_bool_reply(ibus_queue[ibus_head].reply_msg, 0);
    p_dbus_message_unref(ibus_queue[ibus_head].reply_msg);
    ibus_queue[ibus_head].reply_msg = 0;
  }
  if (ibus_queue[ibus_head].text) free(ibus_queue[ibus_head].text);
  ibus_queue[ibus_head].text = 0;
  ibus_head = (ibus_head + 1) % IBUS_EVENT_CAPACITY;
  ibus_count--;
}

int32_t ibus_ime_event_u32(int32_t index) {
  if (ibus_count == 0) return 0;
  ibus_event_t *ev = &ibus_queue[ibus_head];
  switch (index) {
    case 0: return (int32_t)ev->a;
    case 1: return (int32_t)ev->b;
    case 2: return (int32_t)ev->c;
    case 3: return (int32_t)ev->d;
    default: return 0;
  }
}
int32_t ibus_ime_event_text_len(void) { return ibus_count == 0 ? 0 : ibus_queue[ibus_head].text_len; }
int32_t ibus_ime_event_text_byte(int32_t index) {
  if (ibus_count == 0) return 0;
  ibus_event_t *ev = &ibus_queue[ibus_head];
  if (index < 0 || index >= ev->text_len || !ev->text) return 0;
  return (unsigned char)ev->text[index];
}

void ibus_ime_reply_key(int32_t consumed) {
  if (ibus_count > 0 && ibus_queue[ibus_head].kind == 1 && ibus_queue[ibus_head].reply_msg) {
    ibus_send_bool_reply(ibus_queue[ibus_head].reply_msg, consumed);
    p_dbus_message_unref(ibus_queue[ibus_head].reply_msg);
    ibus_queue[ibus_head].reply_msg = 0;
  }
  if (conn && p_dbus_connection_flush) p_dbus_connection_flush(conn);
}

/* ---- signal constructors ---------------------------------------------- */

static void append_empty_dict(dbus_iter_t *parent) {
  dbus_iter_t arr;
  p_dbus_message_iter_open_container(parent, IBUS_TYPE_ARRAY, "{sv}", &arr);
  p_dbus_message_iter_close_container(parent, &arr);
}

/* Append a variant wrapping an IBusText tuple: (s a{sv} s v). */
/* Append one IBusAttribute variant: (s a{sv} u u u u) =
 * (type name, attachments, type, value, start_index, end_index). */
static void append_ibus_attribute_variant(dbus_iter_t *arr, uint32_t attr_type, uint32_t value, uint32_t start, uint32_t end) {
  dbus_iter_t var, st;
  const char *type_name = "IBusAttribute";
  p_dbus_message_iter_open_container(arr, IBUS_TYPE_VARIANT, "(sa{sv}uuuu)", &var);
  p_dbus_message_iter_open_container(&var, IBUS_TYPE_STRUCT, 0, &st);
  p_dbus_message_iter_append_basic(&st, IBUS_TYPE_STRING, &type_name);
  append_empty_dict(&st);
  p_dbus_message_iter_append_basic(&st, IBUS_TYPE_UINT32, &attr_type);
  p_dbus_message_iter_append_basic(&st, IBUS_TYPE_UINT32, &value);
  p_dbus_message_iter_append_basic(&st, IBUS_TYPE_UINT32, &start);
  p_dbus_message_iter_append_basic(&st, IBUS_TYPE_UINT32, &end);
  p_dbus_message_iter_close_container(&var, &st);
  p_dbus_message_iter_close_container(arr, &var);
}

/* Decode a little-endian int32 from a MoonBit byte buffer without assuming
 * pointer alignment or host endianness. */
static int32_t ibus_read_i32_le(const uint8_t *p) {
  uint32_t v = (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
  return (int32_t)v;
}

/* Append a variant wrapping an IBusText tuple: (s a{sv} s v).
 * `starts`/`ends` are buffers of little-endian int32 character offsets into
 * the plain text; `kinds[i]` chooses the underline style: 0 = single,
 * 1 = thick (double). */
static void append_ibus_text_variant_attrs(dbus_iter_t *parent, const char *text,
                                           const uint8_t *starts, const uint8_t *ends,
                                           const uint8_t *kinds, int32_t attr_count) {
  dbus_iter_t var, st, attrs_var, attrs_st, attr_arr;
  const char *type_name = "IBusText";
  const char *attr_type = "IBusAttrList";
  const char *value = text ? text : "";
  p_dbus_message_iter_open_container(parent, IBUS_TYPE_VARIANT, "(sa{sv}sv)", &var);
  p_dbus_message_iter_open_container(&var, IBUS_TYPE_STRUCT, 0, &st);
  p_dbus_message_iter_append_basic(&st, IBUS_TYPE_STRING, &type_name);
  append_empty_dict(&st);
  p_dbus_message_iter_append_basic(&st, IBUS_TYPE_STRING, &value);
  p_dbus_message_iter_open_container(&st, IBUS_TYPE_VARIANT, "(sa{sv}av)", &attrs_var);
  p_dbus_message_iter_open_container(&attrs_var, IBUS_TYPE_STRUCT, 0, &attrs_st);
  p_dbus_message_iter_append_basic(&attrs_st, IBUS_TYPE_STRING, &attr_type);
  append_empty_dict(&attrs_st);
  p_dbus_message_iter_open_container(&attrs_st, IBUS_TYPE_ARRAY, "v", &attr_arr);
  if (starts && ends && kinds && attr_count > 0) {
    for (int32_t i = 0; i < attr_count; i++) {
      int32_t raw_start = ibus_read_i32_le(starts + (size_t)i * 4);
      int32_t raw_end = ibus_read_i32_le(ends + (size_t)i * 4);
      uint32_t start = raw_start < 0 ? 0u : (uint32_t)raw_start;
      uint32_t end = raw_end < 0 ? 0u : (uint32_t)raw_end;
      if (end <= start) continue;
      /* IBUS_ATTR_TYPE_UNDERLINE = 1; IBUS_ATTR_UNDERLINE_SINGLE = 1, DOUBLE = 2. */
      uint32_t attr_value = kinds[i] == 1 ? 2u : 1u;
      append_ibus_attribute_variant(&attr_arr, 1u, attr_value, start, end);
    }
  }
  p_dbus_message_iter_close_container(&attrs_st, &attr_arr);
  p_dbus_message_iter_close_container(&attrs_var, &attrs_st);
  p_dbus_message_iter_close_container(&st, &attrs_var);
  p_dbus_message_iter_close_container(&var, &st);
  p_dbus_message_iter_close_container(parent, &var);
}

static void append_ibus_text_variant(dbus_iter_t *parent, const char *text) {
  append_ibus_text_variant_attrs(parent, text, 0, 0, 0, 0);
}

/* Candidate list accumulation for UpdateLookupTable. */
#define IBUS_LOOKUP_MAX 64
static char *g_lookup_items[IBUS_LOOKUP_MAX];
static int32_t g_lookup_count = 0;
static int32_t g_lookup_page_size = 9;
static int32_t g_lookup_cursor_pos = 0;
static int32_t g_lookup_visible = 1;

static void lookup_clear(void) {
  for (int32_t i = 0; i < g_lookup_count; i++) {
    free(g_lookup_items[i]);
    g_lookup_items[i] = 0;
  }
  g_lookup_count = 0;
}

void ibus_ime_lookup_begin(int32_t page_size, int32_t cursor_pos, int32_t visible) {
  lookup_clear();
  g_lookup_page_size = page_size > 0 ? page_size : 9;
  g_lookup_cursor_pos = cursor_pos >= 0 ? cursor_pos : 0;
  g_lookup_visible = visible ? 1 : 0;
}

void ibus_ime_lookup_append(const uint8_t *text, int32_t len) {
  if (g_lookup_count >= IBUS_LOOKUP_MAX) return;
  if (!text || len < 0) return;
  char *copy = (char *)malloc((size_t)len + 1);
  if (!copy) return;
  memcpy(copy, text, (size_t)len);
  copy[len] = 0;
  g_lookup_items[g_lookup_count++] = copy;
}

/* Append a variant wrapping an IBusLookupTable:
 * (sa{sv} u u b b i av av): type, attachments, page_size, cursor_pos,
 * cursor_visible, round, orientation, candidates, labels. */
static void append_lookup_table_variant(dbus_iter_t *parent) {
  dbus_iter_t var, st, cands, labels;
  const char *type_name = "IBusLookupTable";
  uint32_t page_size = (uint32_t)g_lookup_page_size;
  uint32_t cursor_pos = (uint32_t)g_lookup_cursor_pos;
  uint32_t cursor_visible = 1;
  uint32_t round = 1;
  int32_t orientation = 0; /* horizontal */
  p_dbus_message_iter_open_container(parent, IBUS_TYPE_VARIANT, "(sa{sv}uubbiavav)", &var);
  p_dbus_message_iter_open_container(&var, IBUS_TYPE_STRUCT, 0, &st);
  p_dbus_message_iter_append_basic(&st, IBUS_TYPE_STRING, &type_name);
  append_empty_dict(&st);
  p_dbus_message_iter_append_basic(&st, IBUS_TYPE_UINT32, &page_size);
  p_dbus_message_iter_append_basic(&st, IBUS_TYPE_UINT32, &cursor_pos);
  p_dbus_message_iter_append_basic(&st, IBUS_TYPE_BOOLEAN, &cursor_visible);
  p_dbus_message_iter_append_basic(&st, IBUS_TYPE_BOOLEAN, &round);
  p_dbus_message_iter_append_basic(&st, IBUS_TYPE_INT32, &orientation);
  p_dbus_message_iter_open_container(&st, IBUS_TYPE_ARRAY, "v", &cands);
  for (int32_t i = 0; i < g_lookup_count; i++) {
    append_ibus_text_variant(&cands, g_lookup_items[i]);
  }
  p_dbus_message_iter_close_container(&st, &cands);
  /* labels: leave empty so IBus uses its default 1,2,3... labels. */
  p_dbus_message_iter_open_container(&st, IBUS_TYPE_ARRAY, "v", &labels);
  p_dbus_message_iter_close_container(&st, &labels);
  p_dbus_message_iter_close_container(&var, &st);
  p_dbus_message_iter_close_container(parent, &var);
}

static void ibus_send_message(void *sig) {
  if (!sig) return;
  p_dbus_connection_send(conn, sig, 0);
  p_dbus_message_unref(sig);
  if (p_dbus_connection_flush) p_dbus_connection_flush(conn);
}

void ibus_ime_commit_text(const uint8_t *text, int32_t len) {
  (void)len;
  if (!conn || !p_dbus_message_new_signal) return;
  void *sig = p_dbus_message_new_signal(engine_path, IBUS_SIGNAL_IFACE, "CommitText");
  if (!sig) return;
  dbus_iter_t it;
  p_dbus_message_iter_init_append(sig, &it);
  append_ibus_text_variant(&it, (const char *)text);
  ibus_send_message(sig);
}

void ibus_ime_update_preedit(const uint8_t *text, int32_t len, int32_t cursor, int32_t visible,
                             const uint8_t *starts, const uint8_t *ends,
                             const uint8_t *kinds, int32_t attr_count) {
  (void)len;
  if (!conn || !p_dbus_message_new_signal) return;
  void *sig = p_dbus_message_new_signal(engine_path, IBUS_SIGNAL_IFACE, "UpdatePreeditText");
  if (!sig) return;
  dbus_iter_t it;
  p_dbus_message_iter_init_append(sig, &it);
  append_ibus_text_variant_attrs(&it, (const char *)text, starts, ends, kinds, attr_count);
  uint32_t c = (uint32_t)(cursor < 0 ? 0 : cursor);
  uint32_t vis = visible ? 1u : 0u;
  uint32_t mode = 0; /* IBUS_ENGINE_PREEDIT_CLEAR */
  p_dbus_message_iter_append_basic(&it, IBUS_TYPE_UINT32, &c);
  p_dbus_message_iter_append_basic(&it, IBUS_TYPE_BOOLEAN, &vis);
  p_dbus_message_iter_append_basic(&it, IBUS_TYPE_UINT32, &mode);
  ibus_send_message(sig);
}

void ibus_ime_lookup_end(void) {
  if (!conn || !p_dbus_message_new_signal) { lookup_clear(); return; }
  void *sig = p_dbus_message_new_signal(engine_path, IBUS_SIGNAL_IFACE, "UpdateLookupTable");
  if (!sig) { lookup_clear(); return; }
  dbus_iter_t it;
  p_dbus_message_iter_init_append(sig, &it);
  append_lookup_table_variant(&it);
  uint32_t vis = g_lookup_visible ? 1u : 0u;
  p_dbus_message_iter_append_basic(&it, IBUS_TYPE_BOOLEAN, &vis);
  ibus_send_message(sig);
  lookup_clear();
}

void ibus_ime_hide_candidates(void) {
  if (!conn || !p_dbus_message_new_signal) return;
  void *sig = p_dbus_message_new_signal(engine_path, IBUS_SIGNAL_IFACE, "HideLookupTable");
  ibus_send_message(sig);
}

void ibus_ime_disconnect(void) {
  for (int32_t i = 0; i < ibus_count; i++) {
    int32_t idx = (ibus_head + i) % IBUS_EVENT_CAPACITY;
    if (ibus_queue[idx].reply_msg) {
      p_dbus_message_unref(ibus_queue[idx].reply_msg);
      ibus_queue[idx].reply_msg = 0;
    }
    if (ibus_queue[idx].text) {
      free(ibus_queue[idx].text);
      ibus_queue[idx].text = 0;
    }
  }
  ibus_head = ibus_tail = ibus_count = 0;
  lookup_clear();
  conn = 0;
  connected = 0;
}

#endif
