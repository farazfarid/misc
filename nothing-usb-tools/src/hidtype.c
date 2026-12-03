// hidtype: tippt Text oder Tastenkuerzel ueber /dev/hidg0 (USB-HID-Tastatur).
//   hidtype text "Hallo Welt"     -> tippt den Text (US-Layout-Codes, Umlaute siehe unten)
//   hidtype key cmd+space         -> Kuerzel: Modifikatoren ctrl,shift,alt,cmd + eine Taste
//   hidtype media playpause|next|prev|volup|voldown|mute
// Der Mac nutzt sein eigenes Tastaturlayout. Wir senden Tastencodes fuer das deutsche
// Layout (QWERTZ), damit "z", "y" und Sonderzeichen richtig ankommen.
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <unistd.h>

static int fd;

static void sendkbd(unsigned char mod, unsigned char key) {
  unsigned char r[9] = {1, mod, 0, key, 0, 0, 0, 0, 0};
  write(fd, r, 9);
  usleep(8000);
  memset(r + 1, 0, 8);
  write(fd, r, 9);
  usleep(8000);
}

static void sendmedia(unsigned short usage) {
  unsigned char r[3] = {2, usage & 0xff, usage >> 8};
  write(fd, r, 3);
  usleep(20000);
  r[1] = r[2] = 0;
  write(fd, r, 3);
}

#define SH 0x02
#define ALT 0x40 // rechte Alt-Taste = Option/AltGr

// Deutsches Layout (Mac): Zeichen -> (Modifikator, Tastencode)
static int lookup(const char *s, int *len, unsigned char *mod, unsigned char *key) {
  unsigned char c = (unsigned char)s[0];
  *len = 1; *mod = 0;
  if (c >= 'a' && c <= 'z') {
    *key = c == 'y' ? 0x1d : c == 'z' ? 0x1c : 0x04 + (c - 'a'); return 1;
  }
  if (c >= 'A' && c <= 'Z') {
    *mod = SH; *key = c == 'Y' ? 0x1d : c == 'Z' ? 0x1c : 0x04 + (c - 'A'); return 1;
  }
  if (c >= '1' && c <= '9') { *key = 0x1e + (c - '1'); return 1; }
  if (c == '0') { *key = 0x27; return 1; }
  if (c == 0xc3) { // UTF-8 Umlaute
    unsigned char d = (unsigned char)s[1]; *len = 2;
    switch (d) {
      case 0xa4: *key = 0x34; return 1;            // ae
      case 0xb6: *key = 0x33; return 1;            // oe
      case 0xbc: *key = 0x2f; return 1;            // ue
      case 0x84: *mod = SH; *key = 0x34; return 1; // Ae
      case 0x96: *mod = SH; *key = 0x33; return 1; // Oe
      case 0x9c: *mod = SH; *key = 0x2f; return 1; // Ue
      case 0x9f: *key = 0x2d; return 1;            // sz
    }
    return 0;
  }
  switch (c) {
    case ' ': *key = 0x2c; return 1;
    case '\n': *key = 0x28; return 1;
    case '\t': *key = 0x2b; return 1;
    case '.': *key = 0x37; return 1;
    case ',': *key = 0x36; return 1;
    case '-': *key = 0x38; return 1;
    case '_': *mod = SH; *key = 0x38; return 1;
    case ':': *mod = SH; *key = 0x37; return 1;
    case ';': *mod = SH; *key = 0x36; return 1;
    case '!': *mod = SH; *key = 0x1e; return 1;
    case '"': *mod = SH; *key = 0x1f; return 1;
    case '$': *mod = SH; *key = 0x21; return 1;
    case '%': *mod = SH; *key = 0x22; return 1;
    case '&': *mod = SH; *key = 0x23; return 1;
    case '/': *mod = SH; *key = 0x24; return 1;
    case '(': *mod = SH; *key = 0x25; return 1;
    case ')': *mod = SH; *key = 0x26; return 1;
    case '=': *mod = SH; *key = 0x27; return 1;
    case '?': *mod = SH; *key = 0x2d; return 1;
    case '+': *key = 0x30; return 1;
    case '*': *mod = SH; *key = 0x30; return 1;
    case '#': *key = 0x32; return 1;
    case '\'': *mod = SH; *key = 0x32; return 1;
    case '<': *key = 0x64; return 1;
    case '>': *mod = SH; *key = 0x64; return 1;
    case '@': *mod = ALT; *key = 0x0f; return 1; // Option+L
    case '[': *mod = ALT; *key = 0x22; return 1; // Option+5
    case ']': *mod = ALT; *key = 0x23; return 1; // Option+6
    case '{': *mod = ALT; *key = 0x25; return 1; // Option+8
    case '}': *mod = ALT; *key = 0x26; return 1; // Option+9
    case '|': *mod = ALT; *key = 0x24; return 1; // Option+7
    case '~': *mod = ALT; *key = 0x11; return 1; // Option+N (tote Taste)
  }
  return 0;
}

