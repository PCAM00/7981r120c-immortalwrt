#!/usr/bin/env bash
set -euo pipefail

OPENWRT="${OPENWRT:-$GITHUB_WORKSPACE/openwrt}"
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DTS_SRC="$SRC_DIR/files/dts/mt7981b-wifi6-sx-7981r120c.dts"
DEVICE_ID="wifi6-sx-7981r120c"
COMPAT="oem,wifi6-sx-7981r120c"

echo "=== [diy-part1] WIFI6-SX-7981R120C device integration ==="

# Extra rootfs files shipped by this build repo. OpenWrt's image builder copies
# $(TOPDIR)/files into the rootfs; files/dts is only the DTS source, so mirror
# just files/etc (the QModem cleanup script) into the source tree.
if [ -d "$SRC_DIR/files/etc" ]; then
    mkdir -p "$OPENWRT/files/etc"
    cp -a "$SRC_DIR/files/etc/." "$OPENWRT/files/etc/"
    echo "  -> copied repo files/etc into $OPENWRT/files/etc"
fi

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

# ---------------------------------------------------------------------------
# 1a) Kernel patch: add UNISOC/TDTECH 1782:4057 to usb-serial option driver
#     Without this the 1782:4057 modem ff/00/00 interfaces have NO driver
#     (no /dev/ttyUSB*, no way to send AT commands / dial).
# ---------------------------------------------------------------------------
PATCH_DIR="$OPENWRT/target/linux/generic/pending-6.6"
PATCH_FILE="$PATCH_DIR/895-usb-serial-option-add-unisoc-tdtech-4057.patch"
if [ -f "$PATCH_FILE" ]; then
    echo "  -> option 4057 patch already present"
else
    mkdir -p "$PATCH_DIR"
    cat > "$PATCH_FILE" <<'KERNELPATCH'
--- a/drivers/usb/serial/option.c
+++ b/drivers/usb/serial/option.c
@@ -2504,6 +2504,9 @@
 	{ USB_DEVICE_AND_INTERFACE_INFO(SIERRA_VENDOR_ID, SIERRA_PRODUCT_EM9291, 0xff, 0xff, 0x30) },
 	{ USB_DEVICE_AND_INTERFACE_INFO(SIERRA_VENDOR_ID, SIERRA_PRODUCT_EM9291, 0xff, 0xff, 0x40) },
 	{ USB_DEVICE_AND_INTERFACE_INFO(UNISOC_VENDOR_ID, TOZED_PRODUCT_LT70C, 0xff, 0, 0) },
