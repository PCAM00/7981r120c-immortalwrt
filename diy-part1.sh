#!/usr/bin/env bash
set -euo pipefail

OPENWRT="${OPENWRT:-$GITHUB_WORKSPACE/openwrt}"
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DTS_SRC="$SRC_DIR/files/dts/mt7981b-wifi6-sx-7981r120c.dts"
DEVICE_ID="wifi6-sx-7981r120c"
COMPAT="sx,wifi6-sx-7981r120c"

echo "=== [diy-part1] WIFI6-SX-7981R120C device integration ==="

for repo in luci-theme-aurora luci-app-aurora-config luci-app-bandix openwrt-bandix; do
  if [ -d "$OPENWRT/package/$repo" ]; then
    echo "  -> $repo already exists, skipping clone"
  else
    case "$repo" in
      luci-theme-aurora)      url="https://github.com/eamonxg/luci-theme-aurora" ;;
      luci-app-aurora-config) url="https://github.com/eamonxg/luci-app-aurora-config" ;;
      luci-app-bandix)        url="https://github.com/timsaya/luci-app-bandix" ;;
      openwrt-bandix)         url="https://github.com/timsaya/openwrt-bandix" ;;
    esac
    git clone --depth=1 "$url" "$OPENWRT/package/$repo" || echo "  !! clone failed: $repo"
  fi
done
echo "  -> aurora / bandix packages cloned"

BANDIX_MK="$OPENWRT/package/openwrt-bandix/openwrt-bandix/Makefile"
if [ -f "$BANDIX_MK" ] && grep -q 'zoneinfo-all' "$BANDIX_MK"; then
  sed -i 's/zoneinfo-all/zoneinfo-asia/g' "$BANDIX_MK"
  echo "  -> bandix Makefile: zoneinfo-all -> zoneinfo-asia"
fi

DTS_DIR="$OPENWRT/target/linux/mediatek/dts"
DTS_DST="$DTS_DIR/mt7981b-wifi6-sx-7981r120c.dts"
install -D -m 0644 "$DTS_SRC" "$DTS_DST"
echo "  -> installed $DTS_DST"

FILOGIC_MK="$OPENWRT/target/linux/mediatek/image/filogic.mk"
if grep -q "^define Device/${DEVICE_ID}$" "$FILOGIC_MK"; then
    echo "  -> Device/${DEVICE_ID} already present"
else
    cat >> "$FILOGIC_MK" <<'MK'

define Device/wifi6-sx-7981r120c
  DEVICE_VENDOR := WIFI6-SX
  DEVICE_MODEL := 7981R120C
  DEVICE_DTS := mt7981b-wifi6-sx-7981r120c
  DEVICE_DTS_DIR := ../dts
  DEVICE_PACKAGES := \
	kmod-usb-serial-option kmod-usb-net-cdc-ether kmod-usb-net-qmi-wwan \
	kmod-usb-net-cdc-mbim kmod-usb-net-cdc-ncm kmod-usb-net-rndis \
	kmod-usb-net-huawei-cdc-ncm kmod-usb-wdm libqmi libmbim uqmi umbim \
	qmi-utils mbim-utils comgt comgt-ncm comgt-directip usb-modeswitch \
	picocom luci-proto-qmi luci-proto-mbim luci-proto-3g \
	luci-app-modem luci-app-modemband luci-app-usbmodem luci-app-3ginfo-lite \
	kmod-usb3 automount kmod-mtd-rw \
	kmod-mt_wifi mt7981-wo-firmware
  IMAGE_SIZE := 49152k
  IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata | check-size
endef
TARGET_DEVICES += wifi6-sx-7981r120c
MK
    echo "  -> appended Device/${DEVICE_ID} to filogic.mk"
fi

NET="$OPENWRT/target/linux/mediatek/filogic/base-files/etc/board.d/02_network"
python3 - "$NET" "$COMPAT" <<'PY'
import sys
p, compat = sys.argv[1], sys.argv[2]
s = open(p, encoding='utf-8').read()
if compat in s:
    print("  -> 02_network already patched"); sys.exit(0)
anchor = '\trouterich,ax3000|\\\n\trouterich,ax3000-ubootmod)\n'
if anchor not in s:
    print("  !! 02_network anchor missing, skip"); sys.exit(0)
add = ('\trouterich,ax3000|\\\n\trouterich,ax3000-ubootmod|\\\n\t%s)\n' % compat)
s = s.replace(anchor, add, 1)
mac_anchor = '\tnradio,c8-668gl)\n\t\tlan_mac=$(mmc_get_mac_ascii bdinfo "fac_mac ")\n'
mac_add = ('\t%s)\n\t\tlan_mac=$(mtd_get_mac_binary factory 0x4)\n'
           '\t\twan_mac=$(macaddr_add "$lan_mac" 1)\n'
           '\t\tlabel_mac=$lan_mac\n\t\t;;\n') % compat
if mac_anchor in s:
    s = s.replace(mac_anchor, mac_add + mac_anchor, 1)
    print("  -> 02_network patched")
else:
    print("  !! 02_network mac anchor missing")
open(p, 'w', encoding='utf-8').write(s)
PY

LEDS="$OPENWRT/target/linux/mediatek/filogic/base-files/etc/board.d/01_leds"
if grep -q "$COMPAT" "$LEDS"; then
    echo "  -> 01_leds already patched"
else
    cat >> "$LEDS" <<'LD'

case "$(board_name)" in
sx,wifi6-sx-7981r120c)
	ucidef_set_led_netdev "wan" "WAN" "green:wan" "eth1" "link"
	ucidef_set_led_netdev "wifi" "WIFI" "green:wifi" "phy0tpt" "link"
	ucidef_set_led_netdev "5g" "5G" "green:5g" "phy1tpt" "link"
	;;
esac
LD
    echo "  -> 01_leds patched"
fi

echo "=== [diy-part1] done ==="
