/*
 * Wayland input-method-unstable-v2 backend shim for ime.mbt.
 *
 * libwayland-client and libxkbcommon are resolved at runtime with dlopen so
 * this package builds on hosts without Wayland development headers (macOS CI,
 * containers) and reports a clear error when no compositor is available.
 * Wayland events are queued and polled from MoonBit via wl_ime_next_event().
 */
#include <stdint.h>

#ifdef _WIN32
/* Native Windows builds do not run this backend. */
int32_t wl_ime_connect(void) { return 0; }
int32_t wl_ime_next_event(void) { return -1; }
void wl_ime_event_pop(void) {}
void wl_ime_disconnect(void) {}
int32_t wl_ime_is_active(void) { return 0; }
void wl_ime_set_preedit(const uint8_t *t, int32_t n, int32_t a, int32_t b) { (void)t; (void)n; (void)a; (void)b; }
void wl_ime_commit_string(const uint8_t *t, int32_t n) { (void)t; (void)n; }
void wl_ime_delete_surrounding(int32_t a, int32_t b) { (void)a; (void)b; }
void wl_ime_commit(void) {}
void wl_ime_forward_key(uint32_t k, uint32_t s) { (void)k; (void)s; }
int32_t wl_ime_event_u32(int32_t i) { (void)i; return 0; }
int32_t wl_ime_event_text_len(void) { return 0; }
int32_t wl_ime_event_text_byte(int32_t i) { (void)i; return 0; }
#else

#include <dlfcn.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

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
static const struct wl_interface wl_compositor_interface;
static const struct wl_interface wl_surface_interface;
static const struct wl_interface wl_seat_interface;
static const struct wl_interface zwp_input_method_manager_v2_interface;
static const struct wl_interface zwp_input_method_v2_interface;
static const struct wl_interface zwp_input_method_keyboard_grab_v2_interface;
static const struct wl_interface zwp_virtual_keyboard_manager_v1_interface;
static const struct wl_interface zwp_virtual_keyboard_v1_interface;
static const struct wl_interface zwp_input_popup_surface_v2_interface;

static const struct wl_interface *bind_types[4] = { 0, 0, 0, 0 };
static const struct wl_interface *create_surface_types[1] = { &wl_surface_interface };
static const struct wl_interface *get_input_method_types[2] = { 0, &zwp_input_method_v2_interface };
static const struct wl_interface *grab_keyboard_types[1] = { &zwp_input_method_keyboard_grab_v2_interface };
static const struct wl_interface *popup_types[2] = { &zwp_input_popup_surface_v2_interface, &wl_surface_interface };
static const struct wl_interface *create_vk_types[2] = { 0, &zwp_virtual_keyboard_v1_interface };

static const struct wl_message registry_methods[] = {
  { "bind", "usun", bind_types },
};
static const struct wl_message registry_events[] = {
  { "global", "usu", no_types },
  { "global_remove", "u", no_types },
};
static const struct wl_interface wl_registry_interface = {
  "wl_registry", 1, 1, registry_methods, 2, registry_events
};

static const struct wl_message compositor_methods[] = {
  { "create_surface", "n", create_surface_types },
  { "create_region", "n", no_types },
};
static const struct wl_interface wl_compositor_interface = {
  "wl_compositor", 4, 2, compositor_methods, 0, 0
};

static const struct wl_message surface_methods[] = {
  { "destroy", "", no_types },
  { "attach", "?oii", no_types },
  { "damage", "oiiii", no_types },
  { "frame", "n", no_types },
  { "set_opaque_region", "?o", no_types },
  { "set_input_region", "?o", no_types },
  { "commit", "", no_types },
};
static const struct wl_interface wl_surface_interface = {
  "wl_surface", 4, 7, surface_methods, 2, 0
};

static const struct wl_message seat_methods[] = {
  { "get_pointer", "n", no_types },
  { "get_keyboard", "n", no_types },
  { "get_touch", "n", no_types },
  { "release", "", no_types },
};
static const struct wl_message seat_events[] = {
  { "capabilities", "u", no_types },
  { "name", "s", no_types },
};
static const struct wl_interface wl_seat_interface = {
  "wl_seat", 7, 4, seat_methods, 2, seat_events
};

