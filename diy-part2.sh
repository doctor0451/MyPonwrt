#
# https://github.com/P3TERX/Actions-OpenWrt
#
# File: .github/workflows/openwrt-builder.yml
# Description: Build OpenWrt using GitHub Actions
#
# Copyright (c) 2019-2024 P3TERX <https://p3terx.com>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#

name: PonWrt Builder

on:
  repository_dispatch:
  workflow_dispatch:
    inputs:
      enable_carbon_theme:
        description: '启用 luci-theme-carbon 主题'
        required: false
        default: true
        type: boolean
      enable_plugins:
        description: '安装 plugin.txt 中的插件和主题'
        required: false
        default: true
        type: boolean
      enable_docker_kernel:
        description: '启用 Docker 内核支持 (Cgroups/IPvlan等)'
        required: false
        default: true
        type: boolean
      enable_docker_apps:
        description: '启用 Docker 用户态软件 (dockerd等)'
        required: false
        default: false
        type: boolean
      enable_istore:
        description: '启用 iStore 商店'
        required: false
        default: false
        type: boolean
      disable_recovery:
        description: '不发布 initramfs-recovery 固件'
        required: false
        default: true
        type: boolean

env:
  REPO_URL: https://github.com/pbs05/ponwrt.git
  REPO_BRANCH: master
  FEEDS_CONF: feeds.conf.default
  CONFIG_FILE: configs/an7581.config
  DIY_P1_SH: diy-part1.sh
  DIY_P2_SH: diy-part2.sh
  UPLOAD_BIN_DIR: false
  UPLOAD_FIRMWARE: true
  UPLOAD_RELEASE: true
  TZ: Asia/Shanghai
  CARBON_THEME_ENABLED: ${{ github.event.inputs.enable_carbon_theme || 'true' }}
  PLUGINS_ENABLED: ${{ github.event.inputs.enable_plugins || 'true' }}
  DOCKER_KERNEL_ENABLED: ${{ github.event.inputs.enable_docker_kernel || 'true' }}
  DOCKER_APPS_ENABLED: ${{ github.event.inputs.enable_docker_apps || 'false' }}
  ISTORE_ENABLED: ${{ github.event.inputs.enable_istore || 'false' }}
  DISABLE_RECOVERY: ${{ github.event.inputs.disable_recovery || 'true' }}
  USB_STORAGE_ENABLED: 'true'
  KEEP_WORKFLOW_RUNS: 10
  KEEP_RELEASES: 10
  KEEP_DAYS: 20
  GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}

