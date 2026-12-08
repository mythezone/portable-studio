# RG351P 硬件虚拟化与三层系统仿真测试指南

> **核心回答**：**有，但要“分层仿真”。** 开源虚拟化工具（QEMU）官方并没有做到瑞芯微 `RK3326` 芯片物理寄存器级的机器模型（因此不能把一张原版 `ArkOS_RG351P.img` SD 卡原封不动丢进 QEMU 直接启动）；但因为 Linux 掌机上的 `systemd`、DRM/KMS 显示（`/dev/dri/card0`）、SDL2/LÖVE、ALSA 声卡、`/dev/uinput` 手柄输入以及硬件 `sysfs/procfs` 探针全部建立在 **Linux 标准内核抽象** 之上，我们通过仓库内建的 **`simulator/` 三层仿真套件**，已经可以在 Mac mini（以及 CI）上 95%+ 还原 RG351P 的系统行为、内存红线与硬件故障！

---

## 1. 能仿真什么，哪些必须留给实体机？

| 硬件/系统维度 | 能否在 Mac / CI 仿真 | 使用的仓库仿真层 | 说明与边界 |
|---|---|---|---|
| **ARM64 4 核 + `1024 MiB` 内存 OOM 红线** | ✅ **完全可仿真** | Tier B (QEMU `-smp 4 -m 1024`) & Tier C (容器 `mem_limit: 1024m`, `memswap_limit: 1024m`) | 可真实复现 1 GB DDR3L 下启动浏览器或大模型工具导致的 OOM 杀进程 |
| **`480×320` (3:2) DRM/KMS 裸屏渲染 & `2×` 整数缩放** | ✅ **完全可仿真** | Tier A (`simctl.py`) + Tier B (`virtio-gpu-pci,xres=480,yres=320`) + Tier C (`Xvfb 480x320x24`) | 包括 `minimal-boot.sh` 关闭桌面后通过 `tty1` + `SDL_VIDEODRIVER=kmsdrm` 全屏拉起 LÖVE 11.5 |
| **16 键物理手柄 + 双摇杆驱动 (`OpenSimHardware OSH PB Controller`)** | ✅ **可内核级仿真** | Tier B 内核 `/dev/uinput` 守护进程 [`uinput_rg351p_pad.py`](../simulator/guest/uinput_rg351p_pad.py) | 虚拟设备 USB ID 精准伪装为 `1209:3100`，支持 HTTP API 自动按压注入，供 Agent 自动化测试游戏 |
| **`RK817` 电量/电压、CPU 温度、背光、网卡插拔** | ✅ **可故障注入仿真** | Tier A/B/C 共用 [`simctl.py`](../simulator/simctl.py) + `PORTABLE_SYSFS_ROOT` | 支持一键制造“电量 5% + 79℃ 高温 + 剩 64MiB 内存 + 拔掉 Wi-Fi 网卡”测试异常提示 |
| **`elida,kd35t133` MIPI 屏幕物理时序 / PWM 马达震感 / `GL850G` USB 供电压降 / 真实 `RTL8188EU` 射频漫游** | ❌ **不可完全仿真** | 需实体 RG351P + [`apps/hw-inspector`](../apps/hw-inspector/README.md) 实跑终验 | 硬件排线、物理功耗掉压与无线抗干扰必须最终在真机跑一遍验收卡 |

---

## 2. 三层仿真套件对比