static const struct wl_message im_manager_methods[] = {
  { "get_input_method", "on", get_input_method_types },
  { "destroy", "", no_types },
};
static const struct wl_interface zwp_input_method_manager_v2_interface = {
  "zwp_input_method_manager_v2", 1, 2, im_manager_methods, 0, 0
};

static const struct wl_message im_methods[] = {
  { "commit_string", "s", no_types },
  { "set_preedit_string", "sii", no_types },
  { "delete_surrounding_text", "uu", no_types },
  { "commit", "u", no_types },
  { "get_input_popup_surface", "no", popup_types },
  { "grab_keyboard", "n", grab_keyboard_types },
  { "destroy", "", no_types },
};
static const struct wl_message im_events[] = {
  { "activate", "", no_types },
  { "deactivate", "", no_types },
  { "surrounding_text", "suu", no_types },
  { "text_change_cause", "u", no_types },
  { "content_type", "uu", no_types },
  { "done", "", no_types },
  { "unavailable", "", no_types },
};
static const struct wl_interface zwp_input_method_v2_interface = {
  "zwp_input_method_v2", 1, 7, im_methods, 7, im_events
};

static const struct wl_message grab_methods[] = {
  { "release", "", no_types },
};
static const struct wl_message grab_events[] = {
  { "keymap", "uhu", no_types },
  { "key", "uuuu", no_types },
  { "modifiers", "uuuu", no_types },
  { "repeat_info", "ii", no_types },
};
static const struct wl_interface zwp_input_method_keyboard_grab_v2_interface = {
  "zwp_input_method_keyboard_grab_v2", 1, 1, grab_methods, 4, grab_events
};

static const struct wl_message vk_manager_methods[] = {
  { "create_virtual_keyboard", "on", create_vk_types },
  { "destroy", "", no_types },
};
static const struct wl_interface zwp_virtual_keyboard_manager_v1_interface = {
  "zwp_virtual_keyboard_manager_v1", 1, 2, vk_manager_methods, 0, 0
};

static const struct wl_message vk_methods[] = {
  { "keymap", "uhu", no_types },
  { "key", "uuu", no_types },
  { "modifiers", "uuuu", no_types },
  { "destroy", "", no_types },
};
static const struct wl_interface zwp_virtual_keyboard_v1_interface = {
  "zwp_virtual_keyboard_v1", 1, 4, vk_methods, 0, 0
};

static const struct wl_message popup_methods[] = {
  { "destroy", "", no_types },
};
static const struct wl_message popup_events[] = {
  { "text_input_rectangle", "iiii", no_types },
};
static const struct wl_interface zwp_input_popup_surface_v2_interface = {
  "zwp_input_popup_surface_v2", 1, 1, popup_methods, 1, popup_events
};

/* ---- libwayland-client dynamic symbols -------------------------------- */

static void *libwl = 0;
static void *libxkb = 0;
static void *display = 0;
static struct wl_proxy *registry = 0;
static struct wl_proxy *compositor = 0;
static struct wl_proxy *seat = 0;
static struct wl_proxy *im_manager = 0;
static struct wl_proxy *im = 0;
static struct wl_proxy *grab = 0;
static struct wl_proxy *vk_manager = 0;
static struct wl_proxy *vk = 0;
static struct wl_proxy *popup_surface = 0;
static struct wl_proxy *wl_surface = 0;
static int active = 0;
static uint32_t done_serial = 0;
static uint32_t mods_bits = 0;

typedef void *(*wl_display_connect_fn)(const char *);
typedef void (*wl_display_disconnect_fn)(void *);
typedef int (*wl_display_dispatch_fn)(void *);
typedef int (*wl_display_roundtrip_fn)(void *);
typedef int (*wl_display_flush_fn)(void *);
typedef struct wl_proxy *(*wl_proxy_marshal_flags_fn)(struct wl_proxy *, uint32_t, const struct wl_interface *, uint32_t, uint32_t, ...);
typedef int (*wl_proxy_add_listener_fn)(struct wl_proxy *, void (**)(void), void *);
typedef void (*wl_proxy_destroy_fn)(struct wl_proxy *);
typedef uint32_t (*wl_proxy_get_version_fn)(struct wl_proxy *);

