#!/usr/bin/env bash
# Runs the integration tests on the Linux dev target without opening a window
# on the desktop: the app draws on a virtual X display (Xvfb) instead.
#
#   tool/test_headless.sh                                        # all of them
#   tool/test_headless.sh integration_test/screenshots_test.dart # one file
#   tool/test_headless.sh integration_test/screenshots_test.dart \
#     --plain-name "library screens in dark and light"           # one walk
#
# Arguments go to `flutter test`. Paths are from the root of the repo.
set -euo pipefail

if ! command -v xvfb-run >/dev/null; then
  echo "test_headless: xvfb-run is missing, so the tests cannot run headless." >&2
  echo "Install it with: pkg install standard xorg-server-xvfb" >&2
  exit 1
fi

cd "$(dirname "${BASH_SOURCE[0]}")/.."

# The whole folder, unless the arguments name a file or folder in it.
targets=(integration_test)
for arg in "$@"; do
  case "$arg" in
    integration_test | integration_test/* | ./integration_test*) targets=() ;;
  esac
done

# Without WAYLAND_DISPLAY GTK still tries the default Wayland socket, so
# GDK_BACKEND has to name X11 too.
exec env -u WAYLAND_DISPLAY GDK_BACKEND=x11 \
  xvfb-run -a -s "-screen 0 1920x1080x24" \
  flutter test "${targets[@]}" -d linux "$@"
