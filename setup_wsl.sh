#!/usr/bin/env bash
# ============================================================
# jp2zh-video-subs — WSL Ubuntu 22.04 一键环境安装脚本
# 用法：在 WSL 内的仓库根目录执行
#   bash setup_wsl.sh
# ============================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO_DIR"

# ── 颜色 + 计时输出 ────────────────────────────────────────
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; CYAN='\033[0;36m'; NC='\033[0m'
info()  { echo -e "\n${GREEN}━━━ $* ━━━${NC}"; }
step()  { echo -e "${CYAN}  →  $*${NC}"; }
warn()  { echo -e "${YELLOW}  [WARN] $*${NC}"; }
ok()    { echo -e "${GREEN}  ✓  $*${NC}"; }

# 每步开始时打印时间戳，方便判断是否卡住
ts() { date '+%H:%M:%S'; }

# ── 检查是否在 WSL ─────────────────────────────────────────
if ! grep -qi microsoft /proc/version 2>/dev/null; then
  warn "未检测到 WSL 环境，脚本仍会继续，但仅针对 WSL/Linux 验证过。"
fi

# ════════════════════════════════════════════════════════════
# Step 1：系统依赖
# ════════════════════════════════════════════════════════════
info "[1/7] $(ts) 更新软件包列表并安装系统依赖..."
step "apt-get update"
sudo apt-get update

step "安装 ffmpeg / cmake / build-essential / git 等"
sudo apt-get install -y \
  software-properties-common wget gnupg2 curl \
  ffmpeg \
  cmake ninja-build build-essential pkg-config \
  libssl-dev libffi-dev git
ok "Step 1 完成"

# ════════════════════════════════════════════════════════════
# Step 2：Python 3.11
# ════════════════════════════════════════════════════════════
info "[2/7] $(ts) 安装 Python 3.11..."
if ! command -v python3.11 &>/dev/null; then
  step "添加 deadsnakes PPA"
  sudo add-apt-repository -y ppa:deadsnakes/ppa
  sudo apt-get update
  step "安装 python3.11 + venv + dev"
  sudo apt-get install -y python3.11 python3.11-venv python3.11-dev
else
  ok "Python 3.11 已安装：$(python3.11 --version)"
fi
ok "Step 2 完成"

# ════════════════════════════════════════════════════════════
# Step 3：CUDA 12.8 开发工具链
# 判断依据：检查 cudart 开发头是否存在，而不是仅检查 nvcc
# ════════════════════════════════════════════════════════════
info "[3/7] $(ts) 配置 CUDA 12.8 工具链（用于编译 llama-cpp-python GPU 版）..."

CUDA_HEADER="/usr/local/cuda-12.8/include/cuda_runtime.h"
if [ -f "$CUDA_HEADER" ]; then
  ok "CUDA 12.8 开发头已存在，跳过安装。"
else
  step "下载 CUDA 仓库密钥..."
  KEYRING_DEB="cuda-keyring_1.1-1_all.deb"
  wget --progress=bar:force:noscroll \
    -O "/tmp/${KEYRING_DEB}" \
    "https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2204/x86_64/${KEYRING_DEB}"
  sudo dpkg -i "/tmp/${KEYRING_DEB}"
  rm -f "/tmp/${KEYRING_DEB}"

  step "apt-get update（含 NVIDIA 源）"
  sudo apt-get update

  step "安装 cuda-nvcc-12-8 / cuda-cudart-dev-12-8 / libcublas-dev-12-8（约 1–2 GB，请耐心等待）..."
  sudo apt-get install -y \
    cuda-nvcc-12-8 \
    cuda-cudart-dev-12-8 \
    libcublas-dev-12-8

  step "写入 PATH 到 /etc/profile.d/cuda-12-8.sh"
  sudo tee /etc/profile.d/cuda-12-8.sh > /dev/null <<'CUDAEOF'
export PATH=/usr/local/cuda-12.8/bin${PATH:+:${PATH}}
export LD_LIBRARY_PATH=/usr/local/cuda-12.8/lib64${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}
CUDAEOF
fi