static wl_display_connect_fn p_wl_display_connect = 0;
static wl_display_disconnect_fn p_wl_display_disconnect = 0;
static wl_display_dispatch_fn p_wl_display_dispatch = 0;
static wl_display_roundtrip_fn p_wl_display_roundtrip = 0;
static wl_display_flush_fn p_wl_display_flush = 0;
static wl_proxy_marshal_flags_fn p_wl_proxy_marshal_flags = 0;
static wl_proxy_add_listener_fn p_wl_proxy_add_listener = 0;
static wl_proxy_destroy_fn p_wl_proxy_destroy = 0;
static wl_proxy_get_version_fn p_wl_proxy_get_version = 0;

/* ---- xkbcommon dynamic symbols ---------------------------------------- */

typedef void *(*xkb_context_new_fn)(int);
typedef void *(*xkb_keymap_new_from_string_fn)(void *, const char *, int, int);
typedef void *(*xkb_state_new_fn)(void *);
typedef uint32_t (*xkb_state_key_get_one_sym_fn)(void *, uint32_t);
typedef int (*xkb_state_update_mask_fn)(void *, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t);
typedef int (*xkb_state_mod_name_is_active_fn)(void *, const char *, int);
typedef void (*xkb_keymap_unref_fn)(void *);
typedef void (*xkb_state_unref_fn)(void *);
typedef void (*xkb_context_unref_fn)(void *);

static xkb_context_new_fn p_xkb_context_new = 0;
static xkb_keymap_new_from_string_fn p_xkb_keymap_new_from_string = 0;
static xkb_state_new_fn p_xkb_state_new = 0;
static xkb_state_key_get_one_sym_fn p_xkb_state_key_get_one_sym = 0;
static xkb_state_update_mask_fn p_xkb_state_update_mask = 0;
static xkb_state_mod_name_is_active_fn p_xkb_state_mod_name_is_active = 0;
static xkb_keymap_unref_fn p_xkb_keymap_unref = 0;
static xkb_state_unref_fn p_xkb_state_unref = 0;
static xkb_context_unref_fn p_xkb_context_unref = 0;

static void *xkb_context = 0;
static void *xkb_keymap = 0;
static void *xkb_state = 0;

/* ---- event queue ------------------------------------------------------ */

typedef struct {
  int32_t kind;
  uint32_t a, b, c, d;
  char *text;
  int32_t text_len;
} wl_event_t;

#define WL_EVENT_CAPACITY 128
static wl_event_t event_queue[WL_EVENT_CAPACITY];
static int32_t event_head = 0;
static int32_t event_tail = 0;
static int32_t event_count = 0;

static void push_event(int32_t kind, uint32_t a, uint32_t b, uint32_t c, uint32_t d, const char *text, int32_t text_len) {
  if (event_count >= WL_EVENT_CAPACITY) return;
  wl_event_t *ev = &event_queue[event_tail];
  ev->kind = kind;
  ev->a = a;
  ev->b = b;
  ev->c = c;
  ev->d = d;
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
  event_tail = (event_tail + 1) % WL_EVENT_CAPACITY;
  event_count++;
}

/* ---- Wayland event handlers ------------------------------------------- */

static void handle_keymap(int32_t fd, uint32_t size) {
  if (fd < 0 || size == 0) return;
  void *data = mmap(0, size, PROT_READ, MAP_PRIVATE, fd, 0);
  if (data == MAP_FAILED) {
    close(fd);
    return;
  }
  if (p_xkb_context_new && p_xkb_keymap_new_from_string) {
    if (!xkb_context) xkb_context = p_xkb_context_new(0);
    if (xkb_context) {
      if (xkb_keymap && p_xkb_keymap_unref) p_xkb_keymap_unref(xkb_keymap);
      if (xkb_state && p_xkb_state_unref) p_xkb_state_unref(xkb_state);
      xkb_keymap = p_xkb_keymap_new_from_string(xkb_context, (const char *)data, 1, 0);
      xkb_state = xkb_keymap ? p_xkb_state_new(xkb_keymap) : 0;
    }
  }
  if (vk && p_wl_proxy_marshal_flags) {
    /* Forward the compositor-provided keymap fd to the virtual keyboard. */
    p_wl_proxy_marshal_flags(vk, 0, (const struct wl_interface *)0, 1, 0, (uint32_t)1, fd, size);
  }
  munmap(data, size);
  close(fd);
}