+	{ USB_DEVICE_AND_INTERFACE_INFO(UNISOC_VENDOR_ID, 0x4057, 0xff, 0, 0) },	/* TDTECH MH5000-82M */
+	{ USB_DEVICE_AND_INTERFACE_INFO(UNISOC_VENDOR_ID, 0x4056, 0xff, 0, 0) },	/* TDTECH MH5000-82M (RNDIS) */
+	{ USB_DEVICE_AND_INTERFACE_INFO(UNISOC_VENDOR_ID, 0x4058, 0xff, 0, 0) },	/* TDTECH MH5000-82M (NCM) */
 	{ USB_DEVICE_AND_INTERFACE_INFO(UNISOC_VENDOR_ID, UNISOC_PRODUCT_UIS7720, 0xff, 0, 0) },
 	{ USB_DEVICE_AND_INTERFACE_INFO(UNISOC_VENDOR_ID, LUAT_PRODUCT_AIR720U, 0xff, 0, 0) },
 	{ USB_DEVICE_INTERFACE_CLASS(0x1bbb, 0x0530, 0xff),			/* TCL IK512 MBIM */
KERNELPATCH
    echo "  -> installed $PATCH_FILE"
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
	kmod-usb-serial-option kmod-usb-net-cdc-ether kmod-usb-net-cdc-eem \
	kmod-usb-net-cdc-subset kmod-usb-net-qmi-wwan \
	kmod-usb-net-sierrawireless kmod-usb-net-hso \
	kmod-usb-net-cdc-mbim kmod-usb-net-cdc-ncm kmod-usb-net-rndis \
	kmod-usb-net-huawei-cdc-ncm kmod-usb-net-dm9601-ether kmod-usb-net-kaweth \
	kmod-usb-net-mcs7830 kmod-usb-net-pl kmod-usb-net-sr9700 \
	kmod-usb-serial-sierrawireless kmod-usb-wdm libqmi libmbim uqmi umbim \
	qmi-utils mbim-utils comgt comgt-ncm comgt-directip usb-modeswitch \
	picocom luci-proto-qmi luci-proto-mbim luci-proto-3g \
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

# 1) LAN/WAN interface mapping: lan1..lan4 on MT7531 + eth1 (gmac1 / int_gbe_phy)
iface_anchor = ('\tnradio,c8-668gl|\\\n'
                '\tzyxel,ex5601-t0-stock|\\\n')
iface_add = ('\t%s|\\\n' % compat) + iface_anchor
if iface_anchor in s:
    s = s.replace(iface_anchor, iface_add, 1)
    print("  -> 02_network iface map patched")
else:
    print("  !! 02_network iface anchor missing")

# 2) MAC assignment: factory offset 4 = label MAC
mac_anchor = '\tnradio,c8-668gl)\n\t\tlan_mac=$(mmc_get_mac_ascii bdinfo "fac_mac ")\n'
mac_add = ('\t%s)\n\t\tlan_mac=$(mtd_get_mac_binary factory 0x4)\n'
           '\t\twan_mac=$(macaddr_add "$lan_mac" 1)\n'
           '\t\tlabel_mac=$lan_mac\n\t\t;;\n') % compat
if mac_anchor in s:
    s = s.replace(mac_anchor, mac_add + mac_anchor, 1)
    print("  -> 02_network mac patched")
else:
    print("  !! 02_network mac anchor missing")

open(p, 'w', encoding='utf-8').write(s)
PY

LEDS="$OPENWRT/target/linux/mediatek/filogic/base-files/etc/board.d/01_leds"
if grep -q "$COMPAT" "$LEDS"; then
    echo "  -> 01_leds already patched"
else
    python3 - "$LEDS" "$COMPAT" <<'LEDPY'
import sys
p, compat = sys.argv[1], sys.argv[2]
s = open(p, encoding='utf-8').read()
if compat in s:
    print("  -> 01_leds already present"); sys.exit(0)
# NOTE: WAN LED uses "tx rx" (not "link") because mt7981 int_gbe_phy reports
#       link-up even with no cable (fake carrier=1), which would keep green:wan lit.
block = ("\n" + compat + ")\n"
         "\tucidef_set_led_netdev \"wan\" \"WAN\" \"green:wan\" \"eth1\" \"tx rx\"\n"
         "\tucidef_set_led_netdev \"wifi\" \"WIFI\" \"green:wifi\" \"phy0-ap0\" \"link\"\n"
         "\tucidef_set_led_netdev \"5g\" \"5G\" \"green:5g\" \"phy1-ap0\" \"link\"\n"
         "\t;;\n")
idx = s.find("\nesac")
if idx == -1:
    print("  !! 01_leds esac not found, skip"); sys.exit(0)
s = s[:idx] + block + s[idx:]
open(p, 'w', encoding='utf-8').write(s)
print("  -> 01_leds patched before esac")
LEDPY
fi

# --- QModem feed (main branch, pinned) ---
# QModem main uses the qmodem package for its Kconfig options and ships a
# JavaScript UI (luci-app-qmodem-next). Pin to a known-good commit for
# reproducible builds; bump QMODEM_COMMIT to update.
QMODEM_COMMIT="cf4185da37e4b4c55d91508b359baaccb0ed8a86"
if ! grep -q '^src-git qmodem ' "$OPENWRT/feeds.conf"; then
    echo "src-git qmodem https://github.com/FUjr/QModem.git^$QMODEM_COMMIT" >> "$OPENWRT/feeds.conf"
fi
( cd "$OPENWRT" && ./scripts/feeds update qmodem && ./scripts/feeds install -a -p qmodem )
# The QModem feed ships its own ndisc6/rdisc6 package, which collides with
# package/mtk/applications/ndisc in this tree (and its download URL is dead).
# IPv6 neighbour discovery is optional and disabled in our config, so drop the
# duplicate package from the feed before metadata is scanned.
rm -rf "$OPENWRT/feeds/qmodem/application/ndisc6"
rm -f "$OPENWRT/package/feeds/qmodem/ndisc6"
# QModem also ships vendor kernel drivers and qfirehose with the same package
# names as this MTK tree (qmi_wwan_q/f, pcie_mhi, qfirehose). We use the
# in-tree/generic drivers, so drop those feed symlinks to avoid duplicate
# package metadata.
for src in quectel_QMI_WWAN fibocom_QMI_WWAN quectel_MHI qfirehose; do
    rm -f "$OPENWRT/package/feeds/qmodem/$src"
done
echo "  -> qmodem feed installed (commit $QMODEM_COMMIT)"

echo "=== [diy-part1] done ==="
