#!/bin/bash

# Exit on error
set -e

export DEBIAN_FRONTEND=noninteractive

# --- Configuration ---
APP_DIR="/opt/whisper.cpp"
GITHUB_REPO="https://github.com/derLars/Whisper-STT-LXC-deploy/raw/main"
SERVICE_FILE="/etc/systemd/system/whisper.service"
MODEL_DIR="/opt/whisper-models"

# --- Logging ---
log() {
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] - $1"
}

# --- Welcome ---
log "=== Whisper.cpp STT Server Installation/Update ==="
log "This script will install whisper.cpp with GPU support."
log ""

# --- Network auto-config (DHCP on eth0) ---
if ! ip addr show eth0 2>/dev/null | grep -q 'inet '; then
    log "[1/8] Configuring network (eth0 DHCP)..."
    if ! grep -q 'auto eth0' /etc/network/interfaces 2>/dev/null; then
        cat >> /etc/network/interfaces << EOF

auto eth0
iface eth0 inet dhcp
EOF
    fi
    ip link set eth0 up 2>/dev/null && dhclient eth0 2>/dev/null || true
fi

# --- Git check ---
if ! command -v git &>/dev/null; then
    log "[1/8] Installing git..."
    apt-get update -qq && apt-get install -y -qq git
fi

# --- System Dependencies ---
log "[2/8] Installing system dependencies..."
apt-get update
apt-get install -y \
    build-essential cmake git ffmpeg curl wget \
    gnupg2 software-properties-common

# --- GPU Detection ---
GPU_DETECTED=false
COMPUTE_CAP=""
GPU_NAME=""

if command -v nvidia-smi &> /dev/null; then
    GPU_NAME=$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -n1)
    COMPUTE_CAP=$(nvidia-smi --query-gpu=compute_cap --format=csv,noheader 2>/dev/null | head -n1 | tr -d '[:space:]')
    GPU_DETECTED=true
    log "[3/8] NVIDIA GPU detected: $GPU_NAME (compute $COMPUTE_CAP)"
elif [ -e /dev/nvidia0 ]; then
    # LXC container with GPU passthrough (nvidia-smi not available inside container)
    GPU_DETECTED=true
    log "[3/8] NVIDIA GPU device detected (/dev/nvidia0) - LXC passthrough"
    if [ -f /usr/lib/x86_64-linux-gnu/libcuda.so ]; then
        COMPUTE_CAP=$(cat /sys/class/nvidia0/device/compute_cap 2>/dev/null || echo "unknown")
        log "  CUDA libraries present at /usr/lib/x86_64-linux-gnu/"
    fi
else
    log "[3/8] No NVIDIA GPU detected. Will install CPU-only version."
fi

# --- CUDA Toolkit Installation (GPU only) ---
if [ "$GPU_DETECTED" = true ]; then
    # Set default CUDA prefix always (used in PATH even on re-runs)
    CUDA_PREFIX="/usr/local/cuda-12.8"
    
    # Check if CUDA 12.8 is already installed
    if [ -d /usr/local/cuda-12.8 ]; then
        log "[3/8] CUDA 12.8 already installed, skipping CUDA setup."
    else
        log "[3/8] Installing CUDA Toolkit 12.8 (required for RTX 50-series / compute 12.0+)..."
        log "  WARNING: This downloads ~3.6GB. This may take a while."
        
        # Add NVIDIA CUDA repository
        wget -q https://developer.download.nvidia.com/compute/cuda/repos/debian12/x86_64/cuda-keyring_1.1-1_all.deb -O /tmp/cuda-keyring.deb
        dpkg -i /tmp/cuda-keyring.deb
        rm /tmp/cuda-keyring.deb
        
        # Install CUDA 12.8 toolkit (minimal install - just nvcc and libraries)
        apt-get update
        apt-get install -y cuda-toolkit-12-8 cuda-nvcc-12-8
        
        # Also install cublas for whisper.cpp
        apt-get install -y cublas-cuda-12
        
        log "  CUDA 12.8 installed successfully."
    fi
    
    # Set CUDA environment (always, both fresh install and re-run)
    export PATH=$CUDA_PREFIX/bin:$PATH
    export LD_LIBRARY_PATH=$CUDA_PREFIX/lib64:/usr/lib/x86_64-linux-gnu:$LD_LIBRARY_PATH
    
    # Verify nvcc works
    if command -v nvcc &> /dev/null; then
        NVCC_VERSION=$(nvcc --version | grep "release" | sed -n 's/.*release \([0-9]\+\.[0-9]\+\).*/\1/p')
        log "  nvcc version: $NVCC_VERSION"
    fi
    log "  CUDA libraries OK - using host-bound driver libraries."
else
    log "[3/8] Skipping CUDA installation (CPU mode)."
