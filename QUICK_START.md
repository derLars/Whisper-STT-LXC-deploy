# Quick Start — Whisper-STT Server

## One-Line Install

```bash
sudo bash system_install.sh
```

That's it. The script will:
1. Install all dependencies
2. Set up CUDA 12.8 (if GPU detected)
3. Build whisper.cpp with GPU support
4. Download the base.en model
5. Start the HTTP API server on port 8000

## Test Transcription

```bash
# Transcribe an audio file
curl -k -X POST http://localhost:8000/inference \
  -F "file=@your_audio.wav" \
  -F "language=en"

# From remote machine (replace IP)
curl -k -X POST http://192.168.1.87:8000/inference \
  -F "file@your_audio.wav" \
  -F "language=en"
```

## Web UI

Open http://localhost:8000/ or http://YOUR_CONTAINER_IP:8000/ for an interactive interface.

## Service Management

```bash
# Check status
systemctl status whisper

# View live logs
journalctl -u whisper -f

# Restart
systemctl restart whisper

# Stop
systemctl stop whisper
```

## Model Location

Default model: `/opt/whisper-models/ggml-base.en.bin`

To use a different model, edit `/etc/systemd/system/whisper.service` and change the `-m` parameter, then restart.

## Common Issues

### "CUDA not found" during build

Make sure GPU passthrough is configured in your LXC container. See LXC_GPU_INSTALLATION.md.

### Service won't start

```bash
# Check logs
journalctl -u whisper -e

# Verify GPU is accessible
ls -la /dev/nvidia*
```

### Slow transcription

Make sure the GPU is being used. Check logs for "CUDA0" or "use gpu = 1".