| 维度 | Tier A：桌面硬件孪生 (`simctl.py`) | Tier B：QEMU `aarch64` KMSDRM VM (`rg351p-vm.sh`) | Tier C：ARM64 1GB 容器 (`container/`) |
|---|---|---|---|
| **底层技术** | 虚拟 `procfs/sysfs` + 宿主机原生 `LOVE 11.5` | `qemu-system-aarch64` (`hvf`/`kvm`) + Debian 12 ARM64 + `virtio-gpu` + `/dev/uinput` | OrbStack/Docker `linux/arm64` + 内存硬锁 `1024m` + `Xvfb` |
| **启动耗时** | **`< 0.5 秒`** | 约 15 秒（首次 `init` 需下载约 300MB 镜像） | ~2 秒（首次需 build 镜像） |
| **日常开发角色** | **90% 日常写代码、改 UI、测低电量/高温/断网分支** | **测 `systemd`、`minimal-boot.sh`、`KMSDRM` 裸屏、`/dev/uinput` 手柄注入与 SSH 推包** | **测 1 GB 内存溢出极限与 CI 无头截图** |
| **额外安装依赖** | 无（Mac mini 已装 `LOVE 11.5` 与 `python3`） | `brew install qemu` | 启动本机已安装的 OrbStack (`open -a OrbStack`) |

---

## 3. 实战操作演示

### 3.1 零虚拟机瞬时硬件孪生 & 故障注入（推荐每天用）

```bash
# 1. 初始化并按 2×（960×640）窗口启动硬件全检仪（模拟 RK3326 Linux 环境）
python3 simulator/simctl.py init
python3 simulator/simctl.py run apps/hw-inspector --scale 2

# 2. 模拟异常工况：低电量 5% + 高温 79℃ + 可用内存仅剩 64MiB + 断网
python3 simulator/simctl.py set --battery 5 --voltage-mv 3390 --temp-c 79 --mem-avail-mib 64 --net offline
python3 simulator/simctl.py probe

# 3. 一键跑完 4 个标准场景（Wi-Fi 正常 / 低电断网 / 高温低内存 / USB-C 有线网直连）并实机进程自检
python3 simulator/simctl.py test-matrix
```

### 3.2 QEMU `aarch64` 全系统虚拟机（测试真 Linux 内核、KMSDRM 与虚拟手柄）

1. 检查并初始化（在 Apple Silicon Mac mini 上会自动启用 `accel=hvf` 硬加速）：
   ```bash
   ./simulator/qemu/rg351p-vm.sh doctor
   ./simulator/qemu/rg351p-vm.sh init
   ./simulator/qemu/rg351p-vm.sh up
   ```
2. 虚拟机开机后，宿主机上直接获得三个本地调试端口：
   - **SSH 登录虚拟机**：`./simulator/qemu/rg351p-vm.sh ssh`（用户名/密码：`ark` / `ark`，与 ArkOS 一致）；
   - **HTTP 注入物理手柄按键**（端口 `127.0.0.1:18352`）：
     ```bash
     curl -X POST http://127.0.0.1:18352/v1/input \
       -H 'Content-Type: application/json' \
       -d '{"events":[{"button":"south","down":true,"holdMs":120},{"waitMs":100},{"button":"rightshoulder","down":true,"holdMs":80}]}'
     ```
   - **测试脱离桌面直启服务**：在虚拟机 SSH 里运行 `sudo sh /workspace/rg-system/rg351p/minimal-boot.sh --enable`，即可在虚拟 `480×320` `virtio-gpu` 上验收 `tty1` KMSDRM 全屏启动链路！

### 3.3 OrbStack / Docker 1 GB 内存压测沙箱

```bash
# 如未启动 OrbStack，先执行：open -a OrbStack
docker compose -f simulator/container/compose.yaml run --rm rg351p selftest

# 验证无头渲染并保存 480x320 PNG 截图到 tmp/
docker compose -f simulator/container/compose.yaml run --rm rg351p screenshot /workspace/tmp/rg351p-sim.png
```

---

## 4. CI 自动化集成

本仓库 [`.gitlab-ci.yml`](../.gitlab-ci.yml) 的 `validate_registry` 阶段已接入以下回归校验，每次提 PR 都会自动运行：
- `python3 simulator/simctl.py test-matrix --probe-only`（验证 4 种 RG351P 硬件/网络工况下 `hw-probe.sh` 探针逻辑不退化）
- `python3 simulator/guest/uinput_rg351p_pad.py --dry-run`（验证 Linux 64 位 `/dev/uinput` 虚拟手柄 ioctl 报文编码不退化）
