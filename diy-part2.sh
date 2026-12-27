#!/bin/bash
#
# 基于 P3TERX/Actions-OpenWrt 模板改造
# File name: diy-part2.sh
# Description: RTL9617C OpenWrt DIY script part 2（在 .config 加载之后运行，cwd = openwrt 根目录）
#
#   1) 时区 Asia/Shanghai (CST-8)
#   2) 校验 files/www/iptv.m3u8 是否被带入（只校验，不生成）
#
# 本仓库原则：**除下面这两项，其余全部保持 ponwrt 上游默认**。
#   - 不改默认 LAN 地址（上游 192.168.1.1）
#   - 不改主机名（上游 OpenWrt）
#   - 不改主题（ponwrt 用 ImmortalWrt 的 luci feeds，默认已是 argon）
#   - 不加固件版本后缀（保持上游 DISTRIB_DESCRIPTION 原样）
#
# 想改其中任何一项时，在对应位置显式加回改写逻辑即可。

set -euo pipefail

echo "=========================================="
echo "默认值定制：时区 (diy-part2.sh)"
echo "=========================================="

# ---------------------------------------------------------
# 1. 修改 config_generate 的默认值（首次开机生成的 /etc/config/system）
#   只动时区，LAN / 主机名等保持上游。
# ---------------------------------------------------------
CFG="package/base-files/files/bin/config_generate"

if [ -f "$CFG" ]; then
  sed -i "s/option timezone.*/option timezone 'CST-8'/" "$CFG"
  sed -i "s/option zonename.*/option zonename 'Asia\/Shanghai'/" "$CFG"
  echo "✅ config_generate 默认时区 -> CST-8 / Asia/Shanghai"
else
  echo "::warning::未找到 $CFG，跳过默认值修改"
fi

# ---------------------------------------------------------
# 2. 校验 IPTV 列表已随 files/ 带入
#    workflow 在上一步已执行 `mv files openwrt/files`，OpenWrt 构建系统会把
#    files/ 的内容原样覆盖进 rootfs。这里只做存在性与内容校验，出问题早报错。
#    → 最终固件里的路径：/www/iptv.m3u8
#    → 访问地址：http://192.168.1.1/iptv.m3u8
# ---------------------------------------------------------
IPTV="files/www/iptv.m3u8"

if [ -f "$IPTV" ]; then
  if head -n 1 "$IPTV" | grep -q '^#EXTM3U'; then
    echo "✅ IPTV 列表已带入: /www/iptv.m3u8 ($(grep -c '^#EXTINF' "$IPTV") 个频道, $(wc -c < "$IPTV") 字节)"
  else
    echo "::error::$IPTV 首行不是 #EXTM3U，文件可能损坏"
    exit 1
  fi
else
  echo "::warning::files/www/iptv.m3u8 不存在，固件将不含 IPTV 列表"
fi


# ---------------------------------------------------------
# 3. 对 rtl9617c-packages feed 子模块应用定制补丁
#    a) GPON：内核主树已自带 pon/itu/gpon.c 与 pon_serdes_gpon.bin，
#       但 PT1500-H10 默认模式与 LuCI 白名单只放行 epon-d10g / xgpon；
#       补丁将首启默认 mode 切到 gpon，并为 PT1500/PT1570 开放 gpon。
#    b) 去 v2：将「智能硬件流控 v2」更名为「智能硬件流控」、
#       「IPTV v2 融合 / IPTV-v2 融合」更名为「IPTV」，同步中英文
#       文案、LuCI 菜单路径（admin/network/rtl9617c_qos、
#       admin/onu/iptv）与内部跳转链接。
#    幂等：重复执行安全；任一补丁无法应用则显式报错，避免编出错误固件。
# ---------------------------------------------------------
FEED_PATCH_DIR="$GITHUB_WORKSPACE/patches"
apply_feed_patch() {
  local sub="$1" patch="$2" target="feeds/rtl9617c/$1"
  if [ ! -d "$target" ]; then
    echo "::error::feed 子模块不存在: $target"
    exit 1
  fi
  if (cd "$target" && git apply --check --quiet "$FEED_PATCH_DIR/$patch" 2>/dev/null); then
    (cd "$target" && git apply "$FEED_PATCH_DIR/$patch")
    echo "✅ 已应用 $patch -> $target"
  elif (cd "$target" && git apply --reverse --check --quiet "$FEED_PATCH_DIR/$patch" 2>/dev/null); then
    echo "✅ $patch 已存在于 $target（跳过）"
  else
    echo "::error::$patch 无法应用到 $target（上游 feed 已变更？）"
    exit 1
  fi
}
apply_feed_patch rtl9617c-pon-control rtl9617c-pon-control-gpon.patch
apply_feed_patch luci-app-rtl9617c-pon luci-app-rtl9617c-pon-gpon.patch
# 修复 PON 包旧轻量 IPTV 菜单与去 v2 后 admin/onu/iptv 的 key 冲突
apply_feed_patch luci-app-rtl9617c-pon luci-app-rtl9617c-pon-fix-iptv-menu.patch
apply_feed_patch luci-app-rtl9617c-qos-v2 luci-app-rtl9617c-qos-v2-drop-v2.patch
apply_feed_patch luci-app-rtl9617c-iptv-v2 luci-app-rtl9617c-iptv-v2-drop-v2.patch

echo "=========================================="
echo "diy-part2.sh 完成"
echo "=========================================="
