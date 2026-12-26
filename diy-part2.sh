#!/bin/bash
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-part2.sh
# Description: OpenWrt DIY script part 2 (After Update feeds)
#
# 执行时机：workflow 中 "Load custom configuration" 步骤
# 当前工作目录：ponwrt/

# ============================================================
# 1. 修改默认后台管理 IP（可选）
# ============================================================
# sed -i 's/192.168.1.1/192.168.10.1/g' package/base-files/files/bin/config_generate

# ============================================================
# 2. 修改固件主机名（可选）
# ============================================================
# sed -i 's/OpenWrt/XG-040G-MD/g' package/base-files/files/bin/config_generate

# ============================================================
# 3. 只保留 XG-040G-MD、HG5585F-CT 和 H3C HM2004-DU 三个机型
# ============================================================

sed -i -E 's/^(CONFIG_TARGET_DEVICE_airoha_an7581_DEVICE_[^=]+)=y/# \1 is not set/' .config
sed -i -E 's/^(CONFIG_TARGET_DEVICE_PACKAGES_airoha_an7581_DEVICE_[^=]+)=""/# \1 is not set/' .config

# 打开 XG-040G-MD
sed -i 's/^# CONFIG_TARGET_DEVICE_airoha_an7581_DEVICE_nokia_xg-040g-md-ubi is not set/CONFIG_TARGET_DEVICE_airoha_an7581_DEVICE_nokia_xg-040g-md-ubi=y/' .config
sed -i 's/^# CONFIG_TARGET_DEVICE_PACKAGES_airoha_an7581_DEVICE_nokia_xg-040g-md-ubi is not set/CONFIG_TARGET_DEVICE_PACKAGES_airoha_an7581_DEVICE_nokia_xg-040g-md-ubi=""/' .config

# 打开 HG5585F-CT
sed -i 's/^# CONFIG_TARGET_DEVICE_airoha_an7581_DEVICE_fiberhome_hg5585f-ct is not set/CONFIG_TARGET_DEVICE_airoha_an7581_DEVICE_fiberhome_hg5585f-ct=y/' .config
sed -i 's/^# CONFIG_TARGET_DEVICE_PACKAGES_airoha_an7581_DEVICE_fiberhome_hg5585f-ct is not set/CONFIG_TARGET_DEVICE_PACKAGES_airoha_an7581_DEVICE_fiberhome_hg5585f-ct=""/' .config

# 打开 H3C HM2004-DU
sed -i 's/^# CONFIG_TARGET_DEVICE_airoha_an7581_DEVICE_h3c_hm2004-du is not set/CONFIG_TARGET_DEVICE_airoha_an7581_DEVICE_h3c_hm2004-du=y/' .config
grep -q "^CONFIG_TARGET_DEVICE_airoha_an7581_DEVICE_h3c_hm2004-du=" .config || echo "CONFIG_TARGET_DEVICE_airoha_an7581_DEVICE_h3c_hm2004-du=y" >> .config

sed -i 's/^# CONFIG_TARGET_DEVICE_PACKAGES_airoha_an7581_DEVICE_h3c_hm2004-du is not set/CONFIG_TARGET_DEVICE_PACKAGES_airoha_an7581_DEVICE_h3c_hm2004-du=""/' .config
grep -q "^CONFIG_TARGET_DEVICE_PACKAGES_airoha_an7581_DEVICE_h3c_hm2004-du=" .config || echo 'CONFIG_TARGET_DEVICE_PACKAGES_airoha_an7581_DEVICE_h3c_hm2004-du=""' >> .config

# ============================================================
# 4. 选中 luci-app-airoha-npu
# ============================================================
sed -i 's/^# CONFIG_PACKAGE_luci-app-airoha-npu is not set/CONFIG_PACKAGE_luci-app-airoha-npu=y/' .config
grep -q "^CONFIG_PACKAGE_luci-app-airoha-npu=" .config || echo "CONFIG_PACKAGE_luci-app-airoha-npu=y" >> .config

# ============================================================
# 5. 选中 luci-app-traffic 及其依赖 vnstat2
# ============================================================
echo "选中 luci-app-traffic 和 vnstat2..."
sed -i 's/^# CONFIG_PACKAGE_luci-app-traffic is not set/CONFIG_PACKAGE_luci-app-traffic=y/' .config
grep -q "^CONFIG_PACKAGE_luci-app-traffic=" .config || echo "CONFIG_PACKAGE_luci-app-traffic=y" >> .config

