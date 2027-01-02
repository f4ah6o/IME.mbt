/*
 * Deterministic JSONL worker used by tests/c_abi/test_c_abi.c to exercise the
 * native host's warm subprocess worker path without any scripting runtime.
 *
 * Protocol: one request per line on stdin,
 *   {"tag":"<string>","payload":"<string>"}
 * and one reply line per request on stdout:
 *   {"result":"worker:<tag>:<payload>|pid=<pid>"}   (default mode)
 *   plain:<tag>:<payload>|pid=<pid>                  (argv[1] == "plain")
 * The pid lets the test prove the process is reused across queries. With
 * argv[1] == "exit" the worker exits immediately (used to test worker death).
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#include <process.h>
#include <windows.h>
#else
#include <unistd.h>
#endif

typedef struct {
  char *data;
  size_t len;
  size_t cap;
} sbuf_t;

static int sb_put(sbuf_t *b, char c) {
  if (b->len + 2 > b->cap) {
    size_t ncap = b->cap ? b->cap * 2 : 64;
    char *grown = (char *)realloc(b->data, ncap);
    if (!grown) return 0;
    b->data = grown;
    b->cap = ncap;
  }
  b->data[b->len++] = c;
  b->data[b->len] = '\0';
  return 1;
}

static int sb_puts(sbuf_t *b, const char *text) {
  while (*text) {
    if (!sb_put(b, *text++)) return 0;
  }
  return 1;
}

static int sb_put_utf8(sbuf_t *b, unsigned int cp) {
  if (cp < 0x80u) return sb_put(b, (char)cp);
  if (cp < 0x800u) {
    return sb_put(b, (char)(0xC0u | (cp >> 6))) && sb_put(b, (char)(0x80u | (cp & 0x3Fu)));
  }
  if (cp < 0x10000u) {
    return sb_put(b, (char)(0xE0u | (cp >> 12))) &&
           sb_put(b, (char)(0x80u | ((cp >> 6) & 0x3Fu))) &&
           sb_put(b, (char)(0x80u | (cp & 0x3Fu)));
  }
  return sb_put(b, (char)(0xF0u | (cp >> 18))) &&
         sb_put(b, (char)(0x80u | ((cp >> 12) & 0x3Fu))) &&
         sb_put(b, (char)(0x80u | ((cp >> 6) & 0x3Fu))) &&
         sb_put(b, (char)(0x80u | (cp & 0x3Fu)));
}

static char *dup_text(const char *text) {
  size_t n = strlen(text);
  char *out = (char *)malloc(n + 1);
  if (out) memcpy(out, text, n + 1);
  return out;
}

static int hex4(const char *p, unsigned int *out) {
  unsigned int v = 0;
  for (int i = 0; i < 4; i++) {
    char c = p[i];
    int d;
    if (c >= '0' && c <= '9') d = c - '0';
    else if (c >= 'a' && c <= 'f') d = c - 'a' + 10;
    else if (c >= 'A' && c <= 'F') d = c - 'A' + 10;
    else return 0;
    v = (v << 4) | (unsigned int)d;
  }
  *out = v;
  return 1;
}

/* Decode the JSON string whose opening quote is at *pp (the character after
 * the quote has already been located by find_field). */
static char *decode_string(const char *p) {
  sbuf_t b;
  memset(&b, 0, sizeof(b));
  if (!sb_put(&b, '\0')) return NULL;
  b.len = 0;
  while (*p && *p != '"') {
    unsigned char c = (unsigned char)*p++;
    if (c != '\\') {
      if (!sb_put(&b, (char)c)) goto fail;
      continue;
    }
    char esc = *p++;
    if (!esc) goto fail;
    switch (esc) {
      case '"': if (!sb_put(&b, '"')) goto fail; break;
      case '\\': if (!sb_put(&b, '\\')) goto fail; break;
      case '/': if (!sb_put(&b, '/')) goto fail; break;
      case 'b': if (!sb_put(&b, '\b')) goto fail; break;
      case 'f': if (!sb_put(&b, '\f')) goto fail; break;
      case 'n': if (!sb_put(&b, '\n')) goto fail; break;
      case 'r': if (!sb_put(&b, '\r')) goto fail; break;
      case 't': if (!sb_put(&b, '\t')) goto fail; break;
      case 'u': {
        unsigned int cp = 0;
        if (!hex4(p, &cp)) goto fail;
        p += 4;
        if (cp >= 0xD800u && cp <= 0xDBFFu && p[0] == '\\' && p[1] == 'u') {
          unsigned int low = 0;
          if (hex4(p + 2, &low) && low >= 0xDC00u && low <= 0xDFFFu) {
            cp = 0x10000u + ((cp - 0xD800u) << 10) + (low - 0xDC00u);
            p += 6;
          }
        }
        if (!sb_put_utf8(&b, cp)) goto fail;
        break;
      }
      default:
        if (!sb_put(&b, esc)) goto fail;
        break;
    }
  }
  return b.data;
fail:
  free(b.data);
  return NULL;
}

