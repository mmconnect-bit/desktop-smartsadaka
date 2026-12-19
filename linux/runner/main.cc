#include "my_application.h"

int main(int argc, char** argv) {
  // GTK 3 on Wayland reads the GNOME "xsettings antialiasing" setting, which
  // newer GNOME no longer has, and aborts at start. Prefer X11 (XWayland),
  // falling back to Wayland; an explicit GDK_BACKEND is left alone.
  g_setenv("GDK_BACKEND", "x11,wayland", FALSE);

  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
