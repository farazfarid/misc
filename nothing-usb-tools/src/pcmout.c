// pcmout: liest rohe PCM-Daten (S16_LE, 48 kHz, Stereo) von stdin und spielt sie auf einem
// ALSA-Geraet ab (Standard: das UAC2-Gadget, /dev/snd/pcmC1D0p). Ohne tinyalsa, nur ioctls.
//   pcmout [/dev/snd/pcmCxDyp]
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>
#include <sound/asound.h>

#define RATE 48000
#define CH 2
#define PERIOD 480 // 10 ms
#define PERIODS 4

static void mask_set(struct snd_pcm_hw_params *p, int n, unsigned bit) {
  struct snd_mask *m = &p->masks[n - SNDRV_PCM_HW_PARAM_FIRST_MASK];
  memset(m, 0, sizeof *m);
  m->bits[bit >> 5] |= 1u << (bit & 31);
}
static void int_set(struct snd_pcm_hw_params *p, int n, unsigned v) {
  struct snd_interval *i = &p->intervals[n - SNDRV_PCM_HW_PARAM_FIRST_INTERVAL];
  i->min = i->max = v; i->integer = 1;
}
static void init_params(struct snd_pcm_hw_params *p) {
  memset(p, 0, sizeof *p);
  for (int n = SNDRV_PCM_HW_PARAM_FIRST_MASK; n <= SNDRV_PCM_HW_PARAM_LAST_MASK; n++)
    memset(&p->masks[n - SNDRV_PCM_HW_PARAM_FIRST_MASK], 0xff, sizeof(struct snd_mask));
  for (int n = SNDRV_PCM_HW_PARAM_FIRST_INTERVAL; n <= SNDRV_PCM_HW_PARAM_LAST_INTERVAL; n++) {
    struct snd_interval *i = &p->intervals[n - SNDRV_PCM_HW_PARAM_FIRST_INTERVAL];
    i->min = 0; i->max = ~0u;
  }
  p->rmask = ~0u;
}

static int open_pcm(const char *dev) {
  int fd = open(dev, O_RDWR);
  if (fd < 0) { perror(dev); return -1; }
  struct snd_pcm_hw_params hp;
  init_params(&hp);
  mask_set(&hp, SNDRV_PCM_HW_PARAM_ACCESS, SNDRV_PCM_ACCESS_RW_INTERLEAVED);
  mask_set(&hp, SNDRV_PCM_HW_PARAM_FORMAT, SNDRV_PCM_FORMAT_S16_LE);
  mask_set(&hp, SNDRV_PCM_HW_PARAM_SUBFORMAT, SNDRV_PCM_SUBFORMAT_STD);
  int_set(&hp, SNDRV_PCM_HW_PARAM_CHANNELS, CH);
  int_set(&hp, SNDRV_PCM_HW_PARAM_RATE, RATE);
  int_set(&hp, SNDRV_PCM_HW_PARAM_PERIOD_SIZE, PERIOD);
  int_set(&hp, SNDRV_PCM_HW_PARAM_PERIODS, PERIODS);
  if (ioctl(fd, SNDRV_PCM_IOCTL_HW_PARAMS, &hp)) { perror("HW_PARAMS"); close(fd); return -1; }
  struct snd_pcm_sw_params sp;
  memset(&sp, 0, sizeof sp);
  sp.tstamp_mode = SNDRV_PCM_TSTAMP_NONE;
  sp.period_step = 1;
  sp.avail_min = PERIOD;
  sp.start_threshold = PERIOD * 2;
  sp.stop_threshold = PERIOD * PERIODS;
  sp.boundary = PERIOD * PERIODS;
  while (sp.boundary * 2 <= 0x7fffffffu - PERIOD * PERIODS) sp.boundary *= 2;
  if (ioctl(fd, SNDRV_PCM_IOCTL_SW_PARAMS, &sp)) { perror("SW_PARAMS"); close(fd); return -1; }
  if (ioctl(fd, SNDRV_PCM_IOCTL_PREPARE)) { perror("PREPARE"); close(fd); return -1; }
  return fd;
}

int main(int argc, char **argv) {
  const char *dev = argc > 1 ? argv[1] : "/dev/snd/pcmC1D0p";
  int fd = open_pcm(dev);
  if (fd < 0) return 1;
  static short buf[PERIOD * CH];
  const size_t want = sizeof buf;
  for (;;) {
    size_t got = 0;
    while (got < want) {
      ssize_t n = read(0, (char *)buf + got, want - got);
      if (n <= 0) { close(fd); return 0; }
      got += n;
    }
    struct snd_xferi x = { .buf = buf, .frames = PERIOD };
    while (ioctl(fd, SNDRV_PCM_IOCTL_WRITEI_FRAMES, &x)) {
      if (errno == EPIPE || errno == ESTRPIPE || errno == EBADFD) {
        // Unterlauf (Mac hoert gerade nicht zu): neu vorbereiten, Daten verwerfen
        ioctl(fd, SNDRV_PCM_IOCTL_PREPARE);
        break;
      }
      if (errno == EINTR) continue;
      perror("WRITEI"); usleep(10000); break;
    }
  }
}
