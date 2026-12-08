# `apps/hw-inspector` — RG351P 硬件全检仪（LÖVE 11.5 / `480×320`）

这是一个基于 **LÖVE 11.5（Lua）** 编写的掌机硬件验证与极简系统基线应用，原生按照 **RG351P `480×320`（3:2）** 分辨率点对点设计，既可在 **Mac mini 上直接运行预览**，也可在脱离 EmuELEC 后的 **ArkOS / 极简 Linux KMSDRM** 上裸跑。

## 四大检测面板（按 `L1` / `R1` 或键盘 `[` / `]`、`1`–`4` 切换）

1. **`1:SYS`（SoC / 内存 / 电池 / 帧时间）**：调用 [`../../rg-system/rg351p/hw-probe.sh`](../../rg-system/rg351p/hw-probe.sh) 采集设备树型号、CPU 温度、1 GB DDR3L 内存占用、RK817 电池电量/电压、DRM 分辨率、`lsusb` 与实时 60 fps 帧时间波形；按 `A`（或 `Z`）即时重采。
2. **`2:PAD`（16 键与双摇杆 / 马达全检）**：逐一点亮十字键、ABXY、L1/L2/R1/R2、L3/R3、SELECT/START（按满 `16/16` 即证明手柄与内部 `GL850G` USB Hub 100% 正常），绘制左右摇杆死区/圆度轨迹；按 `X`（或 `C`）触发震动马达脉冲测试。
3. **`3:AV`（RK817 左右声道与 3:2 / 2×GBA 屏测）**：按 `A`（或 `Z`）依次播放左声道 440 Hz → 右声道 660 Hz → 双声道和弦；按 `Y`（或 `V`）循环全屏 `480×320` 像素网格、`240×160` 2× GBA 网格、彩条及 RGBW 坏点测试图。
4. **`4:NET`（网卡连通性与 UniStore 解析）**：展示 `wlan0` / `eth0` / `usb0` IP 地址、SSH 登录提示，并实时读取解析 [`../../registry/store.unistore.json`](../../registry/store.unistore.json) 验证掌机端商店解析能力。

## 立即运行

- **在 Mac mini 本地运行（已验证 `LOVE 11.5`）**：
  ```bash
  sh rg-system/rg351p/hw-probe.sh /tmp/portable-hw-report.json
  love apps/hw-inspector
  ```
- **在 RG351P（ArkOS / 极简 Linux）运行**：
  - 将 `apps/hw-inspector` 与 `Portable-HW-Inspector.sh` 放入 TF 卡 `/roms/ports/` 在 Ports 菜单启动；
  - 或在主机执行 `sudo sh rg-system/rg351p/minimal-boot.sh --enable` 开机绕过 EmulationStation 直入 KMSDRM 裸屏全检。