static const char *find_field(const char *line, const char *name) {
  char pat[64];
  size_t nlen = strlen(name);
  if (nlen + 4 > sizeof(pat)) return NULL;
  pat[0] = '"';
  memcpy(pat + 1, name, nlen);
  pat[nlen + 1] = '"';
  pat[nlen + 2] = ':';
  pat[nlen + 3] = '"';
  pat[nlen + 4] = '\0';
  const char *p = strstr(line, pat);
  if (!p) return NULL;
  return p + strlen(pat);
}

static void print_json_escaped(const char *text) {
  for (const unsigned char *p = (const unsigned char *)text; *p; p++) {
    switch (*p) {
      case '"': fputs("\\\"", stdout); break;
      case '\\': fputs("\\\\", stdout); break;
      case '\b': fputs("\\b", stdout); break;
      case '\f': fputs("\\f", stdout); break;
      case '\n': fputs("\\n", stdout); break;
      case '\r': fputs("\\r", stdout); break;
      case '\t': fputs("\\t", stdout); break;
      default:
        if (*p < 0x20u) {
          printf("\\u%04x", (unsigned int)*p);
        } else {
          putchar((int)*p);
        }
        break;
    }
  }
}

int main(int argc, char **argv) {
  int plain = (argc > 1 && strcmp(argv[1], "plain") == 0);
  int error_mode = (argc > 1 && strcmp(argv[1], "error") == 0);
  int hang = (argc > 1 && strcmp(argv[1], "hang") == 0);
  if (argc > 1 && strcmp(argv[1], "exit") == 0) return 0;
#ifdef _WIN32
  _setmode(_fileno(stdin), _O_BINARY);
  _setmode(_fileno(stdout), _O_BINARY);
#endif
  const size_t cap = 1u << 20;
  char *line = (char *)malloc(cap);
  if (!line) return 2;
  char pidbuf[32];
#ifdef _WIN32
  snprintf(pidbuf, sizeof pidbuf, "%ld", (long)_getpid());
#else
  snprintf(pidbuf, sizeof pidbuf, "%ld", (long)getpid());
#endif
  while (fgets(line, (int)cap, stdin)) {
    const char *tagp = find_field(line, "tag");
    const char *payp = find_field(line, "payload");
    char *tag = tagp ? decode_string(tagp) : NULL;
    char *payload = payp ? decode_string(payp) : NULL;
    if (!tag) tag = dup_text("");
    if (!payload) payload = dup_text("");
    if (!tag || !payload) {
      free(tag);
      free(payload);
      break;
    }
    if (hang) {
      /* Simulate a stalled model: read the request but never respond. The
       * host's worker timeout must bound the wait and kill this process. */
#ifdef _WIN32
      Sleep(60000);
#else
      sleep(60);
#endif
      free(tag);
      free(payload);
      break;
    }
    if (error_mode) {
      fputs("{\"error\":\"synthetic failure\"}\n", stdout);
      fflush(stdout);
      free(tag);
      free(payload);
      continue;
    }
    if (plain) {
      printf("plain:%s:%s|pid=%s\n", tag, payload, pidbuf);
    } else {
      sbuf_t res;
      memset(&res, 0, sizeof(res));
      if (!sb_puts(&res, "worker:") || !sb_puts(&res, tag) || !sb_puts(&res, ":") ||
          !sb_puts(&res, payload) || !sb_puts(&res, "|pid=") || !sb_puts(&res, pidbuf)) {
        free(res.data);
        free(tag);
        free(payload);
        break;
      }
      fputs("{\"result\":\"", stdout);
      print_json_escaped(res.data);
      fputs("\"}\n", stdout);
      free(res.data);
    }
    fflush(stdout);
    free(tag);
    free(payload);
    if (strchr(line, '\n') == NULL && feof(stdin)) break;
  }
  free(line);
  return 0;
}
