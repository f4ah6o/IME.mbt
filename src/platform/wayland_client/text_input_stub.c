/*
 * App-side Wayland zwp_text_input_v3 client shim.
 *
 * Like the input-method daemon shim, libwayland-client is loaded with dlopen
 * so the package builds without Wayland headers and reports unavailability at
 * runtime. Events are queued and polled by MoonBit with ti_next_event().
 */
#include <stdint.h>

#ifdef _WIN32
int32_t ti_connect(void) { return 0; }
int32_t ti_next_event(void) { return -1; }
void ti_event_pop(void) {}
void ti_disconnect(void) {}
void ti_enable(void) {}
void ti_disable(void) {}
void ti_commit(void) {}
void ti_set_surrounding_text(const uint8_t *t, int32_t c, int32_t a) { (void)t; (void)c; (void)a; }
void ti_set_cursor_rectangle(int32_t x, int32_t y, int32_t w, int32_t h) { (void)x; (void)y; (void)w; (void)h; }
int32_t ti_event_u32(int32_t i) { (void)i; return 0; }
int32_t ti_event_text_len(void) { return 0; }
int32_t ti_event_text_byte(int32_t i) { (void)i; return 0; }
#else

#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct wl_interface;
struct wl_message {
  const char *name;
  const char *signature;
  const struct wl_interface **types;
};
struct wl_interface {
  const char *name;
  int version;
  int method_count;
  const struct wl_message *methods;
  int event_count;
  const struct wl_message *events;
};

static const struct wl_interface *no_types[8] = { 0, 0, 0, 0, 0, 0, 0, 0 };
static const struct wl_interface wl_registry_interface;
static const struct wl_interface wl_seat_interface;
static const struct wl_interface zwp_text_input_manager_v3_interface;
static const struct wl_interface zwp_text_input_v3_interface;
static const struct wl_interface *get_text_input_types[2] = { 0, &zwp_text_input_v3_interface };
static const struct wl_interface *bind_types[4] = { 0, 0, 0, 0 };

static const struct wl_message registry_methods[] = { { "bind", "usun", bind_types } };
static const struct wl_message registry_events[] = {
  { "global", "usu", no_types }, { "global_remove", "u", no_types }
};
static const struct wl_interface wl_registry_interface = { "wl_registry", 1, 1, registry_methods, 2, registry_events };

static const struct wl_message seat_methods[] = {
  { "get_pointer", "n", no_types }, { "get_keyboard", "n", no_types },
  { "get_touch", "n", no_types }, { "release", "", no_types }
};
static const struct wl_interface wl_seat_interface = { "wl_seat", 7, 4, seat_methods, 0, 0 };

static const struct wl_message ti_manager_methods[] = {
  { "destroy", "", no_types }, { "get_text_input", "on", get_text_input_types }
};
static const struct wl_interface zwp_text_input_manager_v3_interface = {
  "zwp_text_input_manager_v3", 1, 2, ti_manager_methods, 0, 0
};

static const struct wl_message ti_methods[] = {
  { "destroy", "", no_types },
  { "enable", "", no_types },
  { "disable", "", no_types },
  { "set_surrounding_text", "sii", no_types },
  { "set_text_change_cause", "u", no_types },
  { "set_content_type", "uu", no_types },
  { "set_cursor_rectangle", "iiii", no_types },
  { "commit", "", no_types },
};
static const struct wl_message ti_events[] = {
  { "enter", "o", no_types },
  { "leave", "o", no_types },
  { "preedit_string", "sii", no_types },
  { "commit_string", "s", no_types },
  { "delete_surrounding_text", "uu", no_types },
  { "done", "u", no_types },
};
static const struct wl_interface zwp_text_input_v3_interface = {
  "zwp_text_input_v3", 1, 8, ti_methods, 6, ti_events
};

static void *libwl = 0;
static void *display = 0;
static struct wl_proxy *registry = 0;
static struct wl_proxy *seat = 0;
static struct wl_proxy *manager = 0;
static struct wl_proxy *text_input = 0;

typedef void *(*wl_display_connect_fn)(const char *);
typedef void (*wl_display_disconnect_fn)(void *);
typedef int (*wl_display_dispatch_fn)(void *);
typedef int (*wl_display_roundtrip_fn)(void *);
typedef int (*wl_display_flush_fn)(void *);
typedef struct wl_proxy *(*wl_proxy_marshal_flags_fn)(struct wl_proxy *, uint32_t, const struct wl_interface *, uint32_t, uint32_t, ...);
typedef int (*wl_proxy_add_listener_fn)(struct wl_proxy *, void (**)(void), void *);

