/*
 * Native host helpers for the `ime` CLI: command execution, directory
 * creation, file copying, platform detection and a small raw-key reader for
 * the interactive TUI. All text crossing this boundary is UTF-8.
 */
#include <moonbit.h>

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#ifdef _WIN32
#include <direct.h>
#include <io.h>
#include <windows.h>
#include <conio.h>
#define CLI_SEP '\\'
#else
#include <unistd.h>
#include <sys/wait.h>
#include <termios.h>
#include <poll.h>
#define CLI_SEP '/'
#endif

static char *cli_dup_bytes(moonbit_bytes_t b) {
  int32_t n = Moonbit_array_length(b);
  char *s = (char *)malloc((size_t)n + 1);
  if (!s) return NULL;
  memcpy(s, b, (size_t)n);
  s[n] = 0;
  return s;
}

MOONBIT_FFI_EXPORT
int32_t cli_run_command(moonbit_bytes_t command) {
  char *cmd = cli_dup_bytes(command);
  if (!cmd) return 127;
  int raw = system(cmd);
  free(cmd);
#ifdef _WIN32
  return raw;
#else
  if (raw == -1) return 127;
  if (WIFEXITED(raw)) return WEXITSTATUS(raw);
  if (WIFSIGNALED(raw)) return 128 + WTERMSIG(raw);
  return 1;
#endif
}

MOONBIT_FFI_EXPORT
int32_t cli_run_command_in(moonbit_bytes_t dir, moonbit_bytes_t command) {
  char *d = cli_dup_bytes(dir);
  char *cmd = cli_dup_bytes(command);
  if (!d || !cmd) {
    free(d);
    free(cmd);
    return 127;
  }
  char old[4096];
  old[0] = 0;
#ifdef _WIN32
  if (!_getcwd(old, sizeof(old))) old[0] = 0;
  if (_chdir(d) != 0) {
    free(d);
    free(cmd);
    return 126;
  }
  int raw = system(cmd);
  if (old[0]) _chdir(old);
  free(d);
  free(cmd);
  return raw;
#else
  if (!getcwd(old, sizeof(old))) old[0] = 0;
  if (chdir(d) != 0) {
    free(d);
    free(cmd);
    return 126;
  }
  int raw = system(cmd);
  if (old[0]) {
    if (chdir(old) != 0) {
      /* best effort restore */
    }
  }
  free(d);
  free(cmd);
  if (raw == -1) return 127;
  if (WIFEXITED(raw)) return WEXITSTATUS(raw);
  if (WIFSIGNALED(raw)) return 128 + WTERMSIG(raw);
  return 1;
#endif
}

static int cli_mkdir_one(const char *path) {
#ifdef _WIN32
  return _mkdir(path);
#else
  return mkdir(path, 0755);
#endif
}

