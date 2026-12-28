// Covers the wait between the live session's first frame and the installer
// window: the word and the ring of the boot splash. live-calamares.sh
// starts it as soon as Xwayland answers. It leaves when the installer
// window is there, and after LIMIT seconds in any case, so it can never
// hide an error. It takes no focus: the window bypasses openbox.
//   live-splash [BACKGROUND [FOREGROUND]]   colors as #rrggbb
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/cursorfont.h>
#include <cairo-xlib.h>
#include <math.h>
#include <poll.h>
#include <stdbool.h>
#include <stdlib.h>
#include <strings.h>
#include <time.h>

#define LIMIT 90.0
#define FRAME_MS 33
#define DOTS 12

static Display *dpy;
static Window root, win;
static int width, height;
static unsigned background = 0x141218, foreground = 0xD0BCFF;

static double now(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec + t.tv_nsec / 1e9;
}

static unsigned color(const char *text, unsigned fallback)
{
    char *end;
    if (*text == '#')
        text++;
    unsigned long value = strtoul(text, &end, 16);
    return end == text + 6 && !*end ? (unsigned)value : fallback;
}

static void ink(cairo_t *cr, unsigned rgb, double alpha)
{
    cairo_set_source_rgba(cr, (rgb >> 16 & 255) / 255.0, (rgb >> 8 & 255) / 255.0,
                          (rgb & 255) / 255.0, alpha);
}

// Windows come and go while the tree is read.
static int ignore_error(Display *d, XErrorEvent *e)
{
    (void)d;
    (void)e;
    return 0;
}

static bool installer_below(Window parent, int depth)
{
    Window r, p, *children = NULL;
    unsigned count = 0;
    bool found = false;
    if (!XQueryTree(dpy, parent, &r, &p, &children, &count))
        return false;
    for (unsigned i = 0; i < count && !found; i++) {
        XWindowAttributes at;
        XClassHint name = {NULL, NULL};
        if (children[i] == win || !XGetWindowAttributes(dpy, children[i], &at))
            continue;
        // Qt keeps tiny helper windows of the same class.
        if (at.map_state == IsViewable && at.width > 300 && at.height > 200
            && XGetClassHint(dpy, children[i], &name)) {
            found = name.res_class && !strcasecmp(name.res_class, "calamares");
            XFree(name.res_name);
            XFree(name.res_class);
        }
        if (!found && depth > 0)
            found = installer_below(children[i], depth - 1);
    }
    if (children)
        XFree(children);
    return found;
}

// Same proportions as install/system/plymouth/modern/modern.script.
static void draw(cairo_surface_t *surface, double phase)
{
    double size = fmin(160.0, width / 9.0), scale = size / 160.0;
    double radius = 42 * scale, gap = 56 * scale;
    cairo_text_extents_t ext;
    cairo_t *cr = cairo_create(surface);

    cairo_push_group(cr);
    ink(cr, background, 1);
    cairo_paint(cr);
    cairo_select_font_face(cr, "Noto Sans", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_NORMAL);
    cairo_set_font_size(cr, size);
    cairo_text_extents(cr, "ModernOS", &ext);
    double top = (height - (ext.height + gap + radius * 2)) / 2;
    ink(cr, foreground, 1);
    cairo_move_to(cr, (width - ext.width) / 2 - ext.x_bearing, top - ext.y_bearing);
    cairo_show_text(cr, "ModernOS");
    for (int i = 0; i < DOTS; i++) {
        double angle = phase + i * 2 * M_PI / DOTS;
        ink(cr, foreground, 0.2 + 0.8 * i / (DOTS - 1));
        cairo_arc(cr, width / 2.0 + cos(angle) * radius,
                  top + ext.height + gap + radius + sin(angle) * radius,
                  5.5 * scale, 0, 2 * M_PI);
        cairo_fill(cr);
    }
    cairo_pop_group_to_source(cr);
    cairo_paint(cr);
    cairo_destroy(cr);
    cairo_surface_flush(surface);
}

int main(int argc, char **argv)
{
    XSetWindowAttributes set = {0};
    XWindowAttributes at;
    if (argc > 1)
        background = color(argv[1], background);
    if (argc > 2)
        foreground = color(argv[2], foreground);
    dpy = XOpenDisplay(NULL);
    if (!dpy)
        return 1;
    XSetErrorHandler(ignore_error);
    root = DefaultRootWindow(dpy);
    XGetWindowAttributes(dpy, root, &at);
    width = at.width;
    height = at.height;
    // Whatever shows between two windows is this color and not black.
    XSetWindowBackground(dpy, root, background);
    XClearWindow(dpy, root);
    XSelectInput(dpy, root, StructureNotifyMask | SubstructureNotifyMask);

    set.override_redirect = True;
    set.background_pixel = background;
    set.cursor = XCreateFontCursor(dpy, XC_left_ptr);
    win = XCreateWindow(dpy, root, 0, 0, width, height, 0, CopyFromParent, InputOutput,
                        CopyFromParent, CWOverrideRedirect | CWBackPixel | CWCursor, &set);
    XStoreName(dpy, win, "live-splash");
    XMapRaised(dpy, win);
    cairo_surface_t *surface = cairo_xlib_surface_create(dpy, win, at.visual, width, height);

    double start = now(), looked = start;
    while (now() - start < LIMIT) {
        struct pollfd ready = {ConnectionNumber(dpy), POLLIN, 0};
        while (XPending(dpy)) {
            XEvent ev;
            XNextEvent(dpy, &ev);
            // Xwayland starts small; cage gives it the screen later.
            if (ev.type == ConfigureNotify && ev.xconfigure.window == root) {
                width = ev.xconfigure.width;
                height = ev.xconfigure.height;
                XResizeWindow(dpy, win, width, height);
                cairo_xlib_surface_set_size(surface, width, height);
            } else if (ev.type == MapNotify && ev.xmap.window != win) {
                XRaiseWindow(dpy, win);
            }
        }
        draw(surface, (now() - start) * 2.7);
        XFlush(dpy);
        if (now() - looked > 0.1) {
            looked = now();
            if (installer_below(root, 2))
                break;
        }
        poll(&ready, 1, FRAME_MS);
    }
    cairo_surface_destroy(surface);
    XCloseDisplay(dpy);
    return 0;
}
