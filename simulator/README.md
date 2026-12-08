# `simulator/` — RG351P 三层硬件与系统仿真套件

本目录提供与 **Anbernic RG351P（`RK3326` 4 核 ARM64 · `1 GB` RAM · `480×320` 3:2 屏幕 · `OpenSimHardware` USB 手柄 · `RK817` 电源/声卡 · `RTL8188EU` 网卡）** 对齐的三层虚拟硬件与系统测试环境，让团队成员无需实体机即可完成 UI、系统脚本、内存上限、手柄注入和异常故障回归测试。

> 详尽原理与仿真边界分析见 [`../docs/rg351p-simulator-and-vm-testing.md`](../docs/rg351p-simulator-and-vm-testing.md)。

---

## 快速选择适合你的模式

| 仿真模式 | 入口文件 | 启动速度 | 适合验证的内容 |
|---|---|---|---|
| **Tier A · 桌面硬件孪生（零虚拟机）** | [`simctl.py`](simctl.py) | `< 0.5 秒` | 虚拟化 `procfs/sysfs`、`480×320`/`960×640` LÖVE 界面、低电量/过热/1GB 内存吃紧/插拔网卡故障注入 |
| **Tier B · QEMU ARM64 `KMSDRM` 全系统虚拟机** | [`qemu/rg351p-vm.sh`](qemu/rg351p-vm.sh) | ~15 秒 | 真实 ARM64 Linux 内核、`1024 MiB` 内存、`virtio-gpu 480×320` `/dev/dri/card0`、`systemd` 直启测试、`/dev/uinput` 虚拟手柄 |
| **Tier C · `linux/arm64` 1GB 刚性内存容器** | [`container/compose.yaml`](container/compose.yaml) | ~2 秒 | 严格锁死 `mem_limit: 1024m`（无 Swap）防 OOM、`Xvfb 480x320x24` 无头截屏与 CI 自动化验收 |

---

## Tier A：桌面硬件孪生 + 故障注入（立刻可用）

```bash
# 1. 初始化虚拟 RG351P 硬件树（/tmp/portable-rg351p-sim）
python3 simulator/simctl.py init

# 2. 2× 整数放大（960×640 窗口渲染 480×320 逻辑画布）启动硬件全检仪
python3 simulator/simctl.py run apps/hw-inspector --scale 2

# 3. 实时注入故障场景：低电量 5% + 79℃ 高温 + 剩 64MiB 内存 + 拔掉网卡
python3 simulator/simctl.py set --battery 5 --voltage-mv 3390 --temp-c 79 --mem-avail-mib 64 --net offline
python3 simulator/simctl.py run apps/hw-inspector --scale 2

# 4. 切回 Mac mini USB-C 有线网卡联调状态
python3 simulator/simctl.py set --battery 95 --status Full --net usb-eth

# 5. 一键运行 4 组自动化硬件回归矩阵（含实跑 LÖVE 11.5 自检）
python3 simulator/simctl.py test-matrix
```

---

## Tier B：QEMU `aarch64` KMSDRM 虚拟机 + `/dev/uinput` 虚拟手柄

```bash
# 1. 检查宿主机环境（macOS Apple Silicon 支持 HVF 硬加速，需先 brew install qemu）
./simulator/qemu/rg351p-vm.sh doctor

# 2. 拉取 Debian 12 ARM64 底座镜像并生成 8G 虚拟 TF 卡与 cloud-init 配置盘（用户名/密码：ark/ark）
./simulator/qemu/rg351p-vm.sh init

# 3. 以 4 核 ARM64 + 1024 MiB RAM + 480×320 virtio-gpu 启动虚拟机
./simulator/qemu/rg351p-vm.sh up

# 4. 另开终端 SSH 登录，或通过 HTTP 向虚拟机内核注入真实手柄按键！
./simulator/qemu/rg351p-vm.sh ssh
curl -s http://127.0.0.1:18352/health
curl -s -X POST http://127.0.0.1:18352/v1/input \
  -H 'Content-Type: application/json' \
  -d '{"events":[{"button":"right","down":true,"holdMs":100},{"axis":"lx","value":0.8},{"waitMs":200},{"axis":"lx","value":0}]}'
```

在虚拟机内部 `/workspace` 已通过 9p 实时挂载本仓库，可直接测试：
```bash
sudo sh /workspace/rg-system/rg351p/minimal-boot.sh --enable
```

---

## Tier C：ARM64 1 GB 内存锁死容器沙箱（OrbStack / Docker）

```bash
# 启动 OrbStack / Docker 后执行（锁死 1024m 内存 + 0 swap）
docker compose -f simulator/container/compose.yaml run --rm rg351p selftest

# 或截取真实 480×320 Xvfb 渲染 PNG 截图
docker compose -f simulator/container/compose.yaml run --rm rg351p screenshot /workspace/tmp/sim-480x320.png
```
