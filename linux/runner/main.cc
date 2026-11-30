#include <cstdlib>
#include <unistd.h>

#include "my_application.h"

namespace {

// Under WSLg, GTK3's Wayland backend can lose connection to Weston when
// GtkFileChooserNative closes. Prefer XWayland when running in WSLg unless
// the user explicitly specified GDK_BACKEND.
void configure_wslg_display_backend() {
  if (std::getenv("GDK_BACKEND") != nullptr) {
    return;
  }
  const char* display = std::getenv("DISPLAY");
  if (display == nullptr || display[0] == '\0') {
    return;
  }
  const bool in_wslg = (std::getenv("WSL_DISTRO_NAME") != nullptr) ||
                       (std::getenv("WSL_INTEROP") != nullptr) ||
                       (access("/mnt/wslg", F_OK) == 0);
  if (in_wslg) {
    setenv("GDK_BACKEND", "x11", 0);
  }
}

}  // namespace

int main(int argc, char** argv) {
  configure_wslg_display_backend();
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