# 本 session 立即生效
export PATH=/usr/local/cuda-12.8/bin${PATH:+:${PATH}}
export LD_LIBRARY_PATH=/usr/local/cuda-12.8/lib64${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}

if command -v nvcc &>/dev/null; then
  ok "nvcc 可用：$(nvcc --version | head -1)"
else
  warn "nvcc 未找到——llama-cpp-python 将退回到 CPU 版本（翻译会慢很多）"
fi
ok "Step 3 完成"

# ════════════════════════════════════════════════════════════
# Step 4：Python 3.11 虚拟环境
# ════════════════════════════════════════════════════════════
info "[4/7] $(ts) 创建 Python 3.11 虚拟环境 (.venv)..."
if [ ! -d ".venv" ]; then
  step "python3.11 -m venv .venv"
  python3.11 -m venv .venv
else
  ok ".venv 已存在，跳过创建。"
fi
# shellcheck source=/dev/null
source .venv/bin/activate
step "升级 pip / wheel / setuptools"
pip install -U pip wheel setuptools
ok "Step 4 完成  (Python: $(python --version))"

# ════════════════════════════════════════════════════════════
# Step 5：PyTorch（CUDA 12.8 build）
# ════════════════════════════════════════════════════════════
info "[5/7] $(ts) 安装 PyTorch + torchaudio（cu128 build，约 2–3 GB）..."
step "pip install torch torchaudio --index-url https://download.pytorch.org/whl/cu128"
pip install \
  --index-url https://download.pytorch.org/whl/cu128 \
  torch torchaudio

step "验证 CUDA 是否可用..."
python - <<'PYEOF'
import torch
if torch.cuda.is_available():
    print(f"  ✓  PyTorch CUDA OK：{torch.cuda.get_device_name(0)}  "
          f"(显存 {torch.cuda.get_device_properties(0).total_memory // 1024**3} GB)")
else:
    print("  [WARN] PyTorch 未检测到 CUDA，将使用 CPU 推理（速度较慢）")
PYEOF
ok "Step 5 完成"

# ════════════════════════════════════════════════════════════
# Step 6：qwen-asr / faster-whisper / huggingface-hub
# ════════════════════════════════════════════════════════════
info "[6/7] $(ts) 安装 qwen-asr / faster-whisper / huggingface-hub..."
step "pip install qwen-asr==0.0.6  （会拉取 transformers / librosa / soundfile 等）"
pip install qwen-asr==0.0.6

step "pip install faster-whisper==1.2.1"
pip install faster-whisper==1.2.1

step "pip install huggingface-hub==0.36.2"
pip install huggingface-hub==0.36.2
ok "Step 6 完成"

# ════════════════════════════════════════════════════════════
# Step 7：llama-cpp-python（CUDA 源码编译）
# ════════════════════════════════════════════════════════════
info "[7/7] $(ts) 编译安装 llama-cpp-python==0.3.23（CUDA 版）..."
warn "这一步需要从源码编译，约 5–15 分钟，会持续输出 [xx%] Building CXX ... 属正常现象。"
step "CMAKE_ARGS='-DGGML_CUDA=on' pip install llama-cpp-python==0.3.23"

CMAKE_ARGS='-DGGML_CUDA=on' FORCE_CMAKE=1 \
  pip install --force-reinstall --no-cache-dir llama-cpp-python==0.3.23
ok "Step 7 完成"

# ── 全部完成 ──────────────────────────────────────────────
echo ""
echo -e "${GREEN}╔═══════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║         环境安装全部完成！                ║${NC}"
echo -e "${GREEN}╚═══════════════════════════════════════════╝${NC}"
echo ""
echo "  下一步 — 下载模型（约 11 GB）："
echo "    export HF_ENDPOINT=https://hf-mirror.com   # 国内镜像加速"
echo "    bash download_models.sh"
echo ""
echo "  模型下载完后运行流水线："
echo "    python scripts/video_to_zh_srt.py \"/mnt/c/path/to/video.mp4\""
echo ""
