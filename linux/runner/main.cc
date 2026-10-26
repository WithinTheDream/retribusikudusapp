#include "my_application.h"
#include <glib.h>

int main(int argc, char** argv) {
  // Fix for GNOME 40+ Wayland crash where GTK queries deprecated 'antialiasing' xsettings key
  g_setenv("GDK_BACKEND", "x11", FALSE);

  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
