#!/usr/bin/env bash
# ---------------------------------------------------------
# 将 workflow_dispatch 选择的可选插件 / 额外 package 写入 OpenWrt .config
#
# 由 openwrt-builder.yml 在 Load custom configuration 之后、
# 「强制目标平台与机型 / make defconfig」之前调用（cwd = openwrt）。
#
# 环境变量：
#   OPT_RTL9617C_PON / OPT_RTL9617C_PE / OPT_RTL9617C_QOS_V2 /
#   OPT_RTL9617C_QOS_V1 / OPT_RTL9617C_IPTV_V2 / OPT_RTL9617C_MULTIWAN /
#   OPT_RTL9617C_STATUS_TEMP
#       true | false（PON/PE/QoS-v2/IPTV/状态挂件默认 true，QoS-v1/MultiWAN 默认 false）
#   OPT_OPENCLASH / OPT_PASSWALL2 / OPT_MOSDNS / OPT_LUCKY / OPT_WIREGUARD / OPT_MIHOMO
#       true | false（默认 false）
#   OPT_XXMESH / OPT_DDNS_GO
#       true | false（默认 false，由 matrix 控制）
#   OPT_FRP
#       true | false（默认 true；false 时移除 configs/taurus.config 集成的 frpc 套件）
#   OPT_MAOFAN
#       true | false（默认 false；主题不集成到 ROM，改为 SSH 一行安装）
#   EXTRA_PACKAGES
#       空格 / 逗号分隔的额外 package 名
#   OPTIONAL_PACKAGES_FILE
#       本次追加的包名清单（默认 $RUNNER_TEMP/optional-packages.txt），
#       供 defconfig 之后的自动校验使用
# ---------------------------------------------------------
set -euo pipefail

CONFIG="${1:-.config}"
if [ ! -f "$CONFIG" ]; then
  echo "::error::$CONFIG 不存在，无法应用可选包"
  exit 1
fi

OUT="${OPTIONAL_PACKAGES_FILE:-${RUNNER_TEMP:-/tmp}/optional-packages.txt}"
: > "$OUT"

enable_pkg() {
  local pkg="$1"
  case "$pkg" in
    ''|[-+.]*|*[!A-Za-z0-9._+-]*)
      echo "::error::非法 package 名: '$pkg'"
      exit 1
      ;;
  esac
  sed -i "/^# CONFIG_PACKAGE_${pkg} is not set\$/d; /^CONFIG_PACKAGE_${pkg}=/d" "$CONFIG"
  echo "CONFIG_PACKAGE_${pkg}=y" >> "$CONFIG"
  printf '%s\n' "$pkg" >> "$OUT"
  echo "  + $pkg"
}

disable_pkg() {
  local pkg="$1"
  sed -i "/^CONFIG_PACKAGE_${pkg}=/d; /^# CONFIG_PACKAGE_${pkg} is not set\$/d" "$CONFIG"
  echo "# CONFIG_PACKAGE_${pkg} is not set" >> "$CONFIG"
  echo "  - $pkg"
}

echo "=========================================="
echo "应用可选插件 / 额外软件包"
echo "=========================================="

# ---------------------------------------------------------
# rtl9617c-packages 组件（PON / PE / QoS / IPTV / MultiWAN / 状态挂件）
# ---------------------------------------------------------
if [ "${OPT_RTL9617C_QOS_V1:-false}" = "true" ] && [ "${OPT_RTL9617C_QOS_V2:-true}" = "true" ]; then
  echo "::error::rtl9617c_qos_v1 与 rtl9617c_qos_v2 互斥，请只勾选其中一个"
  exit 1
fi

if [ "${OPT_OPENCLASH:-false}" = "true" ] && [ "${OPT_MIHOMO:-false}" = "true" ]; then
  echo "::error::openclash 与 mihomo 互斥，请只勾选其中一个"
  exit 1
fi

if [ "${OPT_RTL9617C_STATUS_TEMP:-true}" = "true" ] && [ "${OPT_RTL9617C_PON:-true}" != "true" ]; then
  echo "::error::rtl9617c_status_temp 依赖 rtl9617c_pon，请同时勾选 PON 组件"
  exit 1
fi

if [ "${OPT_RTL9617C_PON:-true}" = "true" ]; then
  echo "--- 9617c 组件: PON 控制套件 ---"
  enable_pkg rtl9617c-pon-control
  enable_pkg luci-app-rtl9617c-pon
  enable_pkg luci-i18n-rtl9617c-pon-zh-cn
fi

if [ "${OPT_RTL9617C_PE:-true}" = "true" ]; then
  echo "--- 9617c 组件: PE 协处理器 ---"
  enable_pkg rtl9617c-pe-offload
  enable_pkg luci-app-rtl9617c-pe
  enable_pkg luci-i18n-rtl9617c-pe-zh-cn
fi

if [ "${OPT_RTL9617C_QOS_V2:-true}" = "true" ]; then
  echo "--- 9617c 组件: QoS v2 ---"
  enable_pkg luci-app-rtl9617c-qos-v2
  enable_pkg luci-i18n-rtl9617c-qos-v2-zh-cn
fi

if [ "${OPT_RTL9617C_QOS_V1:-false}" = "true" ]; then
  echo "--- 9617c 组件: QoS v1（旧版）---"
  enable_pkg luci-app-rtl9617c-qos
  enable_pkg luci-i18n-rtl9617c-qos-zh-cn
