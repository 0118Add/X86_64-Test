#!/bin/bash

export GOTOOLCHAIN=auto
export GOPROXY=https://proxy.golang.org,direct

echo "🔍 正在全盘扫描并解锁 Go 工具链限制..."
find . -type f -name "*.mk" -exec grep -l "GOTOOLCHAIN=local" {} + | xargs -r sed -i 's/GOTOOLCHAIN=local/GOTOOLCHAIN=auto/g'
echo "✅ 所有潜在的 Go 工具链限制已动态解除"
    
# --- 整合 luci-app-daeuniverse 的宿主机编译环境依赖 ---
echo "🔧 正在搜索并配置 luci-app-daeuniverse 所需的宿主机工具链..."
        
# 1. 安装 Rust 环境并直接设置为最新稳定版 (stable)
if ! command -v rustup &> /dev/null; then
    # 使用 --default-toolchain stable 自动获取并安装最新稳定版
    curl --retry 3 --retry-delay 2 --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --default-toolchain stable --profile minimal --no-modify-path
else
    # 如果环境已存在 rustup，则更新并切换到 stable
    rustup update stable
    rustup default stable
fi
export PATH="$HOME/.cargo/bin:$PATH"
        
# 验证当前的 Rust 版本，确保其满足构建要求
rustc --version

# 2. 限定在 package 和 feeds 目录下快速精准搜索 honk_toolchain.sh
HONK_TOOLCHAIN_PATH=""
for candidate in \
    "package/luci-app-daeuniverse/honk/honk_toolchain.sh" \
    "package/luci-app-daeuniverse/honk_toolchain.sh" \
    "feeds/luci/applications/luci-app-daeuniverse/honk/honk_toolchain.sh" \
    "feeds/luci/applications/luci-app-daeuniverse/honk_toolchain.sh"; do
    if [ -f "$candidate" ]; then
    HONK_TOOLCHAIN_PATH="$candidate"
    break
    fi
done
        
# 如果预置路径未命中，仅在 package 目录下浅层查找，绝不进行全盘耗时扫描
if [ -z "$HONK_TOOLCHAIN_PATH" ] && [ -d "package" ]; then
    HONK_TOOLCHAIN_PATH=$(find package -maxdepth 4 -type f -name "honk_toolchain.sh" | head -n 1)
fi
        
# 3. 如果找到了脚本，则自动执行并安装依赖
if [ -n "$HONK_TOOLCHAIN_PATH" ] && [ -f "$HONK_TOOLCHAIN_PATH" ]; then
    HONK_DIR=$(dirname "$HONK_TOOLCHAIN_PATH")
    echo "✅ 成功找到 honk 工具链脚本: $HONK_TOOLCHAIN_PATH (所在目录: $HONK_DIR)"
          
    # 执行解析脚本获取版本号
    eval "$(bash "$HONK_TOOLCHAIN_PATH")"
          
    # 安装 bpf-linker
    echo "📦 正在安装 bpf-linker v${BPF_LINKER_VERSION}..."
    curl --retry 3 --retry-delay 2 -fsSL -o /tmp/bpf-linker.tar.zst "https://github.com/aya-rs/bpf-linker/releases/download/v${BPF_LINKER_VERSION}/bpf-linker-x86_64-unknown-linux-musl.tar.zst"
    echo "${BPF_LINKER_SHA256}  /tmp/bpf-linker.tar.zst" | sha256sum -c -
    sudo tar --zstd -xf /tmp/bpf-linker.tar.zst -C /usr/local/bin
          
    # 安装 Zig 编译器
    echo "📦 正在通过 PyPI 安装 Zig 编译器..."
    sudo apt-get update && sudo apt-get install -y python3-pip
    pip3 install --break-system-packages -U ziglang
    export PATH="$HOME/.local/bin:$PATH"

    ZIG_BIN=$(command -v python-zig)
    [ -n "$ZIG_BIN" ] || { echo "❌ 错误：未找到 python-zig 安装路径！"; exit 1; }
    sudo ln -sf "$ZIG_BIN" /usr/local/bin/zig
    echo "✅ honk 专用宿主机工具链安装完成！"
else
    echo "⚠️ 指定目录未检测到 honk_toolchain.sh 脚本，跳过专用工具链安装。"
fi