static wl_display_connect_fn p_wl_display_connect = 0;
static wl_display_disconnect_fn p_wl_display_disconnect = 0;
static wl_display_dispatch_fn p_wl_display_dispatch = 0;
static wl_display_roundtrip_fn p_wl_display_roundtrip = 0;
static wl_display_flush_fn p_wl_display_flush = 0;
static wl_proxy_marshal_flags_fn p_wl_proxy_marshal_flags = 0;
static wl_proxy_add_listener_fn p_wl_proxy_add_listener = 0;

typedef struct {
  int32_t kind;
  uint32_t a, b, c;
  char *text;
  int32_t text_len;
} ti_event_t;

#define TI_EVENT_CAPACITY 128
static ti_event_t ti_queue[TI_EVENT_CAPACITY];
static int32_t ti_head = 0;
static int32_t ti_tail = 0;
static int32_t ti_count = 0;

static void ti_push(int32_t kind, uint32_t a, uint32_t b, uint32_t c, const char *text, int32_t text_len) {
  if (ti_count >= TI_EVENT_CAPACITY) return;
  ti_event_t *ev = &ti_queue[ti_tail];
  ev->kind = kind;
  ev->a = a;
  ev->b = b;
  ev->c = c;
  ev->text = 0;
  ev->text_len = 0;
  if (text && text_len > 0) {
    ev->text = (char *)malloc((size_t)text_len + 1);
    if (ev->text) {
      memcpy(ev->text, text, (size_t)text_len);
      ev->text[text_len] = 0;
      ev->text_len = text_len;
    }
  }
  ti_tail = (ti_tail + 1) % TI_EVENT_CAPACITY;
  ti_count++;
}

static void ti_enter(void *data, struct wl_proxy *proxy, struct wl_proxy *surface) {
  (void)data; (void)proxy; (void)surface;
  ti_push(1, 0, 0, 0, 0, 0);
}
static void ti_leave(void *data, struct wl_proxy *proxy, struct wl_proxy *surface) {
  (void)data; (void)proxy; (void)surface;
  ti_push(2, 0, 0, 0, 0, 0);
}
static void ti_preedit(void *data, struct wl_proxy *proxy, const char *text, int32_t cursor_begin, int32_t cursor_end) {
  (void)data; (void)proxy;
  ti_push(3, (uint32_t)cursor_begin, (uint32_t)cursor_end, 0, text, text ? (int32_t)strlen(text) : 0);
}
static void ti_commit_string(void *data, struct wl_proxy *proxy, const char *text) {
  (void)data; (void)proxy;
  ti_push(4, 0, 0, 0, text, text ? (int32_t)strlen(text) : 0);
}
static void ti_delete(void *data, struct wl_proxy *proxy, uint32_t before, uint32_t after) {
  (void)data; (void)proxy;
  ti_push(5, before, after, 0, 0, 0);
}
static void ti_done(void *data, struct wl_proxy *proxy, uint32_t serial) {
  (void)data; (void)proxy; (void)serial;
  ti_push(6, serial, 0, 0, 0, 0);
}

static void (*ti_listener_impl[])(void) = {
  (void (*)(void))ti_enter,
  (void (*)(void))ti_leave,
  (void (*)(void))ti_preedit,
  (void (*)(void))ti_commit_string,
  (void (*)(void))ti_delete,
  (void (*)(void))ti_done,
};

static struct wl_proxy *ti_bind(uint32_t name, const struct wl_interface *iface, uint32_t version) {
  return p_wl_proxy_marshal_flags(registry, 0, iface, version, 0, name, iface->name, version, (void *)0);
}

static void registry_global(void *data, struct wl_proxy *reg, uint32_t name, const char *interface, uint32_t version) {
  (void)data; (void)reg;
  if (strcmp(interface, "wl_seat") == 0 && !seat) {
    uint32_t v = version < 7 ? version : 7;
    seat = ti_bind(name, &wl_seat_interface, v);
  } else if (strcmp(interface, "zwp_text_input_manager_v3") == 0 && !manager) {
    manager = ti_bind(name, &zwp_text_input_manager_v3_interface, 1);
  }
}
static void registry_global_remove(void *data, struct wl_proxy *reg, uint32_t name) {
  (void)data; (void)reg; (void)name;
}
static void (*registry_listener_impl[])(void) = {
  (void (*)(void))registry_global, (void (*)(void))registry_global_remove,
};