MOONBIT_FFI_EXPORT
int32_t cli_mkdir_p(moonbit_bytes_t path) {
  char *p = cli_dup_bytes(path);
  if (!p) return 1;
  size_t len = strlen(p);
  if (len == 0) {
    free(p);
    return 0;
  }
  char *buf = (char *)malloc(len + 1);
  if (!buf) {
    free(p);
    return 1;
  }
  memcpy(buf, p, len + 1);
  /* Skip a Windows drive prefix and leading separators. */
  size_t start = 0;
#ifdef _WIN32
  if (len >= 2 && buf[1] == ':') start = 2;
#endif
  for (size_t i = start + 1; i <= len; i++) {
    if (buf[i] == '/' || buf[i] == '\\' || buf[i] == 0) {
      char saved = buf[i];
      buf[i] = 0;
      if (buf[0] != 0) {
        if (cli_mkdir_one(buf) != 0 && errno != EEXIST) {
          /* keep going only for EEXIST; report other failures */
          if (errno != EEXIST) {
            free(buf);
            free(p);
            return 1;
          }
        }
      }
      buf[i] = saved;
      if (saved == 0) break;
    }
  }
  free(buf);
  free(p);
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t cli_copy_file(moonbit_bytes_t src, moonbit_bytes_t dst) {
  char *s = cli_dup_bytes(src);
  char *d = cli_dup_bytes(dst);
  if (!s || !d) {
    free(s);
    free(d);
    return 1;
  }
  FILE *in = fopen(s, "rb");
  if (!in) {
    free(s);
    free(d);
    return 1;
  }
  FILE *out = fopen(d, "wb");
  if (!out) {
    fclose(in);
    free(s);
    free(d);
    return 1;
  }
  char buf[8192];
  size_t n;
  int rc = 0;
  while ((n = fread(buf, 1, sizeof(buf), in)) > 0) {
    if (fwrite(buf, 1, n, out) != n) {
      rc = 1;
      break;
    }
  }
  fclose(in);
  fclose(out);
  free(s);
  free(d);
  return rc;
}

MOONBIT_FFI_EXPORT
int32_t cli_chmod_exec(moonbit_bytes_t path) {
#ifdef _WIN32
  (void)path;
  return 0;
#else
  char *p = cli_dup_bytes(path);
  if (!p) return 1;
  int rc = chmod(p, 0755);
  free(p);
  return rc == 0 ? 0 : 1;
#endif
}

MOONBIT_FFI_EXPORT
int32_t cli_os(void) {
#ifdef _WIN32
  return 2;
#elif defined(__APPLE__)
  return 1;
#else
  return 0;
#endif
}

MOONBIT_FFI_EXPORT
int32_t cli_is_tty(void) {
#ifdef _WIN32
  return _isatty(_fileno(stdin)) ? 1 : 0;
#else
  return isatty(fileno(stdin)) ? 1 : 0;
#endif
}

/* ---- interactive TUI key reader --------------------------------------- */

#ifndef _WIN32
static struct termios cli_saved_termios;
static int cli_termios_active = 0;
#endif

MOONBIT_FFI_EXPORT
void cli_tui_begin(void) {
#ifndef _WIN32
  if (tcgetattr(fileno(stdin), &cli_saved_termios) == 0) {
    struct termios raw = cli_saved_termios;
    raw.c_lflag &= (tcflag_t) ~(ICANON | ECHO | ISIG | IEXTEN);
    raw.c_iflag &= (tcflag_t) ~(IXON | ICRNL | INLCR);
    raw.c_cc[VMIN] = 1;
    raw.c_cc[VTIME] = 0;
    if (tcsetattr(fileno(stdin), TCSANOW, &raw) == 0) cli_termios_active = 1;
  }
#endif
}

MOONBIT_FFI_EXPORT
void cli_tui_end(void) {
#ifndef _WIN32
  if (cli_termios_active) {
    tcsetattr(fileno(stdin), TCSANOW, &cli_saved_termios);
    cli_termios_active = 0;
  }
#endif
}

static int cli_read_byte(void) {
#ifdef _WIN32
  int c = _getch();
  return c;
#else
  unsigned char b;
  ssize_t n = read(fileno(stdin), &b, 1);
  if (n <= 0) return -1;
  return (int)b;
#endif
}

static int cli_read_utf8(int first) {
  if (first < 0) return first;
  if (first < 0x80) return first;
  int need = 0;
  int cp = 0;
  if ((first & 0xE0) == 0xC0) {
    need = 1;
    cp = first & 0x1F;
  } else if ((first & 0xF0) == 0xE0) {
    need = 2;
    cp = first & 0x0F;
  } else if ((first & 0xF8) == 0xF0) {
    need = 3;
    cp = first & 0x07;
  } else {
    return 0xFFFD;
  }
  for (int i = 0; i < need; i++) {
    int c = cli_read_byte();
    if (c < 0 || (c & 0xC0) != 0x80) return 0xFFFD;
    cp = (cp << 6) | (c & 0x3F);
  }
  if (cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) return 0xFFFD;
  return cp;
}

/* Negative values are control results; positive values are either Unicode
 * scalars or the CLI_KEY_* sentinels above 0x10FFFF. */
MOONBIT_FFI_EXPORT
int32_t cli_read_key(void) {
  int c = cli_read_byte();
  if (c < 0) return -1;
  if (c == 3) return -2; /* Ctrl-C */
  if (c == 4) return -1; /* Ctrl-D */
  if (c == 27) {
#ifdef _WIN32
    if (_kbhit()) {
      int c2 = _getch();
      if (c2 == '[' || c2 == 'O') {
        int c3 = _getch();
        switch (c3) {
          case 'A': return 10001;
          case 'B': return 10002;
          case 'C': return 10004;
          case 'D': return 10003;
          case 'H': return 10005;
          case 'F': return 10006;
          default: break;
        }
      }
    }
#else
    struct pollfd pfd;
    pfd.fd = fileno(stdin);
    pfd.events = POLLIN;
    if (poll(&pfd, 1, 25) > 0) {
      int c2 = cli_read_byte();
      if (c2 == '[' || c2 == 'O') {
        int c3 = cli_read_byte();
        switch (c3) {
          case 'A': return 10001;
          case 'B': return 10002;
          case 'C': return 10004;
          case 'D': return 10003;
          case 'H': return 10005;
          case 'F': return 10006;
          case '1':
          case '4':
          case '5':
          case '6':
          case '3': {
            int c4 = cli_read_byte();
            if (c4 == '~') {
              if (c3 == '1') return 10005;
              if (c3 == '4') return 10006;
              if (c3 == '5') return 10007;
              if (c3 == '6') return 10008;
              if (c3 == '3') return 10009;
            }
            break;
          }
          default: break;
        }
      }
    }
#endif
    return 10012; /* Escape */
  }
  if (c == 127 || c == 8) return 10010; /* Backspace */
  if (c == 13 || c == 10) return 10011; /* Enter */
  if (c == 9) return 10013; /* Tab */
  if (c == 0) return 0;
  return cli_read_utf8(c);
}