fi

# --- Application Directory ---
if [ -d "$APP_DIR" ]; then
    log "[4/8] Existing installation found. Stopping server and updating."
    systemctl stop whisper 2>/dev/null || true
    cd $APP_DIR
    # Backup old build
    mv build build.bak 2>/dev/null || true
else
    log "[4/8] Creating application directory."
    mkdir -p $APP_DIR
    cd $APP_DIR
fi

# --- Clone/Update whisper.cpp ---
log "[5/8] Downloading/Updating whisper.cpp..."
if [ -d "$APP_DIR/.git" ]; then
    log "  Pulling latest changes..."
    cd $APP_DIR && git pull
else
    log "  Cloning whisper.cpp..."
    git clone https://github.com/ggerganov/whisper.cpp.git $APP_DIR
    cd $APP_DIR
fi

# --- Build whisper.cpp ---
log "[6/8] Building whisper.cpp with GPU support..."

# IMPORTANT: The CUDA stubs at /usr/local/cuda-12.8/lib64/stubs contain a fake libcuda.so
# that only works for compilation. At link-time we must use the REAL driver library
# from the host bind-mount at /usr/lib/x86_64-linux-gnu/libcuda.so
BUILD_ARGS="-DGGML_CUDA=ON -DGGML_NATIVE=OFF -DCMAKE_CUDA_ARCHITECTURES=50-virtual;61-virtual;70-virtual;75-virtual;80-virtual;86-real;89-real;120a-real -DCMAKE_EXE_LINKER_FLAGS=-L/usr/lib/x86_64-linux-gnu"
if [ "$GPU_DETECTED" = true ]; then
    BUILD_ARGS="$BUILD_ARGS -DCUDAToolkit_ROOT=/usr/local/cuda-12.8 -DCMAKE_LIBRARY_PATH=/usr/lib/x86_64-linux-gnu -DCUDA_DRIVER_LIBRARY=/usr/lib/x86_64-linux-gnu/libcuda.so"
fi

apt-get install -y patchelf 2>/dev/null || true

rm -rf build
cmake -B build $BUILD_ARGS
cmake --build build -j$(nproc)

# Fix rpath in libggml-cuda.so so it finds the real libcuda.so.1 from host
if [ "$GPU_DETECTED" = true ]; then
    find build -name "libggml-cuda.so*" -exec patchelf --set-rpath /usr/lib/x86_64-linux-gnu:\$ORIGIN {} \; 2>/dev/null || true
fi

# --- Download Model ---
log "[7/8] Downloading whisper model..."
mkdir -p $MODEL_DIR

# Use base.en model (good quality, reasonable size)
MODEL_URL="https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en.bin"
MODEL_FILE="$MODEL_DIR/ggml-base.en.bin"

if [ -f "$MODEL_FILE" ]; then
    log "  Model already exists, skipping download."
else
    log "  Downloading ggml-base.en.bin (141MB)..."
    wget -q -O $MODEL_FILE $MODEL_URL
fi

# --- Systemd Service ---
log "[8/8] Configuring systemd service..."
cat <<EOF > $SERVICE_FILE
[Unit]
Description=whisper.cpp HTTP API Server
After=network.target

[Service]
Type=simple
User=root
WorkingDirectory=$APP_DIR
Environment="PATH=/usr/local/cuda-12.8/bin:/usr/local/cuda/bin:\$PATH"
Environment="LD_LIBRARY_PATH=/usr/local/cuda-12.8/lib64:/usr/lib/x86_64-linux-gnu:\$LD_LIBRARY_PATH"
ExecStart=$APP_DIR/build/bin/whisper-server -m $MODEL_FILE --host 0.0.0.0 --port 8000
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

# --- Enable and Start Service ---
systemctl daemon-reload
systemctl enable whisper
systemctl restart whisper

# --- Verification ---
log ""
log "=== GPU Verification ==="
if [ "$GPU_DETECTED" = true ]; then
    $APP_DIR/build/bin/whisper-cli \
        -m $MODEL_FILE \
        -f /dev/null \
        --no-timestamps \
        2>&1 | grep -E "CUDA|compute|device" | head -5 || true
fi

# --- Done ---
log ""
log "=== Installation Complete ==="
log "whisper.cpp HTTP API is running on http://0.0.0.0:8000"
log ""
log "API Usage:"
log "  curl -k -X POST http://localhost:8000/inference \\"
log "    -F \"file=@audio.wav\" \\"
log "    -F \"language=en\""
log ""
log "Web UI: http://localhost:8000/"
log ""
log "Commands:"
log "  systemctl status whisper  - Check service status"
log "  systemctl restart whisper - Restart service"
log "  journalctl -u whisper -f  - View logs"
