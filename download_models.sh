#!/usr/bin/env bash
# ============================================================
# jp2zh-video-subs — 模型下载脚本
# 用法：在激活 .venv 后，于仓库根目录执行
#   source .venv/bin/activate
#   bash download_models.sh
#
# 中国大陆用户提示：
#   HuggingFace 可能需要代理或使用镜像站。
#   若下载失败，可设置镜像后重新执行：
#     export HF_ENDPOINT=https://hf-mirror.com
#     bash download_models.sh
# ============================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO_DIR"

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
info() { echo -e "${GREEN}>>> $*${NC}"; }
warn() { echo -e "${YELLOW}[WARN] $*${NC}"; }

# ── 检查 venv ─────────────────────────────────────────────
if [ -z "${VIRTUAL_ENV:-}" ]; then
  if [ -f ".venv/bin/activate" ]; then
    # shellcheck source=/dev/null
    source .venv/bin/activate
  else
    echo "[ERROR] 未找到虚拟环境，请先执行 bash setup_wsl.sh"
    exit 1
  fi
fi

# ── 检查 huggingface-cli ──────────────────────────────────
if ! command -v huggingface-cli &>/dev/null; then
  echo "[ERROR] huggingface-cli 未安装，请先执行 bash setup_wsl.sh"
  exit 1
fi

mkdir -p models

# HF 镜像加速（如已设置 HF_ENDPOINT 则使用用户设置）
if [ -z "${HF_ENDPOINT:-}" ]; then
  warn "未设置 HF_ENDPOINT。中国大陆网络建议："
  warn "  export HF_ENDPOINT=https://hf-mirror.com"
  warn "  然后重新运行 bash download_models.sh"
  echo ""
fi

# ── [1/3] Qwen3-ASR-1.7B ─────────────────────────────────
info "[1/3] 下载 Qwen3-ASR-1.7B（ASR 识别模型，约 3.5 GB）..."
huggingface-cli download Qwen/Qwen3-ASR-1.7B \
  --local-dir models/Qwen3-ASR-1.7B \
  --local-dir-use-symlinks False

# ── [2/3] Qwen3-ForcedAligner-0.6B ───────────────────────
info "[2/3] 下载 Qwen3-ForcedAligner-0.6B（时间轴对齐模型，约 1.2 GB）..."
huggingface-cli download Qwen/Qwen3-ForcedAligner-0.6B \
  --local-dir models/Qwen3-ForcedAligner-0.6B \
  --local-dir-use-symlinks False

# ── [3/3] Sakura-GalTransl-7B-v3.7 GGUF ─────────────────
info "[3/3] 下载 Sakura-GalTransl-7B-v3.7 GGUF（翻译模型，约 6.25 GB）..."
huggingface-cli download SakuraLLM/Sakura-GalTransl-7B-v3.7 \
  Sakura-Galtransl-7B-v3.7.gguf \
  --local-dir models/Sakura-GalTransl-7B-v3.7-GGUF \
  --local-dir-use-symlinks False

# ── 验证关键文件 ───────────────────────────────────────────
echo ""
info "验证模型文件..."
REQUIRED_FILES=(
  "models/Qwen3-ASR-1.7B/config.json"
  "models/Qwen3-ForcedAligner-0.6B/config.json"
  "models/Sakura-GalTransl-7B-v3.7-GGUF/Sakura-Galtransl-7B-v3.7.gguf"
)
ALL_OK=true
for f in "${REQUIRED_FILES[@]}"; do
  if [ -f "$f" ]; then
    SIZE=$(du -sh "$f" 2>/dev/null | cut -f1)
    echo "  ✓ $f  ($SIZE)"
  else
    echo "  ✗ 缺失：$f"
    ALL_OK=false
  fi
done

echo ""
if [ "$ALL_OK" = true ]; then
  echo -e "${GREEN}=====================================================${NC}"
  echo -e "${GREEN} 所有默认模型下载完成！${NC}"
  echo ""
  echo "  现在可以运行流水线："
  echo "  python scripts/video_to_zh_srt.py /path/to/your/video.mp4"
  echo ""
  echo "  或从 Windows PowerShell："
  echo "  .\\run_pipeline.ps1 -Video 'C:\\path\\to\\video.mp4'"
  echo -e "${GREEN}=====================================================${NC}"
else
  echo -e "${YELLOW}部分文件缺失，请检查网络并重试。${NC}"
  echo "提示：可设置 HF_ENDPOINT=https://hf-mirror.com 使用国内镜像"
  exit 1
fi