jobs:
  build:
    runs-on: ubuntu-22.04
    name: PonWrt${{ github.event.inputs.enable_carbon_theme == 'true' && '-Carbon主题' || '' }}${{ github.event.inputs.enable_plugins == 'true' && '-插件' || '' }}${{ (github.event.inputs.enable_docker_kernel == 'true' || github.event.inputs.enable_docker_apps == 'true') && '-docker' || '' }}${{ github.event.inputs.enable_docker_kernel == 'true' && '_kernel' || '' }}${{ github.event.inputs.enable_docker_apps == 'true' && '_apps' || '' }}${{ github.event.inputs.enable_istore == 'true' && '-iStore' || '' }}
    permissions:
      actions: write
      contents: write

    steps:
    - name: Checkout
      uses: actions/checkout@main
      with:
        fetch-depth: 0

    - name: Generate and Commit 编制说明.txt
      run: |
        cat > 编制说明.txt << EOF
        固件编译说明
        ================================
        编译时间: $(date +"%Y-%m-%d %H:%M:%S")

        编译选项:
        - 启用 Carbon 主题: $([ "${CARBON_THEME_ENABLED:-true}" = "true" ] && echo "✅ 已勾选" || echo "❌ 未勾选")
        - 安装插件与主题: $([ "${PLUGINS_ENABLED:-true}" = "true" ] && echo "✅ 已勾选" || echo "❌ 未勾选")
        - Docker 内核支持: $([ "${DOCKER_KERNEL_ENABLED:-true}" = "true" ] && echo "✅ 已勾选" || echo "❌ 未勾选")
        - Docker 用户态软件: $([ "${DOCKER_APPS_ENABLED:-false}" = "true" ] && echo "✅ 已勾选" || echo "❌ 未勾选")
        - 启用 iStore 商店: $([ "${ISTORE_ENABLED:-false}" = "true" ] && echo "✅ 已勾选" || echo "❌ 未勾选")
        EOF
        git config user.name "github-actions[bot]"
        git config user.email "github-actions[bot]@users.noreply.github.com"
        git add 编制说明.txt
        git commit -m "Auto-update 编制说明.txt [skip ci]" || true
        git push origin HEAD:${{ github.ref_name }} || true

    - name: Initialization environment
      env:
        DEBIAN_FRONTEND: noninteractive
      run: |
        sudo rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc /opt/hostedtoolcache/CodeQL
        sudo docker image prune --all --force

        timeout 1800 sudo bash -c "bash <(curl -fsSL --connect-timeout 15 --max-time 180 https://build-scripts.immortalwrt.org/init_build_environment.sh)"

        sudo timedatectl set-timezone "$TZ"
        sudo mkdir -p /workdir
        sudo chown $USER:$GROUPS /workdir

    - name: Clone source code
      working-directory: /workdir
      run: |
        df -hT $PWD
        git clone $REPO_URL -b $REPO_BRANCH ponwrt
        ln -sf /workdir/ponwrt $GITHUB_WORKSPACE/ponwrt
        cd ponwrt && git config --global --add safe.directory /workdir/ponwrt

    - name: Load custom feeds
      run: |
        [ -e $FEEDS_CONF ] && mv $FEEDS_CONF ponwrt/feeds.conf.default
        chmod +x $DIY_P1_SH
        cd ponwrt
        $GITHUB_WORKSPACE/$DIY_P1_SH

    - name: Update feeds
      run: |
        cd ponwrt
        sed -i '/helloworld/d' feeds.conf.default
        ./scripts/feeds clean
        ./scripts/feeds update -a
        ./scripts/feeds install -a

    - name: Load custom configuration
      run: |
        [ -e files ] && mv files ponwrt/files
        [ -e plugin.txt ] && cp plugin.txt ponwrt/plugin.txt
        cp ponwrt/$CONFIG_FILE ponwrt/.config
        chmod +x $DIY_P2_SH
        cd ponwrt
        $GITHUB_WORKSPACE/$DIY_P2_SH

        PREFIX="PonWrt_EN758X-ubi"
        if [ "${DOCKER_KERNEL_ENABLED:-false}" = "true" ] && [ "${DOCKER_APPS_ENABLED:-false}" = "true" ]; then
          PREFIX="${PREFIX}_docker"
        elif [ "${DOCKER_KERNEL_ENABLED:-false}" = "true" ]; then
          PREFIX="${PREFIX}_docker_kmod"
        elif [ "${DOCKER_APPS_ENABLED:-false}" = "true" ]; then
          PREFIX="${PREFIX}_docker_apps"
        fi
        echo "FIRMWARE_PREFIX=${PREFIX}" >> $GITHUB_ENV

    - name: Configure Cargo mirror
      run: |
        mkdir -p ~/.cargo
        cat > ~/.cargo/config.toml << 'EOF'
        [source.crates-io]
        replace-with = 'ustc'
        [source.ustc]
        registry = "sparse+https://mirrors.ustc.edu.cn/crates.io-index/"
        [net]
        retry = 3
        git-fetch-with-cli = true
        EOF

    - name: Download package
      id: package
      run: |
        cd ponwrt
        make defconfig
        for i in 1 2 3; do
          make download -j$(nproc) && break
          echo "download attempt $i failed, retrying..."
          sleep 10
        done
        find dl -size -1024c -exec ls -l {} \;
        find dl -size -1024c -exec rm -f {} \;

    - name: Compile the firmware
      id: compile
      run: |
        cd ponwrt
        echo -e "$(nproc) thread compile"
        make -j$(nproc) || make -j1 || make -j1 V=s
        echo "status=success" >> $GITHUB_OUTPUT
        grep '^CONFIG_TARGET.*DEVICE.*=y' .config | sed -r 's/.*DEVICE_(.*)=y/\1/' > DEVICE_NAME
        [ -s DEVICE_NAME ] && echo "DEVICE_NAME=_$(paste -sd '_' DEVICE_NAME)" >> $GITHUB_ENV
        echo "FILE_DATE=_$(date +"%Y%m%d%H%M")" >> $GITHUB_ENV

    - name: Check space usage
      if: (!cancelled())
      run: df -hT

    - name: Upload bin directory
      uses: actions/upload-artifact@main
      if: steps.compile.outputs.status == 'success' && env.UPLOAD_BIN_DIR == 'true'
      with:
        name: PonWrt_bin${{ env.FILE_DATE }}
        path: ponwrt/bin

    - name: Organize files
      id: organize
      if: env.UPLOAD_FIRMWARE == 'true' && !cancelled()
      run: |
        RELEASE_DIR="/tmp/firmware-release"
        mkdir -p "$RELEASE_DIR"

        if [ "${DISABLE_RECOVERY:-true}" = "true" ]; then
          find /workdir/ponwrt/bin/targets -type f \( -name "*.itb" -o -name "*.bin" -o -name "*.manifest" -o -name "*.buildinfo" \) ! -name "*recovery*" ! -name "*initramfs*" -exec cp {} "$RELEASE_DIR/" \;
        else
          find /workdir/ponwrt/bin/targets -type f \( -name "*.itb" -o -name "*.bin" -o -name "*.manifest" -o -name "*.buildinfo" \) -exec cp {} "$RELEASE_DIR/" \;
        fi

        echo "=== Files collected for release ==="
        ls -lh "$RELEASE_DIR/"

        if [ -z "$(ls -A "$RELEASE_DIR")" ]; then
          echo "错误：没有收集到任何固件文件，请检查编译是否成功。"
          exit 1
        fi

        echo "FIRMWARE=$RELEASE_DIR" >> $GITHUB_ENV
        echo "status=success" >> $GITHUB_OUTPUT

    - name: Upload firmware directory
      uses: actions/upload-artifact@main
      if: steps.organize.outputs.status == 'success' && !cancelled()
      with:
        name: ${{ env.FIRMWARE_PREFIX }}${{ env.FILE_DATE }}
        path: ${{ env.FIRMWARE }}

    - name: Generate release tag
      id: tag
      if: env.UPLOAD_RELEASE == 'true' && !cancelled()
      run: |
        echo "release_tag=$(date +"%Y.%m.%d-%H%M")" >> $GITHUB_OUTPUT
        touch release.txt
        echo "## 编译选项" > release.txt
        echo "- **Carbon 主题**: $([ "${CARBON_THEME_ENABLED:-true}" = "true" ] && echo "✅ 已勾选" || echo "❌ 未勾选")" >> release.txt
        echo "- **插件与主题**: $([ "${PLUGINS_ENABLED:-true}" = "true" ] && echo "✅ 已勾选" || echo "❌ 未勾选")" >> release.txt
        echo "- **Docker 内核支持**: $([ "${DOCKER_KERNEL_ENABLED:-true}" = "true" ] && echo "✅ 已勾选" || echo "❌ 未勾选")" >> release.txt
        echo "- **Docker 用户态软件**: $([ "${DOCKER_APPS_ENABLED:-false}" = "true" ] && echo "✅ 已勾选" || echo "❌ 未勾选")" >> release.txt
        echo "- **启用 iStore 商店**: $([ "${ISTORE_ENABLED:-false}" = "true" ] && echo "✅ 已勾选" || echo "❌ 未勾选")" >> release.txt
        echo "status=success" >> $GITHUB_OUTPUT

    - name: Upload firmware to release
      uses: softprops/action-gh-release@v2
      if: steps.tag.outputs.status == 'success' && !cancelled()
      env:
        GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
      with:
        tag_name: ${{ steps.tag.outputs.release_tag }}
        body_path: release.txt
        files: /tmp/firmware-release/*

    - name: Cleanup Workflow Runs
      if: always()
      env:
        GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
      run: |
        echo "=== 正在清理 Actions 运行记录 ==="
        echo "--- 优先清理 cancelled/failure 记录 ---"
        gh api repos/${{ github.repository }}/actions/runs --paginate | jq -r '
          .workflow_runs
          | map(select(.conclusion == "cancelled" or .conclusion == "failure"))
          | sort_by(.created_at) | reverse
          | .[2:][] | .id
        ' | while read -r id; do
          if [ -n "$id" ]; then
            echo "强制删除已取消/失败记录: $id"
            gh run delete "$id" || true
          fi
        done

        echo "=== 正在清理正常运行记录 (保留最新 ${{ env.KEEP_WORKFLOW_RUNS }} 个且 ${{ env.KEEP_DAYS }} 天内) ==="
        CUTOFF_TS=$(date -u -d "${{ env.KEEP_DAYS }} days ago" +%s)
        gh api repos/${{ github.repository }}/actions/runs --paginate | jq -r --argjson cutoff_ts "$CUTOFF_TS" '
          .workflow_runs
          | map(select(.conclusion != "cancelled" and .conclusion != "failure"))
          | sort_by(.created_at) | reverse
          | .[ ${{ env.KEEP_WORKFLOW_RUNS }}: ][]
          | select( ( .created_at | fromdateiso8601 ) < $cutoff_ts )
          | .id
        ' | while read -r id; do
          if [ -n "$id" ]; then
            echo "强制删除运行记录: $id"
            gh run delete "$id" || true
          fi
        done

    - name: Cleanup old Releases and Drafts
      if: env.UPLOAD_RELEASE == 'true' && !cancelled()
      env:
        GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
      run: |
        echo "=== 正在清理所有草稿 ==="
        gh release list --draft --limit 100 --json tagName --jq '.[].tagName' | while read -r tag; do
          if [ -n "$tag" ]; then
            echo "删除草稿: $tag"
            gh release delete "$tag" --yes --cleanup-tag || true
          fi
        done

        echo "=== 正在清理旧版本 (保留最新 ${{ env.KEEP_RELEASES }} 个且 ${{ env.KEEP_DAYS }} 天内) ==="
        CUTOFF_TS=$(date -u -d "${{ env.KEEP_DAYS }} days ago" +%s)
        gh release list --exclude-drafts --limit 100 --json tagName,createdAt --jq "
          (sort_by(.createdAt) | reverse) as \$sorted |
          \$sorted[ ${{ env.KEEP_RELEASES }}: ] | 
          map(select( ( .createdAt | fromdateiso8601 ) < $CUTOFF_TS )) | 
          .[].tagName
        " | while read -r tag; do
          if [ -n "$tag" ]; then
            echo "删除旧版本: $tag"
            gh release delete "$tag" --yes --cleanup-tag || true
          fi
        done