fi

if [ "${OPT_RTL9617C_IPTV_V2:-true}" = "true" ]; then
  echo "--- 9617c 组件: IPTV v2 ---"
  enable_pkg luci-app-rtl9617c-iptv-v2
  enable_pkg luci-i18n-rtl9617c-iptv-v2-zh-cn
fi

if [ "${OPT_RTL9617C_MULTIWAN:-false}" = "true" ]; then
  echo "--- 9617c 组件: 多宽带业务总控 ---"
  enable_pkg rtl9617c-mwan-tcn
  enable_pkg luci-app-rtl9617c-multiwan
  enable_pkg luci-i18n-rtl9617c-multiwan-zh-cn
fi

if [ "${OPT_RTL9617C_STATUS_TEMP:-true}" = "true" ]; then
  echo "--- 9617c 组件: 状态页温度挂件 ---"
  enable_pkg luci-app-rtl9617c-status-temp
fi

if [ "${OPT_OPENCLASH:-false}" = "true" ]; then
  echo "--- 插件: OpenClash ---"
  enable_pkg luci-app-openclash
  # OpenClash 硬依赖 dnsmasq-full，与基础配置中的 dnsmasq 互斥
  enable_pkg dnsmasq-full
  disable_pkg dnsmasq
fi

if [ "${OPT_MIHOMO:-false}" = "true" ]; then
  echo "--- 插件: Mihomo (Nikki + mihomo-meta 内核) ---"
  enable_pkg luci-app-nikki
fi

if [ "${OPT_PASSWALL2:-false}" = "true" ]; then
  echo "--- 插件: PassWall 2 ---"
  enable_pkg luci-app-passwall2
  # PassWall2 透明代理硬依赖 dnsmasq-full（Makefile: select PACKAGE_dnsmasq-full），
  # 与基础配置中的 dnsmasq 互斥；显式勾选以放行 required-packages.txt 的 !dnsmasq-full
  enable_pkg dnsmasq-full
  disable_pkg dnsmasq
  # 本树 include/rust-package.mk 强制 cargo --offline（要求包自带 vendor tarball），
  # 而 passwall-packages 的 shadowsocks-rust 仍用普通 GitHub 源码包，会报
  # "no matching package named aes found"；关闭其可选的 ss-rust 核心
  # （Xray / SingBox / ShadowsocksR-libev 等核心不受影响）
  disable_pkg luci-app-passwall2_INCLUDE_Shadowsocks_Rust_Client
  disable_pkg luci-app-passwall2_INCLUDE_Shadowsocks_Rust_Server
fi

if [ "${OPT_MOSDNS:-false}" = "true" ]; then
  echo "--- 插件: MosDNS ---"
  enable_pkg mosdns
  enable_pkg luci-app-mosdns
  enable_pkg geo2txt
fi

if [ "${OPT_LUCKY:-false}" = "true" ]; then
  echo "--- 插件: Lucky ---"
  enable_pkg luci-app-lucky
fi

if [ "${OPT_WIREGUARD:-false}" = "true" ]; then
  echo "--- 插件: WireGuard ---"
  enable_pkg kmod-wireguard
  enable_pkg wireguard-tools
  enable_pkg luci-proto-wireguard
fi

# xxmesh / ZMesh：luci-app-zmesh 依赖 zmeshd + zmesh-ctl + zmeshd-ir（+ ip-bridge），
# 由包依赖自动拉入；zmeshd-ir 默认 CONFIG_ZMESH_BUILD_FULL=y，8 个协议模块全编入
if [ "${OPT_XXMESH:-false}" = "true" ]; then
  echo "--- 插件: xxmesh / ZMesh (Mesh 控制端 + 802.11k/v/r 漫游) ---"
  enable_pkg luci-app-zmesh
fi

# DDNS-Go：ImmortalWrt feeds 自带（packages/net/ddns-go + luci/applications/luci-app-ddns-go）
if [ "${OPT_DDNS_GO:-false}" = "true" ]; then
  echo "--- 插件: DDNS-Go ---"
  enable_pkg ddns-go
  enable_pkg luci-app-ddns-go
fi

# 纯净版去掉 configs/taurus.config 默认集成的 frpc 三件套
if [ "${OPT_FRP:-true}" = "false" ]; then
  echo "--- 移除: FRP 客户端（纯净版） ---"
  disable_pkg frpc
  disable_pkg luci-app-frpc
  disable_pkg luci-i18n-frpc-zh-cn
fi

# MaoFan 主题 + 仪表盘（默认不集成；单独安装）
if [ "${OPT_MAOFAN:-false}" = "true" ]; then
  echo "--- 主题: MaoFan（RTL9617C 修复版） ---"
  enable_pkg luci-theme-maofan
  enable_pkg luci-app-maofan
fi

if [ -n "${EXTRA_PACKAGES:-}" ]; then
  echo "--- 额外 package: ${EXTRA_PACKAGES} ---"
  set -f
  for pkg in $(printf '%s' "$EXTRA_PACKAGES" | tr ',;\t\r\n' '     '); do
    [ -z "$pkg" ] && continue
    enable_pkg "$pkg"
  done
  set +f
fi

sort -u "$OUT" -o "$OUT"
echo "本次可选包: $(tr '\n' ' ' < "$OUT")"
