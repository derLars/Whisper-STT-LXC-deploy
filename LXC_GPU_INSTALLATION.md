# LXC GPU Installation Guide

This guide explains how to set up GPU passthrough for NVIDIA GPUs in Proxmox LXC containers.

## Prerequisites

- Proxmox VE 7+ host
- NVIDIA GPU with driver installed on the host
- Container running Debian 11+ (Bookworm recommended)

## Step 1: Identify GPU Devices

On the Proxmox host, identify the GPU devices:

```bash
ls -la /dev/nvidia*
```

You should see:
- `/dev/nvidia0` (or nvidia1, etc. for multiple GPUs)
- `/dev/nvidiactl`
- `/dev/nvidia-uvm`
- `/dev/nvidia-uvm-tools`

## Step 2: Configure Container

### Option A: Add GPU to Existing Container

Edit `/etc/pve/lxc/<vmid>.conf` on the Proxmox host:

```bash
nano /etc/pve/lxc/110.conf
```

Add these lines at the end:

```
# NVIDIA GPU passthrough
lxc.mount.entry: /dev/nvidia0 dev/nvidia0 none bind,create=file 0 0
lxc.mount.entry: /dev/nvidiactl dev/nvidiactl none bind,create=file 0 0
lxc.mount.entry: /dev/nvidia-uvm dev/nvidia-uvm none bind,create=file 0 0
lxc.mount.entry: /dev/nvidia-uvm-tools dev/nvidia-uvm-tools none bind,create=file 0 0
lxc.mount.entry: /dev/nvidia-caps/nvidia-cap1 dev/nvidia-caps/nvidia-cap1 none bind,optional,create=file
lxc.mount.entry: /dev/nvidia-caps/nvidia-cap2 dev/nvidia-caps/nvidia-cap2 none bind,optional,create=file

# Device access (major:minor ranges for nvidia drivers)
lxc.cgroup2.devices.allow: c 195:* rwm
lxc.cgroup2.devices.allow: c 236:* rwm
lxc.cgroup2.devices.allow: c 511:* rwm
```

### Option B: Create New Container with GPU

```bash
# Create container (example with ID 110)
pct create 110 local:vztmpl/debian-12-standard_12.12-1_amd64.tar.zst \
  --hostname whisper-stt \
  --memory 8192 \
  --cores 4 \
  --rootfs local-zfs:subvol-110-disk-0,size=20G \
  --ostype debian \
  --unprivileged 0 \
  --onboot 1 \
  --net0 name=eth0,bridge=vmbr0,type=veth
```

Then add the GPU entries to `/etc/pve/lxc/110.conf` as shown above.

## Step 3: Restart Container

```bash
pct reboot 110
```

## Step 4: Verify GPU Access

Inside the container:

```bash
ls -la /dev/nvidia*
```

You should see the GPU device files.

## Step 5: Install whisper.cpp

```bash
# Inside the container
bash <(curl -s https://raw.githubusercontent.com/derLars/Whisper-STT-LXC-deploy/main/system_install.sh)
```

Or clone and run manually:

```bash
git clone https://github.com/derLars/Whisper-STT-LXC-deploy.git
cd Whisper-STT-LXC-deploy
sudo bash system_install.sh
```

## Troubleshooting

### GPU devices not appearing

1. Check the host: `ls -la /dev/nvidia*`
2. Verify container config: `cat /etc/pve/lxc/<vmid>.conf | grep nvidia`
3. Make sure container is privileged (`unprivileged: 0`)

### Permission denied errors

The container must be **privileged** (`unprivileged: 0`) for GPU passthrough to work properly.

### NVIDIA driver version mismatch

Inside the container, you don't need the full NVIDIA driver — only the **userspace libraries** (`libcuda.so`) which the install script sets up via CUDA Toolkit.

### Multiple GPUs

If you have multiple GPUs and want to passthrough a specific one:

```bash
# Host: check which GPU is which
nvidia-smi

# Use the correct device in container config
lxc.mount.entry: /dev/nvidia1 dev/nvidia1 none bind,create=file 0 0
lxc.mount.entry: /dev/nvidiactl dev/nvidiactl none bind,create=file 0 0
```

## Shared GPU Among Containers

The RTX 5060 Ti (16GB) can be shared across multiple containers. Each container's workload will compete for GPU memory.

For production, consider:
- Dedicated GPU for compute-heavy workloads (whisper.cpp, TTS)
- Shared GPU for lighter workloads
- Or use container resource limits

## Performance Notes

- whisper.cpp on RTX 5060 Ti: ~62ms encode time for tiny model
- Real-time factor (RTF): ~0.01x (10x faster than real-time for tiny model)
- VRAM usage: ~150MB for base model + kv cache
