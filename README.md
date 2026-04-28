# Whisper-STT Server

A production-ready whisper.cpp server for Speech-to-Text transcription, optimized for LXC containers with GPU passthrough and support for the latest NVIDIA GPU architectures.

## 🚀 Quick Start

```bash
sudo bash system_install.sh
```

See [QUICK_START.md](QUICK_START.md) for detailed instructions.

## ✨ Features

- ⚡ **GPU Acceleration** — whisper.cpp with CUDA support for real-time transcription
- 🎯 **Multiple Model Sizes** — tiny, base, small, medium, large (auto-downloaded)
- 🐳 **LXC Optimized** — Intelligent CUDA detection for GPU passthrough
- ⚙️ **Modern GPU Support** — Auto-detects RTX 50/40/30-series (Blackwell/Ada/Ampere)
- 📊 **Production Ready** — Systemd service, HTTP API, and web UI

## 🎮 Supported GPU Architectures

| GPU Series | Architecture | Compute Cap | CUDA Required |
|------------|--------------|-------------|---------------|
| RTX 50-series | Blackwell | sm_120 | 12.8+ ✅ |
| RTX 40-series | Ada Lovelace | sm_89 | 12.4+ ✅ |
| H100 | Hopper | sm_90 | 12.4+ ✅ |
| RTX 30-series | Ampere | sm_86 | 11.8+ ✅ |
| RTX 20-series | Turing | sm_75 | 11.8+ ✅ |
| GTX 10-series | Pascal | sm_61 | 11.8+ ✅ |

## 🔧 System Requirements

- **OS**: Debian 11+ (Trixie/Bookworm)
- **Container**: LXC with GPU passthrough (or bare-metal)
- **GPU**: NVIDIA GPU with CUDA support
- **RAM**: 4GB minimum (8GB recommended)
- **Disk**: 12GB free space (CUDA toolkit ~5GB + build temp space ~3-4GB + models)
- **Driver**: NVIDIA driver installed (for LXC: use `--no-kernel-module`)

## 📦 What's Included

- `system_install.sh` — Automated installation script
- `README.md` — This documentation
- `QUICK_START.md` — Quick reference guide
- `LXC_GPU_INSTALLATION.md` — Detailed LXC GPU passthrough guide

## 🎯 API Endpoint

### POST /inference

Transcribe an audio file to text.

**Parameters:**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `file` | file | Yes | Audio file (wav, mp3, flac, ogg) |
| `language` | string | No | Language code (default: auto-detect) |
| `task` | string | No | `transcribe` (default) or `translate` |
| `output` | string | No | Output format: `json` (default), `txt`, `srt`, `vtt` |

**Example Request:**

```bash
curl -k -X POST http://localhost:8000/inference \
  -F "file=@audio.wav" \
  -F "language=en"
```

**Response:**

```json
{
  "text": " And so my fellow Americans, ask not what your country can do for you, ask what you can do for your country."
}
```

### GET /health

Health check endpoint.

```bash
curl http://localhost:8000/health
```

## 🌐 Web UI

Open http://localhost:8000/ in your browser for an interactive web interface to test transcription.

## 🔧 Commands

```bash
# Check service status
systemctl status whisper

# View logs
journalctl -u whisper -f

# Restart service
systemctl restart whisper

# Stop service
systemctl stop whisper
```

## 📁 Model Information

The installer downloads `ggml-base.en.bin` by default (~141MB), optimized for English transcription.

Additional models can be downloaded manually:

| Model | Size | Languages | Quality |
|-------|------|-----------|---------|
| tiny | 75MB | 99+ | Baseline |
| base | 141MB | 99+ | Good |
| small | 465MB | 99+ | Better |
| medium | 1.5GB | 99+ | Best |

Download from: https://huggingface.co/ggerganov/whisper.cpp/tree/main

## ⚠️ Important Notes

### CUDA 12.8 Requirement for RTX 50-series

The RTX 50-series (Blackwell, compute 12.0) requires CUDA Toolkit 12.8. The installer will automatically download and install it (~3.6GB).

### LXC GPU Passthrough

For LXC containers, you need to configure GPU passthrough on the Proxmox host:

```
# Add to /etc/pve/lxc/<vmid>.conf:
lxc.mount.entry: /dev/nvidia0 dev/nvidia0 none bind,create=file 0 0
lxc.mount.entry: /dev/nvidiactl dev/nvidiactl none bind,create=file 0 0
lxc.mount.entry: /dev/nvidia-uvm dev/nvidia-uvm none bind,create=file 0 0
lxc.mount.entry: /dev/nvidia-uvm-tools dev/nvidia-uvm-tools none bind,create=file 0 0
lxc.cgroup2.devices.allow: c 195:* rwm
lxc.cgroup2.devices.allow: c 236:* rwm
lxc.cgroup2.devices.allow: c 511:* rwm
```

See [LXC_GPU_INSTALLATION.md](LXC_GPU_INSTALLATION.md) for detailed instructions.

## 📜 License

MIT License — uses [whisper.cpp](https://github.com/ggerganov/whisper.cpp) by Georgi Gerganov.
