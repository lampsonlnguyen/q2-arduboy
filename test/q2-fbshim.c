/* Test-only framebuffer shim. Loaded into the actual Q2 MIPS executable
 * under qemu-user; never included in the card package. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <linux/fb.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

static int fb = -1;
static unsigned yoffset;
enum { W = 320, H = 375, STRIDE = W * 4, SIZE = STRIDE * H * 2 };

int open(const char *path, int flags, ...)
{
    int (*real_open)(const char *, int, ...) = dlsym(RTLD_NEXT, "open");
    if (!real_open) return -1;
    if (!strcmp(path, "/dev/fb0")) {
        const char *p = getenv("Q2_TEST_FB");
        if (!p) return -1;
        fb = real_open(p, O_RDWR | O_CREAT | O_TRUNC, 0600);
        if (fb >= 0 && ftruncate(fb, SIZE)) {
            close(fb); fb = -1;
        }
        return fb;
    }
    if (flags & O_CREAT) {
        va_list args;
        va_start(args, flags);
        int mode = va_arg(args, int);
        va_end(args);
        return real_open(path, flags, mode);
    }
    return real_open(path, flags);
}

int ioctl(int fd, unsigned long request, ...)
{
    va_list args;
    va_start(args, request);
    void *arg = va_arg(args, void *);
    va_end(args);
    if (fd != fb || fd < 0) {
        int (*real_ioctl)(int, unsigned long, ...) = dlsym(RTLD_NEXT, "ioctl");
        return real_ioctl ? real_ioctl(fd, request, arg) : -1;
    }
    switch (request) {
    case FBIOGET_VSCREENINFO: {
        struct fb_var_screeninfo *v = arg;
        memset(v, 0, sizeof(*v));
        v->xres = v->xres_virtual = W;
        v->yres = H;
        v->yres_virtual = H * 2;
        v->yoffset = yoffset;
        v->bits_per_pixel = 32;
        v->red.offset = 16; v->red.length = 8;
        v->green.offset = 8; v->green.length = 8;
        v->blue.length = 8;
        return 0;
    }
    case FBIOGET_FSCREENINFO: {
        struct fb_fix_screeninfo *f = arg;
        memset(f, 0, sizeof(*f));
        f->line_length = STRIDE;
        f->smem_len = SIZE;
        return 0;
    }
    case FBIOPAN_DISPLAY: {
        struct fb_var_screeninfo *v = arg;
        if (v->yoffset != 0 && v->yoffset != H) return -1;
        yoffset = v->yoffset;
        return 0;
    }
    default: return -1;
    }
}
