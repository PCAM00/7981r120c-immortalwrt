# WIFI6-SX-7981R120C — ImmortalWrt (MTK 闭源 WiFi 驱动)

[![Build](https://github.com/PCAM00/7981r120c-immortalwrt/actions/workflows/build.yml/badge.svg)](https://github.com/PCAM00/7981r120c-immortalwrt/actions/workflows/build.yml)

针对 **WIFI6-SX-7981R120C**（MT7981B + MT7531 + 512 MiB DDR + SPI-NAND）的 ImmortalWrt 固件，
走 GitHub Actions 云端编译，使用 **MTK 闭源 WiFi 驱动**（`kmod-mt_wifi`），
并集成 **MH5000-82M 5G 模组**（华为 Balong，USB）所需的全部驱动与拨号软件。

## 硬件

| 项目 | 规格 |
|---|---|
| SoC | MediaTek MT7981B (2× Cortex-A53) |
| 交换芯片 | MT7531 (1 WAN + 4 LAN, 到 CPU 走 2500base-x) |
| 内存 | 512 MiB |
| Flash | SPI-NAND (UBI 分区 @0x480000, 0xe600000) |
| 无线 | MT7981 内置 WiFi 6 (DBDC, 闭源 mt_wifi) |
| 5G 模组 | Huawei MH5000-82M (USB) |
| 串口 | ttyS0 115200n1 |

## 编译底座

- 源码：`padavanonly/immortalwrt-mt798x-mtwifi` 分支 `openwrt-24.10-6.6`
  （带 MTK 闭源 WiFi 驱动的 immortalwrt 派生版；旧名 `immortalwrt-mt798x-6.6` 已重定向到此）
- 设备 profile：`wifi6-sx-7981r120c`（本仓库补丁注入）
- 配置：`config/7981r120c.config`

## 仓库结构

```
.
├── .github/workflows/build.yml   # 云端编译 workflow
├── config/7981r120c.config       # .config（设备 profile + 插件清单）
├── files/dts/mt7981b-wifi6-sx-7981r120c.dts   # 设备 DTS
├── diy-part1.sh                  # 打补丁：DTS/filogic.mk/02_network/01_leds
└── diy-part2.sh                  # 编译期修正（Rust、日期、profile 断言）
```

## 怎么编译

**打开 Actions 页 → 点 "Build ImmortalWrt CLI (WIFI6-SX-7981R120C)" → Run workflow → 选 main → 点 Run**。

跑完后到该次运行页面底部的 **Artifacts** 下载 `immortalwrt-7981r120c-N` 压缩包，
里面是 `sysupgrade.bin` 等固件文件。

## 5G 模组 MH5000-82M 集成说明

MH5000-82M 是华为 Balong 平台的 USB 模组（VID `0x12d1`），
内核 `option` 驱动对华为厂商 ID 有通配匹配（`USB_VENDOR_AND_INTERFACE_INFO(0x12D1, 0xff, ...)`），
串口会自动绑定为 `/dev/ttyUSB*`。本固件已启用以下软件驱动（写入 DEVICE_PACKAGES + .config）：

- 串口/模式切换：`kmod-usb-serial-option`、`usb-modeswitch`（usbmode）、`kmod-usb-wdm`
- 网卡/拨号：`kmod-usb-net-huawei-cdc-ncm`、`kmod-usb-net-cdc-ether`、
  `kmod-usb-net-cdc-ncm`、`kmod-usb-net-cdc-mbim`、`kmod-usb-net-rndis`、`kmod-usb-net-qmi-wwan`
- 协议工具：`libqmi`、`libmbim`、`uqmi`、`umbim`、`qmi-utils`、`mbim-utils`、
  `comgt`、`comgt-ncm`、`comgt-directip`、`picocom`、`modemmanager`
- LuCI 界面：`luci-proto-qmi`、`luci-proto-mbim`、`luci-proto-3g`、
  `luci-app-modem`、`luci-app-modemband`、`luci-app-usbmodem`、`luci-app-3ginfo-lite`

拨号方式（任选其一）：

1. **QMI**（推荐，MH5000 通常暴露 QMI 接口）：LuCI 网络 → 接口 → 添加 `QMI Cellular`，
   设备选 `/dev/cdc-wdm0`，协议 `qmi`，填 APN。
2. **MBIM**：协议选 `mbim`，设备 `/dev/cdc-wdm0`。
3. **NCM/RNDIS 网卡**：模块识别为 USB 网卡时，直接对 `usb0`/`eth1` 配 DHCP 或静态地址。
4. **AT 串口**：`picocom -b 115200 /dev/ttyUSB1`（具体编号以 `dmesg` 为准）。

## 刷入

- 用 `sysupgrade.bin`（sysupgrade-tar 格式），在 ImmortalWrt/LuCI 里直接刷，或命令行：
  ```sh
  sysupgrade -n ImmortalWrt-...-wifi6-sx-7981r120c-squashfs-sysupgrade.bin
  ```

## 注意

- DTS 中内存为 512 MiB（`0x20000000`）；若 U-Boot 自检显示 256 MiB，改成 `0x10000000`。
- 分区布局与 U-Boot 的 mtdparts 一致：bl2、u-boot-env、factory、fip、ubi。
- `mediatek,bmt-max-reserved-blocks = <256>` 需与 bootloader 的 NMBM 保留块数一致。
- 编译报错时看 Actions 的 build-log artifact。

## 实机校准记录（从运行中的路由器提取的 DT B 对照）

- board_name / compatible 首项为 `oem,wifi6-sx-7981r120c`（不是别的 vendor），
  02_network / 01_leds 的补丁必须用这个字符串。
- 实时 DTB（/proc/device-tree）与仓库里的 DTS 一致：LED、gpio-export、gpio-keys、
  MT7531 switch、gmac0/gmac1 的 nvmem MAC、wifi eeprom、u3port0 nvmem、分区表。
- WAN 口 = `eth1`（MT7981 内置 GBE PHY，int_gbe_phy，phy-is-integrated）。
  这个内置 PHY 在**没插网线时也会报 link up**（carrier=1，但 rx_packets=0），
  所以 WAN LED（green:wan）不能用 `link` 触发，改用 `tx rx`：
  没流量灯灭，有流量才亮/闪。
- 实机 USB 上插的模块是 TDTECH（展锐，VID:PID 1782:4057），CDC-ECM 模式，
  注册网卡 `usb0`；模块与 WAN 口（eth1）互相独立，WAN LED 只跟网口。

## 5G / 蜂窝模组支持（尽量覆盖常见模组）

CDC-ECM / NCM / MBIM / RNDIS / QMI / 串口 / 模式切换全部编入：
`kmod-usb-net-cdc-ether`、`cdc-ncm`、`cdc-mbim`、`cdc-eem`、`cdc-subset`、
`rndis`、`qmi-wwan`（+ fibocom / quectel 变体）、`sierrawireless`、`hso`、
`huawei-cdc-ncm`、`dm9601-ether`、`kaweth`、`mcs7830`、`pl`、`sr9700`、
`kmod-usb-serial-option`、`kmod-usb-serial-sierrawireless`、`kmod-usb-wdm`、
`usb-modeswitch`、`uqmi`/`umbim`/`libqmi`/`libmbim`、`comgt`（+ncm/directip）、
`modemmanager`、`picocom`，以及 LuCI 的 `luci-proto-qmi`/`mbim`/`3g`、
`luci-app-modem`/`modemband`/`usbmodem`/`3ginfo-lite`。