int32_t ti_connect(void) {
  if (display) return 1;
  libwl = dlopen("libwayland-client.so.0", RTLD_LAZY | RTLD_LOCAL);
  if (!libwl) libwl = dlopen("libwayland-client.so", RTLD_LAZY | RTLD_LOCAL);
  if (!libwl) libwl = dlopen("libwayland-client.dylib", RTLD_LAZY | RTLD_LOCAL);
  if (!libwl) return 0;
  p_wl_display_connect = (wl_display_connect_fn)dlsym(libwl, "wl_display_connect");
  p_wl_display_disconnect = (wl_display_disconnect_fn)dlsym(libwl, "wl_display_disconnect");
  p_wl_display_dispatch = (wl_display_dispatch_fn)dlsym(libwl, "wl_display_dispatch");
  p_wl_display_roundtrip = (wl_display_roundtrip_fn)dlsym(libwl, "wl_display_roundtrip");
  p_wl_display_flush = (wl_display_flush_fn)dlsym(libwl, "wl_display_flush");
  p_wl_proxy_marshal_flags = (wl_proxy_marshal_flags_fn)dlsym(libwl, "wl_proxy_marshal_flags");
  p_wl_proxy_add_listener = (wl_proxy_add_listener_fn)dlsym(libwl, "wl_proxy_add_listener");
  if (!p_wl_display_connect || !p_wl_proxy_marshal_flags || !p_wl_proxy_add_listener) return 0;
  display = p_wl_display_connect(0);
  if (!display) return 0;
  registry = p_wl_proxy_marshal_flags((struct wl_proxy *)display, 1, &wl_registry_interface, 1, 0, (void *)0);
  if (!registry) return 0;
  p_wl_proxy_add_listener(registry, registry_listener_impl, 0);
  if (p_wl_display_roundtrip(display) < 0) return 0;
  if (!seat || !manager) {
    fprintf(stderr, "ime.mbt/wayland_client: compositor lacks zwp_text_input_manager_v3\n");
    return 0;
  }
  text_input = p_wl_proxy_marshal_flags(manager, 1, &zwp_text_input_v3_interface, 1, 0, seat, (void *)0);
  if (!text_input) return 0;
  p_wl_proxy_add_listener(text_input, ti_listener_impl, 0);
  return 1;
}

int32_t ti_next_event(void) {
  if (!display) return -1;
  if (ti_count == 0) {
    if (p_wl_display_flush) p_wl_display_flush(display);
    if (p_wl_display_dispatch(display) < 0) return -1;
  }
  if (ti_count == 0) return 0;
  return ti_queue[ti_head].kind;
}

void ti_event_pop(void) {
  if (ti_count == 0) return;
  if (ti_queue[ti_head].text) free(ti_queue[ti_head].text);
  ti_queue[ti_head].text = 0;
  ti_head = (ti_head + 1) % TI_EVENT_CAPACITY;
  ti_count--;
}

int32_t ti_event_u32(int32_t index) {
  if (ti_count == 0) return 0;
  ti_event_t *ev = &ti_queue[ti_head];
  if (index == 0) return (int32_t)ev->a;
  if (index == 1) return (int32_t)ev->b;
  if (index == 2) return (int32_t)ev->c;
  return 0;
}
int32_t ti_event_text_len(void) { return ti_count == 0 ? 0 : ti_queue[ti_head].text_len; }
int32_t ti_event_text_byte(int32_t index) {
  if (ti_count == 0) return 0;
  ti_event_t *ev = &ti_queue[ti_head];
  if (index < 0 || index >= ev->text_len || !ev->text) return 0;
  return (unsigned char)ev->text[index];
}

void ti_disconnect(void) {
  if (p_wl_display_disconnect && display) p_wl_display_disconnect(display);
  display = 0;
  registry = seat = manager = text_input = 0;
}

void ti_enable(void) {
  if (text_input && p_wl_proxy_marshal_flags) p_wl_proxy_marshal_flags(text_input, 1, (const struct wl_interface *)0, 1, 0);
}
void ti_disable(void) {
  if (text_input && p_wl_proxy_marshal_flags) p_wl_proxy_marshal_flags(text_input, 2, (const struct wl_interface *)0, 1, 0);
}
void ti_set_surrounding_text(const uint8_t *text, int32_t cursor, int32_t anchor) {
  if (text_input && p_wl_proxy_marshal_flags) {
    const char *s = text ? (const char *)text : "";
    p_wl_proxy_marshal_flags(text_input, 3, (const struct wl_interface *)0, 1, 0, s, cursor, anchor);
  }
}
void ti_set_cursor_rectangle(int32_t x, int32_t y, int32_t w, int32_t h) {
  if (text_input && p_wl_proxy_marshal_flags) {
    p_wl_proxy_marshal_flags(text_input, 6, (const struct wl_interface *)0, 1, 0, x, y, w, h);
  }
}
void ti_commit(void) {
  if (text_input && p_wl_proxy_marshal_flags) p_wl_proxy_marshal_flags(text_input, 7, (const struct wl_interface *)0, 1, 0);
  if (display && p_wl_display_flush) p_wl_display_flush(display);
}

#endif