sed -i 's/^# CONFIG_PACKAGE_vnstat2 is not set/CONFIG_PACKAGE_vnstat2=y/' .config
grep -q "^CONFIG_PACKAGE_vnstat2=" .config || echo "CONFIG_PACKAGE_vnstat2=y" >> .config

# ============================================================
# 6. 集成自定义 apk 软件包
# ============================================================
if [ -d "$GITHUB_WORKSPACE/apk" ]; then
    echo "发现自定义 apk 目录，开始集成..."

    mkdir -p files/etc/apk/custom-packages
    mkdir -p files/etc/uci-defaults

    cp "$GITHUB_WORKSPACE"/apk/*.apk files/etc/apk/custom-packages/ 2>/dev/null

    cat > files/etc/uci-defaults/99-install-custom-apk <<'EOF'
#!/bin/sh
APK_DIR="/etc/apk/custom-packages"
LOG="/tmp/apk-install.log"

echo "=== Custom APK Installation Start ===" > "$LOG"

if [ -d "$APK_DIR" ]; then
    if [ -f /etc/apk/repositories ]; then
        mv /etc/apk/repositories /etc/apk/repositories.bak
    fi

    for apk in "$APK_DIR"/*.apk; do
        if [ -f "$apk" ]; then
            echo "Installing: $apk" >> "$LOG"
            apk add \
                --allow-untrusted \
                --no-network \
                --force-broken-world \
                "$apk" >> "$LOG" 2>&1
            echo "Exit code: $?" >> "$LOG"
        fi
    done

    if [ -f /etc/apk/repositories.bak ]; then
        mv /etc/apk/repositories.bak /etc/apk/repositories
    fi
fi

rm -rf "$APK_DIR"
exit 0
EOF
    chmod +x files/etc/uci-defaults/99-install-custom-apk

    echo "自定义 apk 集成完成，共 $(ls "$GITHUB_WORKSPACE"/apk/*.apk 2>/dev/null | wc -l) 个包。"
else
    echo "未发现 apk 目录，跳过自定义 apk 集成。"
fi

# ============================================================
# 辅助函数 set_config
# ============================================================
set_config() {
    local key="$1"
    local value="$2"
    if grep -q "^${key}=" .config; then
        sed -i "s|^${key}=.*|${key}=${value}|" .config
    elif grep -q "^# ${key} is not set" .config; then
        sed -i "s|^# ${key} is not set|${key}=${value}|" .config
    else
        echo "${key}=${value}" >> .config
    fi
}

# ============================================================
# 修复 rust-package.mk 缺失（兜底）
# ============================================================
RUST_PKG_MK="feeds/packages/lang/rust/rust-package.mk"
if [ ! -f "$RUST_PKG_MK" ]; then
    echo "rust-package.mk 缺失，尝试从 ImmortalWrt packages 补回..."
    mkdir -p "$(dirname "$RUST_PKG_MK")"
    curl -sL -o "$RUST_PKG_MK" \
        "https://raw.githubusercontent.com/immortalwrt/packages/master/lang/rust/rust-package.mk" || true
    if [ -s "$RUST_PKG_MK" ]; then
        echo "rust-package.mk 补回成功。"
    else
        echo "警告：rust-package.mk 下载失败，Rust 包编译可能受影响。"
    fi
else
    echo "rust-package.mk 已存在，跳过。"
fi

# ============================================================
# 诊断并修补 airoha-pon-daemons Makefile
# 该包是 Rust/Cargo 项目，必须通过 rust-package.mk 的
# Build/Compile/Cargo 宏驱动编译，否则会退化为默认 make
# 并在源码根目录报 "No targets specified and no makefile found"
# ============================================================
PON_DAEMONS_MK="feeds/pon_userspace/airoha-pon-daemons/Makefile"
if [ -f "$PON_DAEMONS_MK" ]; then
    echo "=== 诊断 airoha-pon-daemons Makefile ==="
    
    # 检查是否包含 rust-package.mk 引用
    if ! grep -q "rust-package.mk" "$PON_DAEMONS_MK"; then
        echo "缺少 rust-package.mk 引用，尝试补入..."
        # 在 include $(INCLUDE_DIR)/package.mk 之后插入
        if grep -q 'include $(INCLUDE_DIR)/package.mk' "$PON_DAEMONS_MK"; then
            sed -i '/include $(INCLUDE_DIR)\/package.mk/a\
include $(INCLUDE_DIR)/rust-package.mk' "$PON_DAEMONS_MK"
            echo "已插入 rust-package.mk 引用。"
        else
            echo "警告：未找到 package.mk 引用行，无法自动插入。"
        fi
    else
        echo "rust-package.mk 引用已存在。"
    fi
    
    # 检查 Build/Compile 是否调用 Cargo 宏
    if ! grep -q "Build/Compile/Cargo" "$PON_DAEMONS_MK"; then
        echo "Build/Compile 未调用 Cargo 宏，尝试补入..."
        # 如果 Makefile 末尾没有 Build/Compile 定义，追加
        if ! grep -q "^define Build/Compile" "$PON_DAEMONS_MK"; then
            cat >> "$PON_DAEMONS_MK" <<'EOF'

define Build/Compile
	$(call Build/Compile/Cargo)
endef
EOF
            echo "已追加 Build/Compile/Cargo 定义。"
        else
            echo "警告：已有 Build/Compile 定义但未调用 Cargo，需手动检查。"
        fi
    else
        echo "Build/Compile/Cargo 调用已存在。"
    fi
    
    echo "=== 修补后关键行 ==="
    grep -n "rust-package.mk\|Build/Compile\|MAKE_PATH\|Cargo" "$PON_DAEMONS_MK" || true
else
    echo "诊断：未找到 $PON_DAEMONS_MK（feeds 可能未正确安装）"
fi

# ============================================================
# 7. 启用 iStore 商店（可选）
# ============================================================
if [ "${ISTORE_ENABLED:-false}" = "true" ]; then
    echo "iStore 商店已启用，开始配置..."
    set_config CONFIG_PACKAGE_luci-app-store y
    set_config CONFIG_PACKAGE_luci-i18n-store-zh-cn y
    echo "iStore 商店配置完成。"
else
    echo "iStore 商店未启用（ISTORE_ENABLED=${ISTORE_ENABLED:-false}），跳过第 7 段。"
fi

# ============================================================
# 8. 启用 plugin.txt 中的插件与主题（可选）
# ============================================================
if [ "${PLUGINS_ENABLED:-false}" = "true" ]; then
    echo "插件与主题支持已启用，开始配置..."
    if [ -f "$GITHUB_WORKSPACE/plugin.txt" ]; then
        current_section=""
        while IFS= read -r line || [ -n "$line" ]; do
            line=$(echo "$line" | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
            [ -z "$line" ] && continue
            if [[ "$line" == *"luci插件："* ]]; then
                current_section="luci"
                continue
            elif [[ "$line" == *"插件："* ]]; then
                current_section="pkg"
                continue
            elif [[ "$line" == *"主题："* ]]; then
                current_section="theme"
                continue
            fi
            if [[ "$line" == "#"* ]]; then
                continue
            fi
            pkg_name="$line"
            if [ "$current_section" = "theme" ]; then
                if [ "$pkg_name" = "Argon" ]; then pkg_name="luci-theme-argon"; fi
                if [ "$pkg_name" = "Bootstrap" ]; then pkg_name="luci-theme-bootstrap"; fi
                echo "选中主题: $pkg_name"
                set_config "CONFIG_PACKAGE_${pkg_name}" y
            elif [ "$current_section" = "luci" ]; then
                if [[ "$pkg_name" != luci-app-* ]]; then
                    echo "选中LuCI插件: luci-app-${pkg_name}"
                    set_config "CONFIG_PACKAGE_luci-app-${pkg_name}" y
                    set_config "CONFIG_PACKAGE_${pkg_name}" y
                else
                    echo "选中LuCI插件: $pkg_name"
                    set_config "CONFIG_PACKAGE_${pkg_name}" y
                fi
            elif [ "$current_section" = "pkg" ]; then
                echo "选中插件: $pkg_name"
                set_config "CONFIG_PACKAGE_${pkg_name}" y
            fi
        done < "$GITHUB_WORKSPACE/plugin.txt"
        echo "插件与主题配置完成。"
    else
        echo "未找到 plugin.txt，跳过第 8 段。"
    fi
else
    echo "插件与主题支持未启用（PLUGINS_ENABLED=${PLUGINS_ENABLED:-false}），跳过第 8 段。"
fi

# ============================================================
# 9. 启用 Docker 内核支持（可选）
# ============================================================
if [ "${DOCKER_KERNEL_ENABLED:-false}" = "true" ]; then
    echo "Docker 内核支持已启用，开始配置..."
    set_config CONFIG_KERNEL_CGROUPS           y
    set_config CONFIG_KERNEL_NAMESPACES        y
    set_config CONFIG_KERNEL_CGROUP_DEVICE     y
    set_config CONFIG_KERNEL_MEMCG             y
    set_config CONFIG_KERNEL_CGROUP_FREEZER    y
    set_config CONFIG_KERNEL_CGROUP_PIDS       y
    set_config CONFIG_KERNEL_VETH              y
    set_config CONFIG_KERNEL_BRIDGE            y
    set_config CONFIG_KERNEL_OVERLAY_FS        y
    set_config CONFIG_KERNEL_IPVLAN            y

    for kmod in \
        kmod-veth \
        kmod-ipt-nat \
        kmod-ipt-nat6 \
        kmod-ipt-physdev \
        kmod-ipt-extra \
        kmod-nf-ipvs \
        kmod-br-netfilter \
        kmod-nft-compat \
        kmod-dm \
        kmod-fs-ext4 \
        kmod-fs-btrfs \
        kmod-ipvlan \
    ; do
        set_config "CONFIG_PACKAGE_${kmod}" y
    done
    echo "Docker 内核支持配置完成。"
else
    echo "Docker 内核支持未启用（DOCKER_KERNEL_ENABLED=${DOCKER_KERNEL_ENABLED:-false}），跳过第 9 段。"
fi

# ============================================================
# 10. 启用 Docker 用户态软件（可选）
# ============================================================
if [ "${DOCKER_APPS_ENABLED:-false}" = "true" ]; then
    echo "Docker 用户态软件已启用，开始配置..."
    for pkg in \
        docker \
        dockerd \
        docker-compose \
        luci-app-dockerman \
        luci-i18n-dockerman-zh-cn \
    ; do
        set_config "CONFIG_PACKAGE_${pkg}" y
    done
    echo "Docker 用户态软件配置完成。"
else
    echo "Docker 用户态软件未启用（DOCKER_APPS_ENABLED=${DOCKER_APPS_ENABLED:-false}），跳过第 10 段。"
fi

# ============================================================
# 11. U盘驱动 + 自动挂载 + Samba4（默认启用）
# ============================================================
if [ "${USB_STORAGE_ENABLED:-true}" = "true" ]; then
    echo "U盘驱动与Samba4支持已启用，开始配置..."
    for kopt in \
        kmod-fs-vfat \
        kmod-fs-msdos \
        kmod-fs-exfat \
        kmod-fs-ext4 \
        kmod-fs-f2fs \
        kmod-fs-ntfs3 \
        kmod-nls-cp437 \
        kmod-nls-cp936 \
        kmod-nls-iso8859-1 \
        kmod-nls-utf8 \
    ; do
        set_config "CONFIG_PACKAGE_${kopt}" y
    done

    for pkg in \
        kmod-usb-storage \
        kmod-usb-storage-uas \
        kmod-usb-storage-extras \
        block-mount \
        fstools \
        automount \
    ; do
        set_config "CONFIG_PACKAGE_${pkg}" y
    done

    set_config CONFIG_PACKAGE_samba4-server y
    set_config CONFIG_PACKAGE_samba4-libs y
    set_config CONFIG_PACKAGE_luci-app-samba4 y

    for tool in \
        e2fsprogs \
        dosfstools \
        exfat-mkfs \
        exfat-fsck \
        ntfs3-mount \
        usbutils \
    ; do
        set_config "CONFIG_PACKAGE_${tool}" y
    done
    echo "U盘驱动与Samba4配置完成。"
else
    echo "U盘驱动与Samba4未启用（USB_STORAGE_ENABLED=${USB_STORAGE_ENABLED:-true}），跳过第 11 段。"
fi

# ============================================================
# 12. 启用 luci-theme-carbon 主题（可选）
# ============================================================
if [ "${CARBON_THEME_ENABLED:-false}" = "true" ]; then
    echo "luci-theme-carbon 主题已启用，开始配置..."
    set_config CONFIG_PACKAGE_luci-theme-carbon y
    echo "luci-theme-carbon 配置完成。"
else
    echo "luci-theme-carbon 未启用（CARBON_THEME_ENABLED=${CARBON_THEME_ENABLED:-false}），跳过第 12 段。"
fi

echo "diy-part2.sh done."
