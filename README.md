# WIFI6-SX-7981R120C — ImmortalWrt (MTK 闭源 WiFi 驱动)

[![Build](https://github.com/PCAM00/7981r120c-immortalwrt/actions/workflows/build.yml/badge.svg)](https://github.com/PCAM00/7981r120c-immortalwrt/actions/workflows/build.yml)

针对 **WIFI6-SX-7981R120C**（MT7981B + MT7531 + 512 MiB DDR + SPI-NAND）的 ImmortalWrt 固件，
走 GitHub Actions 云端编译，使用 **MTK 闭源 WiFi 驱动**（`kmod-mt_wifi`），
并集成 **TDTECH MH5000-82M 5G 模组**（展锐 Unisoc，USB）所需的全部驱动与拨号软件，
使用 **QModem** 统一管理模组（AT、拨号、短信、状态）。

## 硬件

| 项目 | 规格 |
|---|---|
| SoC | MediaTek MT7981B (2× Cortex-A53) |
| 交换芯片 | MT7531 (1 WAN + 4 LAN, 到 CPU 走 2500base-x) |
| 内存 | 512 MiB |
| Flash | SPI-NAND (UBI 分区 @0x480000, 0xe600000) |
| 无线 | MT7981 内置 WiFi 6 (DBDC, 闭源 mt_wifi) |
| 5G 模组 | TDTECH MH5000-82M (USB, VID 1782 / PID 4058 NCM) |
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
├── diy-part1.sh                  # 打补丁：DTS/filogic.mk/02_network/01_leds + QModem feed
└── diy-part2.sh                  # 编译期修正（Rust、日期、profile 断言）
```

## 怎么编译

**打开 Actions 页 → 点 "Build ImmortalWrt CLI (WIFI6-SX-7981R120C)" → Run workflow → 选 main → 点 Run**。

跑完后到该次运行页面底部的 **Artifacts** 下载 `immortalwrt-7981r120c-N` 压缩包，
里面是 `sysupgrade.bin` 等固件文件。

## 5G 模组 TDTECH MH5000-82M 集成说明

实机模组是 **TDTECH MH5000-82M**（展锐 Unisoc 平台，VID `0x1782`，PID `0x4058` 为 CDC-NCM，
`0x4057` 为 CDC-ECM，`0x4056` 为 RNDIS），当前以 NCM 模式工作：网卡 `usb0`，AT 口 `/dev/ttyUSB0`。
本固件通过 [QModem](https://github.com/FUjr/QModem)（main 分支，`cf4185d` 固定）统一管理模组：

- `qmodem` 核心脚本 + `modem_scan`（自动扫描 USB 模组并写入 UCI）+ `ubus-at-daemon`
- `tom_modem`、`sms-tool_q`、`qmodem-smsd`、`sms-forwarder-next`（短信收发/转发）
- `luci-app-qmodem-next`（新版 JavaScript UI，含中文翻译）
- `qmodem-settings`、`qmodem-seal`、`quectel-CM-5G-M`
- 驱动：`kmod-usb2`、`kmod-usb-acm`、`kmod-usb-serial-qualcomm` 等补齐 QModem 依赖，
  QMI 使用通用 `kmod-usb-net-qmi-wwan`（`PACKAGE_qmodem_INCLUDE_generic-qmi-wwan`），
  IPv6 ndisc 工具关闭（`PACKAGE_qmodem_INCLUDE_no_ndisc_rdisc6`）。

**已移除 ModemManager**：它与 QModem 会争抢 AT 口，刷机后不应再出现 `ModemManager` 进程。
QModem 的 AT 访问统一走 `ubus-at-daemon` / `tom_modem`。

**刷机后首次启动会自动清理旧接口**：仓库里的 `files/etc/uci-defaults/99-qmodem-cleanup-usb`
（由 `diy-part1.sh` 复制到 OpenWrt 源码树）会删除旧固件留下的 `network.usb`（`usb0` 上的
DHCP 接口）以及 WAN 防火墙 zone 中的 `usb` 成员，避免与 QModem 为 `usb0` 创建的接口冲突。

本机是 UBI NAND（`kernel` / `rootfs` / `rootfs_data`），`sysupgrade` 会删除并重建整个
`rootfs_data` 卷，所以旧 overlay 里通过 opkg 安装的 `modemmanager`、`comgt`、`uqmi`、`umbim`
等包会**随 overlay 一起消失**，只会恢复 `sysupgrade -b` 列出的 `/etc` 配置文件。刷机后可以这样确认：

```sh
opkg list-installed | grep -i modemmanager   # 应为空
ps | grep -i modemmanager                    # 应为空
```

刷机后首次启动会自动扫描到 `2-1`（即 `usb0` 对应的 USB 槽位），在 LuCI 的 QModem 页面确认
模组识别为 `mh5000-82m`、驱动为 `ncm`。如未自动拨号，在 QModem 页面启用拨号并检查 APN。

AT 调试（请先停 QModem 拨号，避免抢口）：

```sh
/etc/init.d/qmodem_network stop
picocom -b 115200 /dev/ttyUSB0
```

## 刷入

- 用 `sysupgrade.bin`（sysupgrade-tar 格式），在 ImmortalWrt/LuCI 里直接刷，或命令行：
  ```sh
  sysupgrade ImmortalWrt-...-wifi6-sx-7981r120c-squashfs-sysupgrade.bin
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
- 实机 USB 上插的模块是 TDTECH（展锐，VID:PID 1782:4058），CDC-NCM 模式，
  注册网卡 `usb0`；模块与 WAN 口（eth1）互相独立，WAN LED 只跟网口。

## 5G / 蜂窝模组支持

QModem 依赖的 USB / 串口 / 网卡驱动全部编入：`kmod-usb2`、`kmod-usb3`、`kmod-usb-acm`、
`kmod-usb-wdm`、`kmod-usb-serial-option`、`kmod-usb-serial-qualcomm`、`kmod-usb-net-cdc-ether`、
`kmod-usb-net-cdc-ncm`、`kmod-usb-net-huawei-cdc-ncm`、`kmod-usb-net-cdc-mbim`、
`kmod-usb-net-rndis`、`kmod-usb-net-qmi-wwan`、`usb-modeswitch` 等；
QModem 的厂商专用驱动（`qmi_wwan_q/f`、`pcie_mhi`、`qfirehose`）与本树重名，已从 feed 中剔除，
统一使用树内/通用驱动。
