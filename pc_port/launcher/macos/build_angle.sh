#!/usr/bin/env bash
# ===========================================================================
#  Silent Hill Port - ANGLE for renderer = metal
#
#  Builds libEGL.dylib + libGLESv2.dylib (arm64, Metal backend only) from a
#  pinned ANGLE commit into pc_port/angle/, where CMake copies them beside the
#  game and make_app.sh bundles them into Contents/Frameworks.
#
#  Built rather than borrowed: Chromium (and so Electron) links ANGLE
#  statically on macOS, so no current Electron app ships these dylibs.
#  CI caches pc_port/angle/ keyed on this file: change the pin or the args
#  here and the next run rebuilds.
#
#  Usage (from anywhere):
#    launcher/macos/build_angle.sh
#  ANGLE_WORK_DIR moves the checkout (~12 GB, default pc_port/build/angle-src).
#  Requires Xcode, not only the Command Line Tools: ANGLE precompiles its
#  Metal shaders with the Metal Toolchain, downloaded here when missing.
# ===========================================================================
set -euo pipefail

ANGLE_REV=9addc2983b90152f628cfdaea194983b46b254bd
GN_ARGS='is_debug=false is_component_build=false angle_enable_metal=true angle_enable_gl=false angle_enable_vulkan=false angle_enable_swiftshader=false angle_enable_null=false angle_build_tests=false target_os="mac" target_cpu="arm64" mac_deployment_target="13.0" symbol_level=0'

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PC_PORT="$(cd "$HERE/../.." && pwd)"
WORK="${ANGLE_WORK_DIR:-$PC_PORT/build/angle-src}"
OUT="$PC_PORT/angle"

[ "$(uname -s)" = "Darwin" ] || { echo "ERROR: macOS only." >&2; exit 1; }
xcrun --find metal >/dev/null 2>&1 || {
    echo "ERROR: no Xcode selected. Install Xcode, then: export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer" >&2
    exit 1
}
xcrun metal --version >/dev/null 2>&1 || xcodebuild -downloadComponent MetalToolchain

mkdir -p "$WORK/angle"
[ -d "$WORK/depot_tools" ] ||
    git clone --depth 1 https://chromium.googlesource.com/chromium/tools/depot_tools.git "$WORK/depot_tools"
export PATH="$WORK/depot_tools:$PATH"

cd "$WORK/angle"
cat > .gclient <<EOF
solutions = [{
  "name": ".",
  "url": "https://chromium.googlesource.com/angle/angle.git@$ANGLE_REV",
  "deps_file": "DEPS",
  "managed": False,
  "custom_vars": {},
}]
EOF
gclient sync --no-history --shallow
gn gen out/MacMetal --args="$GN_ARGS"
autoninja -C out/MacMetal libEGL libGLESv2

for lib in libEGL.dylib libGLESv2.dylib; do
    [ "$(lipo -archs "out/MacMetal/$lib")" = "arm64" ] || { echo "ERROR: $lib is not arm64." >&2; exit 1; }
done
grep -qa EGL_ANGLE_platform_angle_metal out/MacMetal/libGLESv2.dylib ||
    { echo "ERROR: libGLESv2.dylib was built without the Metal backend." >&2; exit 1; }
mkdir -p "$OUT"
cp -L out/MacMetal/libEGL.dylib out/MacMetal/libGLESv2.dylib "$OUT/"
echo "Built: $OUT/libEGL.dylib + libGLESv2.dylib (ANGLE ${ANGLE_REV:0:12}, Metal)"