static unsigned char namedkey(const char *k) {
  struct { const char *n; unsigned char c; } t[] = {
    {"enter", 0x28}, {"return", 0x28}, {"esc", 0x29}, {"escape", 0x29},
    {"backspace", 0x2a}, {"delete", 0x2a}, {"tab", 0x2b}, {"space", 0x2c},
    {"right", 0x4f}, {"left", 0x50}, {"down", 0x51}, {"up", 0x52},
    {"f1", 0x3a}, {"f2", 0x3b}, {"f3", 0x3c}, {"f4", 0x3d}, {"f5", 0x3e}, {"f6", 0x3f},
    {"f7", 0x40}, {"f8", 0x41}, {"f9", 0x42}, {"f10", 0x43}, {"f11", 0x44}, {"f12", 0x45},
  };
  for (unsigned i = 0; i < sizeof t / sizeof t[0]; i++)
    if (!strcasecmp(k, t[i].n)) return t[i].c;
  unsigned char m, c; int l;
  if (strlen(k) == 1 && lookup(k, &l, &m, &c)) return c;
  return 0;
}

int main(int argc, char **argv) {
  if (argc < 3) { fprintf(stderr, "usage: hidtype text|key|media ARG\n"); return 2; }
  fd = open("/dev/hidg0", O_WRONLY);
  if (fd < 0) { perror("/dev/hidg0"); return 1; }

  if (!strcmp(argv[1], "text")) {
    const char *s = argv[2];
    while (*s) {
      unsigned char m, k; int l;
      if (lookup(s, &l, &m, &k)) sendkbd(m, k);
      else fprintf(stderr, "skip 0x%02x\n", (unsigned char)*s);
      s += l;
    }
  } else if (!strcmp(argv[1], "key")) {
    char buf[64]; strncpy(buf, argv[2], 63); buf[63] = 0;
    unsigned char mod = 0, key = 0;
    for (char *p = strtok(buf, "+"); p; p = strtok(NULL, "+")) {
      if (!strcasecmp(p, "ctrl")) mod |= 0x01;
      else if (!strcasecmp(p, "shift")) mod |= 0x02;
      else if (!strcasecmp(p, "alt") || !strcasecmp(p, "opt")) mod |= 0x04;
      else if (!strcasecmp(p, "cmd")) mod |= 0x08;
      else key = namedkey(p);
    }
    sendkbd(mod, key);
  } else if (!strcmp(argv[1], "media")) {
    const char *m = argv[2];
    unsigned short u = !strcmp(m, "playpause") ? 0xcd : !strcmp(m, "next") ? 0xb5
                     : !strcmp(m, "prev") ? 0xb6 : !strcmp(m, "volup") ? 0xe9
                     : !strcmp(m, "voldown") ? 0xea : !strcmp(m, "mute") ? 0xe2 : 0;
    if (!u) { fprintf(stderr, "unknown media key\n"); return 2; }
    sendmedia(u);
  }
  close(fd);
  return 0;
}