static void grab_keymap(void *data, struct wl_proxy *proxy, uint32_t format, int32_t fd, uint32_t size) {
  (void)data;
  (void)proxy;
  (void)format;
  handle_keymap(fd, size);
}

static void grab_key(void *data, struct wl_proxy *proxy, uint32_t serial, uint32_t time, uint32_t key, uint32_t state) {
  (void)data;
  (void)proxy;
  (void)serial;
  (void)time;
  uint32_t keysym = 0;
  if (xkb_state && p_xkb_state_key_get_one_sym) {
    keysym = p_xkb_state_key_get_one_sym(xkb_state, key + 8);
  }
  push_event(3, key, keysym, mods_bits, state, 0, 0);
}

static void compute_mods(void) {
  uint32_t bits = 0;
  if (xkb_state && p_xkb_state_mod_name_is_active) {
    if (p_xkb_state_mod_name_is_active(xkb_state, "Shift", 7)) bits |= 1;
    if (p_xkb_state_mod_name_is_active(xkb_state, "Control", 7)) bits |= 2;
    if (p_xkb_state_mod_name_is_active(xkb_state, "Mod1", 7)) bits |= 4;
    if (p_xkb_state_mod_name_is_active(xkb_state, "Mod4", 7)) bits |= 8;
    if (p_xkb_state_mod_name_is_active(xkb_state, "Lock", 7)) bits |= 16;
  }
  mods_bits = bits;
}

static void grab_modifiers(void *data, struct wl_proxy *proxy, uint32_t serial, uint32_t depressed, uint32_t latched, uint32_t locked, uint32_t group) {
  (void)data;
  (void)proxy;
  (void)serial;
  if (xkb_state && p_xkb_state_update_mask) {
    p_xkb_state_update_mask(xkb_state, depressed, latched, locked, 0, 0, group);
  }
  compute_mods();
}

static void grab_repeat_info(void *data, struct wl_proxy *proxy, int32_t rate, int32_t delay) {
  (void)data;
  (void)proxy;
  (void)rate;
  (void)delay;
}

static void (*grab_listener_impl[])(void) = {
  (void (*)(void))grab_keymap,
  (void (*)(void))grab_key,
  (void (*)(void))grab_modifiers,
  (void (*)(void))grab_repeat_info,
};

static void im_activate(void *data, struct wl_proxy *proxy) {
  (void)data;
  (void)proxy;
  active = 1;
  push_event(1, 0, 0, 0, 0, 0, 0);
}

static void im_deactivate(void *data, struct wl_proxy *proxy) {
  (void)data;
  (void)proxy;
  active = 0;
  push_event(2, 0, 0, 0, 0, 0, 0);
}

static void im_surrounding_text(void *data, struct wl_proxy *proxy, const char *text, uint32_t cursor, uint32_t anchor) {
  (void)data;
  (void)proxy;
  int32_t len = text ? (int32_t)strlen(text) : 0;
  push_event(4, cursor, anchor, 0, 0, text, len);
}

static void im_text_change_cause(void *data, struct wl_proxy *proxy, uint32_t cause) {
  (void)data;
  (void)proxy;
  (void)cause;
}

static void im_content_type(void *data, struct wl_proxy *proxy, uint32_t hint, uint32_t purpose) {
  (void)data;
  (void)proxy;
  push_event(5, hint, purpose, 0, 0, 0, 0);
}

static void im_done(void *data, struct wl_proxy *proxy) {
  (void)data;
  (void)proxy;
  /* The commit serial is the number of done events already received. */
  done_serial++;
}

static void im_unavailable(void *data, struct wl_proxy *proxy) {
  (void)data;
  (void)proxy;
  push_event(7, 0, 0, 0, 0, 0, 0);
}

static void (*im_listener_impl[])(void) = {
  (void (*)(void))im_activate,
  (void (*)(void))im_deactivate,
  (void (*)(void))im_surrounding_text,
  (void (*)(void))im_text_change_cause,
  (void (*)(void))im_content_type,
  (void (*)(void))im_done,
  (void (*)(void))im_unavailable,
};

