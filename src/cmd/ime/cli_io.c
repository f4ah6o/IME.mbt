#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <direct.h>
#define IME_MKDIR(p) _mkdir(p)
#else
#include <sys/stat.h>
#include <sys/types.h>
#define IME_MKDIR(p) mkdir(p, 0755)
#endif

static uint8_t *g_read_buf = NULL;
static int32_t g_read_len = 0;

int32_t ime_cli_mkdir_p(const uint8_t *path_bytes) {
  if (path_bytes == NULL) return 0;
  char tmp[1024];
  size_t len = strlen((const char *)path_bytes);
  if (len == 0 || len >= sizeof(tmp)) return 0;
  memcpy(tmp, path_bytes, len + 1);
  for (size_t i = 1; i < len; ++i) {
    if (tmp[i] == '/' || tmp[i] == '\\') {
      char saved = tmp[i];
      tmp[i] = '\0';
      if (IME_MKDIR(tmp) != 0 && errno != EEXIST) {
        tmp[i] = saved;
        return 0;
      }
      tmp[i] = saved;
    }
  }
  if (IME_MKDIR(tmp) != 0 && errno != EEXIST) {
    return 0;
  }
  return 1;
}

int32_t ime_cli_write_file(const uint8_t *path_bytes, const uint8_t *data, int32_t data_len) {
  if (path_bytes == NULL || (data == NULL && data_len > 0) || data_len < 0) return 0;
  FILE *fp = fopen((const char *)path_bytes, "wb");
  if (fp == NULL) return 0;
  size_t written = data_len > 0 ? fwrite(data, 1, (size_t)data_len, fp) : 0;
  int ok = (written == (size_t)data_len) && (fclose(fp) == 0);
  return ok ? 1 : 0;
}

int32_t ime_cli_read_file_load(const uint8_t *path_bytes) {
  if (g_read_buf != NULL) {
    free(g_read_buf);
    g_read_buf = NULL;
    g_read_len = 0;
  }
  if (path_bytes == NULL) return -1;
  FILE *fp = fopen((const char *)path_bytes, "rb");
  if (fp == NULL) return -1;
  if (fseek(fp, 0, SEEK_END) != 0) {
    fclose(fp);
    return -1;
  }
  long sz = ftell(fp);
  if (sz < 0 || sz > 16 * 1024 * 1024) {
    fclose(fp);
    return -1;
  }
  rewind(fp);
  g_read_buf = (uint8_t *)malloc((size_t)sz + 1);
  if (g_read_buf == NULL) {
    fclose(fp);
    return -1;
  }
  size_t n = sz > 0 ? fread(g_read_buf, 1, (size_t)sz, fp) : 0;
  int io_err = ferror(fp);
  fclose(fp);
  if (io_err || n != (size_t)sz) {
    free(g_read_buf);
    g_read_buf = NULL;
    g_read_len = 0;
    return -1;
  }
  g_read_buf[n] = 0;
  g_read_len = (int32_t)n;
  return g_read_len;
}

int32_t ime_cli_read_file_byte(int32_t index) {
  if (g_read_buf == NULL || index < 0 || index >= g_read_len) return -1;
  return (int32_t)g_read_buf[index];
}

void ime_cli_exit(int32_t code) {
  exit(code);
}
