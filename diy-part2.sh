#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# WIFI6-SX-7981R120C diy part 2 - runs AFTER .config is generated (make defconfig)
# Handles the common build-time quirks of immortalwrt-mt798x-6.6.
# ---------------------------------------------------------------------------
set -uo pipefail

OPENWRT="${OPENWRT:-$GITHUB_WORKSPACE/openwrt}"
echo "=== [diy-part2] ==="

# 1) Rust: disable download-ci-llvm (avoids fetch failure / huge download)
if [ -f "$OPENWRT/feeds/packages/lang/rust/Makefile" ]; then
    sed -i 's/ci-llvm=true/ci-llvm=false/g' "$OPENWRT/feeds/packages/lang/rust/Makefile"
    echo "  -> rust ci-llvm disabled"
fi

# 2) Build date in firmware filename (nice to have, harmless)
if [ -f "$OPENWRT/include/image.mk" ]; then
    if ! grep -q '^BUILD_DATE' "$OPENWRT/include/image.mk"; then
        sed -i -e '/^IMG_PREFIX:=/i BUILD_DATE := $(shell date +%Y%m%d)' \
               -e '/^IMG_PREFIX:=/ s/\($(SUBTARGET)\)/\1-$(BUILD_DATE)/' \
               "$OPENWRT/include/image.mk"
        echo "  -> build date prefix added"
    fi
fi

# 3) Force our device profile on top of defconfig output
if [ -f "$OPENWRT/.config" ]; then
    sed -i \
        -e 's/^# CONFIG_TARGET_mediatek_filogic_DEVICE_wifi6-sx-7981r120c is not set/CONFIG_TARGET_mediatek_filogic_DEVICE_wifi6-sx-7981r120c=y/' \
        -e 's/^CONFIG_TARGET_mediatek_filogic_DEVICE_wifi6-sx-7981r120c=y/CONFIG_TARGET_mediatek_filogic_DEVICE_wifi6-sx-7981r120c=y/' \
        "$OPENWRT/.config"
    echo "  -> device profile re-asserted"
fi

echo "=== [diy-part2] done ==="

# 4) Ensure ccache is OFF (GitHub runner ccache + gcc wrapper breaks m4/cpio configure)
if [ -f "$OPENWRT/.config" ]; then
    sed -i 's/^CONFIG_CCACHE=y/# CONFIG_CCACHE is not set/' "$OPENWRT/.config"
    grep -q '^# CONFIG_CCACHE is not set' "$OPENWRT/.config" || \
        echo '# CONFIG_CCACHE is not set' >> "$OPENWRT/.config"
    echo "  -> ccache disabled"
fi