static void popup_rectangle(void *data, struct wl_proxy *proxy, int32_t x, int32_t y, int32_t width, int32_t height) {
  (void)data;
  (void)proxy;
  push_event(8, (uint32_t)x, (uint32_t)y, (uint32_t)width, (uint32_t)height, 0, 0);
}
static void (*popup_listener_impl[])(void) = { (void (*)(void))popup_rectangle };

static struct wl_proxy *bind_global(uint32_t name, const struct wl_interface *iface, uint32_t version) {
  return p_wl_proxy_marshal_flags(registry, 0, iface, version, 0, name, iface->name, version, (void *)0);
}

static void registry_global(void *data, struct wl_proxy *reg, uint32_t name, const char *interface, uint32_t version) {
  (void)data;
  (void)reg;
  if (strcmp(interface, "wl_compositor") == 0 && !compositor) {
    uint32_t v = version < 4 ? version : 4;
    compositor = bind_global(name, &wl_compositor_interface, v);
  } else if (strcmp(interface, "wl_seat") == 0 && !seat) {
    uint32_t v = version < 7 ? version : 7;
    seat = bind_global(name, &wl_seat_interface, v);
  } else if (strcmp(interface, "zwp_input_method_manager_v2") == 0 && !im_manager) {
    im_manager = bind_global(name, &zwp_input_method_manager_v2_interface, 1);
  } else if (strcmp(interface, "zwp_virtual_keyboard_manager_v1") == 0 && !vk_manager) {
    vk_manager = bind_global(name, &zwp_virtual_keyboard_manager_v1_interface, 1);
  }
}

static void registry_global_remove(void *data, struct wl_proxy *reg, uint32_t name) {
  (void)data;
  (void)reg;
  (void)name;
}

static void (*registry_listener_impl[])(void) = {
  (void (*)(void))registry_global,
  (void (*)(void))registry_global_remove,
};

static int load_symbols(void) {
  libwl = dlopen("libwayland-client.so.0", RTLD_LAZY | RTLD_LOCAL);
  if (!libwl) libwl = dlopen("libwayland-client.so", RTLD_LAZY | RTLD_LOCAL);
  if (!libwl) libwl = dlopen("libwayland-client.dylib", RTLD_LAZY | RTLD_LOCAL);
  if (!libwl) {
    fprintf(stderr, "ime.mbt/wayland: libwayland-client not found: %s\n", dlerror());
    return 0;
  }
  p_wl_display_connect = (wl_display_connect_fn)dlsym(libwl, "wl_display_connect");
  p_wl_display_disconnect = (wl_display_disconnect_fn)dlsym(libwl, "wl_display_disconnect");
  p_wl_display_dispatch = (wl_display_dispatch_fn)dlsym(libwl, "wl_display_dispatch");
  p_wl_display_roundtrip = (wl_display_roundtrip_fn)dlsym(libwl, "wl_display_roundtrip");
  p_wl_display_flush = (wl_display_flush_fn)dlsym(libwl, "wl_display_flush");
  p_wl_proxy_marshal_flags = (wl_proxy_marshal_flags_fn)dlsym(libwl, "wl_proxy_marshal_flags");
  p_wl_proxy_add_listener = (wl_proxy_add_listener_fn)dlsym(libwl, "wl_proxy_add_listener");
  p_wl_proxy_destroy = (wl_proxy_destroy_fn)dlsym(libwl, "wl_proxy_destroy");
  p_wl_proxy_get_version = (wl_proxy_get_version_fn)dlsym(libwl, "wl_proxy_get_version");
  if (!p_wl_display_connect || !p_wl_proxy_marshal_flags || !p_wl_proxy_add_listener) {
    fprintf(stderr, "ime.mbt/wayland: libwayland-client is missing required symbols\n");
    return 0;
  }
  libxkb = dlopen("libxkbcommon.so.0", RTLD_LAZY | RTLD_LOCAL);
  if (!libxkb) libxkb = dlopen("libxkbcommon.so", RTLD_LAZY | RTLD_LOCAL);
  if (!libxkb) libxkb = dlopen("libxkbcommon.dylib", RTLD_LAZY | RTLD_LOCAL);
  if (libxkb) {
    p_xkb_context_new = (xkb_context_new_fn)dlsym(libxkb, "xkb_context_new");
    p_xkb_keymap_new_from_string = (xkb_keymap_new_from_string_fn)dlsym(libxkb, "xkb_keymap_new_from_string");
    p_xkb_state_new = (xkb_state_new_fn)dlsym(libxkb, "xkb_state_new");
    p_xkb_state_key_get_one_sym = (xkb_state_key_get_one_sym_fn)dlsym(libxkb, "xkb_state_key_get_one_sym");
    p_xkb_state_update_mask = (xkb_state_update_mask_fn)dlsym(libxkb, "xkb_state_update_mask");
    p_xkb_state_mod_name_is_active = (xkb_state_mod_name_is_active_fn)dlsym(libxkb, "xkb_state_mod_name_is_active");
    p_xkb_keymap_unref = (xkb_keymap_unref_fn)dlsym(libxkb, "xkb_keymap_unref");
    p_xkb_state_unref = (xkb_state_unref_fn)dlsym(libxkb, "xkb_state_unref");
    p_xkb_context_unref = (xkb_context_unref_fn)dlsym(libxkb, "xkb_context_unref");
  } else {
    fprintf(stderr, "ime.mbt/wayland: libxkbcommon not found; keys will not be translated\n");
  }
  return 1;
}

int32_t wl_ime_connect(void) {
  if (display) return 1;
  if (!load_symbols()) return 0;
  display = p_wl_display_connect(0);
  if (!display) {
    fprintf(stderr, "ime.mbt/wayland: cannot connect to WAYLAND_DISPLAY\n");
    return 0;
  }
  registry = p_wl_proxy_marshal_flags((struct wl_proxy *)display, 1, &wl_registry_interface, 1, 0, (void *)0);
  if (!registry) return 0;
  p_wl_proxy_add_listener(registry, registry_listener_impl, 0);
  if (p_wl_display_roundtrip(display) < 0) return 0;
  if (!im_manager || !vk_manager || !seat || !compositor) {
    fprintf(stderr, "ime.mbt/wayland: compositor lacks zwp_input_method_v2 / virtual-keyboard support\n");
    return 0;
  }
  // zwp_input_method_manager_v2 opcodes: get_input_method=0, destroy=1.
  im = p_wl_proxy_marshal_flags(im_manager, 0, &zwp_input_method_v2_interface, 1, 0, seat, (void *)0);
  if (!im) return 0;
  p_wl_proxy_add_listener(im, im_listener_impl, 0);
  // zwp_input_method_v2: commit_string=0, set_preedit_string=1,
  // delete_surrounding_text=2, commit=3, get_input_popup_surface=4,
  // grab_keyboard=5 (new_id only), destroy=6.
  grab = p_wl_proxy_marshal_flags(im, 5, &zwp_input_method_keyboard_grab_v2_interface, 1, 0, (void *)0);
  if (grab) p_wl_proxy_add_listener(grab, grab_listener_impl, 0);
  vk = p_wl_proxy_marshal_flags(vk_manager, 0, &zwp_virtual_keyboard_v1_interface, 1, 0, seat, (void *)0);
  wl_surface = p_wl_proxy_marshal_flags(compositor, 0, &wl_surface_interface, 1, 0, (void *)0);
  if (wl_surface) {
    // get_input_popup_surface has signature "no": new_id first, then wl_surface.
    popup_surface = p_wl_proxy_marshal_flags(im, 4, &zwp_input_popup_surface_v2_interface, 1, 0, (void *)0, wl_surface);
    if (popup_surface) p_wl_proxy_add_listener(popup_surface, popup_listener_impl, 0);
  }
  if (p_wl_display_roundtrip(display) < 0) return 0;
  return 1;
}

int32_t wl_ime_next_event(void) {
  if (!display) return -1;
  if (event_count == 0) {
    if (p_wl_display_flush && p_wl_display_flush(display) < 0) {
      /* flush may fail with EAGAIN when the socket is full; dispatch handles it */
    }
    if (p_wl_display_dispatch(display) < 0) return -1;
  }
  if (event_count == 0) return 0;
  wl_event_t *ev = &event_queue[event_head];
  int32_t kind = ev->kind;
  return kind; /* data stays valid until wl_ime_event_pop */
}

/* Callers must pop after reading event data. */
int32_t wl_ime_event_pop(void) {
  if (event_count == 0) return -1;
  if (event_queue[event_head].text) free(event_queue[event_head].text);
  event_queue[event_head].text = 0;
  event_head = (event_head + 1) % WL_EVENT_CAPACITY;
  event_count--;
  return 0;
}

int32_t wl_ime_event_u32(int32_t index) {
  if (event_count == 0) return 0;
  wl_event_t *ev = &event_queue[event_head];
  switch (index) {
    case 0: return (int32_t)ev->a;
    case 1: return (int32_t)ev->b;
    case 2: return (int32_t)ev->c;
    case 3: return (int32_t)ev->d;
    default: return 0;
  }
}

int32_t wl_ime_event_text_len(void) {
  if (event_count == 0) return 0;
  return event_queue[event_head].text_len;
}

int32_t wl_ime_event_text_byte(int32_t index) {
  if (event_count == 0) return 0;
  wl_event_t *ev = &event_queue[event_head];
  if (index < 0 || index >= ev->text_len || !ev->text) return 0;
  return (unsigned char)ev->text[index];
}

void wl_ime_disconnect(void) {
  if (p_wl_display_disconnect && display) p_wl_display_disconnect(display);
  display = 0;
  registry = compositor = seat = im_manager = im = grab = vk_manager = vk = popup_surface = wl_surface = 0;
  active = 0;
  done_serial = 0;
  mods_bits = 0;
  for (int32_t i = 0; i < event_count; i++) {
    int32_t idx = (event_head + i) % WL_EVENT_CAPACITY;
    if (event_queue[idx].text) free(event_queue[idx].text);
    event_queue[idx].text = 0;
  }
  event_head = event_tail = event_count = 0;
  if (xkb_state && p_xkb_state_unref) p_xkb_state_unref(xkb_state);
  if (xkb_keymap && p_xkb_keymap_unref) p_xkb_keymap_unref(xkb_keymap);
  if (xkb_context && p_xkb_context_unref) p_xkb_context_unref(xkb_context);
  xkb_context = xkb_keymap = xkb_state = 0;
}

int32_t wl_ime_is_active(void) { return active; }

void wl_ime_set_preedit(const uint8_t *text, int32_t len, int32_t cursor_begin, int32_t cursor_end) {
  if (!im || !p_wl_proxy_marshal_flags) return;
  (void)len;
  const char *s = text ? (const char *)text : "";
  p_wl_proxy_marshal_flags(im, 1, (const struct wl_interface *)0, 1, 0, s, cursor_begin, cursor_end);
}

void wl_ime_commit_string(const uint8_t *text, int32_t len) {
  (void)len;
  if (!im || !p_wl_proxy_marshal_flags) return;
  const char *s = text ? (const char *)text : "";
  p_wl_proxy_marshal_flags(im, 0, (const struct wl_interface *)0, 1, 0, s);
}

void wl_ime_delete_surrounding(int32_t before_bytes, int32_t after_bytes) {
  if (!im || !p_wl_proxy_marshal_flags) return;
  p_wl_proxy_marshal_flags(im, 2, (const struct wl_interface *)0, 1, 0, (uint32_t)before_bytes, (uint32_t)after_bytes);
}

void wl_ime_commit(void) {
  if (!im || !p_wl_proxy_marshal_flags) return;
  p_wl_proxy_marshal_flags(im, 3, (const struct wl_interface *)0, 1, 0, done_serial);
  if (p_wl_display_flush && display) p_wl_display_flush(display);
}

void wl_ime_forward_key(uint32_t keycode, uint32_t state) {
  if (!vk || !p_wl_proxy_marshal_flags) return;
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  uint32_t time_ms = (uint32_t)(ts.tv_sec * 1000 + ts.tv_nsec / 1000000);
  p_wl_proxy_marshal_flags(vk, 1, (const struct wl_interface *)0, 1, 0, time_ms, keycode, state);
  if (p_wl_display_flush && display) p_wl_display_flush(display);
}

#endif
