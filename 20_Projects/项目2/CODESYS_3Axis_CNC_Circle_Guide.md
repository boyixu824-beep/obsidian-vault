# CODESYS V3.5 SP17+ (SoftMotion 4.x) 3 轴 XYZ CNC 画圆完整工程与调试指南

> [!IMPORTANT]
> CODESYS 原生 `.project` 文件为专有二进制格式，无法通过纯文本工具直接生成二进制项目文件。本指南与工作区中的所有 `.cnc` / `.st` 源码可直接复制或导入到 CODESYS V3.5 SP17+（SoftMotion 4.x）工程中使用，所有功能块名称与引脚均按 CODESYS 官方 SoftMotion 4.x 规范编写。

---

## 1. 架构总览与文件清单

本方案面向**真实 PLC + EtherCAT / CANopen CiA 402 伺服实轴 + 3 轴正交龙门（XYZ，Z+ 向上抬笔、Z- 向下下刀）**，采用**内建 CNC Program 对象（`Compile mode = SMC_OutQueue`）**完成静态编译与速度前瞻校验，并在周期运动任务中通过 `SMC_Interpolator` -> `SMC_TRAFO_Gantry3` -> `SMC_ControlAxisByPos` 驱动 3 个 `AXIS_REF_SM3` 实轴完成 360° 整圆插补。

### 1.1 工作区文件清单

| 目录 / 文件 | 类型 | 核心职责 |
| :--- | :--- | :--- |
| [CNC_Circle.cnc](file:///E:/ObsidianVault/20_Projects/项目2/CNC_Circle.cnc) | DIN 66025 G 代码 | 定义 3 轴安全抬刀、`X50 Y100` 入刀点、`I50 J0`（圆心 `(100,100)`、半径 `50 mm`）顺时针整圆与回零 |
| [E_CNC_State.st](file:///E:/ObsidianVault/20_Projects/项目2/DUT/E_CNC_State.st) | DUT 枚举 | 16 态主状态机（初始化、上电、Z 先行回零、预定位、CNC 运行、可控停止、Z 抬刀、复位、报错、急停） |
| [E_CNC_Fault.st](file:///E:/ObsidianVault/20_Projects/项目2/DUT/E_CNC_Fault.st) | DUT 枚举 | 细分故障码（急停、总线掉线、6 个方向硬限位、3 轴驱动/FB 错误、回零超时、插补/控制块错误等） |
| [ST_AxisConfig.st](file:///E:/ObsidianVault/20_Projects/项目2/DUT/ST_AxisConfig.st) | DUT 结构体 | 单轴回零坐标、预定位、点动、正常/急停减速度与 Gap 桥接动力学参数 |
| [ST_CNC_HMI_Cmd.st](file:///E:/ObsidianVault/20_Projects/项目2/DUT/ST_CNC_HMI_Cmd.st) | DUT 结构体 | HMI / 上位机操作指令（使能、回零、启动、暂停、停止、复位、倍率 `rOverride`、6 方向点动） |
| [ST_CNC_HMI_Status.st](file:///E:/ObsidianVault/20_Projects/项目2/DUT/ST_CNC_HMI_Status.st) | DUT 结构体 | 状态、故障码、总线/使能/回零标志、实轴与笛卡尔正运动学坐标、插补状态与驱动报错码 |
| [GVL_IO.st](file:///E:/ObsidianVault/20_Projects/项目2/GVL/GVL_IO.st) | GVL 全局变量 | 故障安全常闭（NC）硬限位与急停 DI、物理按钮 DI、状态灯与主轴/画笔使能 DO |
| [GVL_CNC.st](file:///E:/ObsidianVault/20_Projects/项目2/GVL/GVL_CNC.st) | GVL 全局变量 | 插补周期 `c_dwIpoTimeUs`、安全高度 `rSafeZ`、工件偏置、软件限位及 XYZ 轴动力学默认参数 |
| [FB_AxisSafetyCtrl.st](file:///E:/ObsidianVault/20_Projects/项目2/POU/FB_AxisSafetyCtrl.st) | Function Block | 封装单个 `AXIS_REF_SM3` 的总线通信检查、上电、复位、软限位、回零、停止、单轴定位与限位方向互锁点动 |
| [PRG_CNC_Circle.st](file:///E:/ObsidianVault/20_Projects/项目2/POU/PRG_CNC_Circle.st) | Program (主程序) | 优先级安全监控 + 状态机调度 + `SMC_Interpolator` / `SMC_TRAFO_Gantry3` / `SMC_ControlAxisByPos` / `SMC_TRAFOF_Gantry3` 流水线 |

### 1.2 CNC 信号流与保护闭环

```mermaid
flowchart LR
    CNC["CNC_Circle<br/>(Compile mode = SMC_OutQueue<br/>+ Check velocities)"] -->|"ADR(CNC_Circle)"| IPO["SMC_Interpolator<br/>(dwIpoTime = 4000 us<br/>dOverride = 1.0)"]
    IPO -->|"piSetPosition (SMC_POSINFO)"| TRAFO["SMC_TRAFO_Gantry3<br/>(加 rOffsetX/Y/Z)"]
    TRAFO -->|"dx, dy, dz"| CTRL["SMC_ControlAxisByPos x3<br/>(Axis_X, Axis_Y, Axis_Z)"]
    CTRL -->|"bStopIpo (OR 闭环反馈)"| IPO
    CTRL -->|"fSetPosition"| DRV["AXIS_REF_SM3<br/>EtherCAT / CANopen CiA 402"]
    DRV -->|"DriveX/Y/Z"| TRAFOF["SMC_TRAFOF_Gantry3<br/>(正运动学反馈 dx/dy/dz)"]
```

---

## 2. 完整落地步骤说明

### 第 1 步：新建工程与添加必需库
1. 打开 **CODESYS V3.5 SP17 或更高版本**，点击 `File -> New Project -> Standard project`。
2. 选择与你真实 PLC 匹配的 **Device**（需支持 SoftMotion，例如带 SoftMotion CNC 授权的控制器或软 PLC 目标），编程语言选择 **Structured Text (ST)**。
3. 打开左侧设备树 `Application -> Library Manager`，点击 `Add Library` 确认已包含以下库（若使用标准 SoftMotion 设备模板，部分库已自动引用）：
   - `SM3_Basic`（提供 `MC_Power`、`MC_Home`、`MC_Stop`、`MC_Reset`、`MC_MoveAbsolute`、`MC_Jog`、`MC_ReadStatus`、`MC_ReadActualPosition`、`MC_ReadAxisError`、`SMC_CheckAxisCommunication`、`SMC_SetSoftwareLimits`）
   - `SM3_CNC`（提供 `SMC_Interpolator`、`SMC_TRAFO_Gantry3`、`SMC_TRAFOF_Gantry3`、`SMC_ControlAxisByPos`、`SMC_OUTQUEUE`、`SMC_POSINFO`、`SMC_INT_STATUS`、`SMC_INT_VELMODE`、`SMC_ERROR`）
   - `Standard`（提供 `R_TRIG`、`TON`）
   - 现场总线及对应伺服品牌的 SoftMotion 驱动库（如 `IODrvEtherCAT` 与 CiA 402 SoftMotion 驱动包）。

---

### 第 2 步：硬件总线（EtherCAT / CANopen CiA 402）与 3 轴 SoftMotion 配置
1. **添加总线主站与从站**：
   - 在设备树 `Device` 下添加 `EtherCAT Master`（或 `CANopen Manager`），扫描或通过 ESI/EDS 文件添加 X、Y、Z 三个伺服驱动器从站。
   - **关键**：不要把驱动器仅作为普通 IO 从站使用，必须在每个伺服从站下右键 `Add SoftMotion CiA402 Axis`（若为品牌专用驱动则添加对应 SoftMotion 轴），并将 3 个轴分别命名为：
     - `Axis_X`
     - `Axis_Y`
     - `Axis_Z`
   > [!NOTE]
   > `PRG_CNC_Circle` 中直接引用全局轴实例名 `Axis_X`、`Axis_Y`、`Axis_Z`。如果设备树中轴名称不同，必须同步修改 `PRG_CNC_Circle.st` 第 5.2 节与第 5.6 节中的轴名。

2. **核对 CiA 402 PDO 必选映射（推荐使用 CSP 周期同步位置模式）**：

   | 方向 | 对象字典索引 | 名称 | 作用 |
   | :--- | :--- | :--- | :--- |
   | RxPDO (PLC -> 驱动) | `0x6040` | Controlword | 状态机切换（Servo On、Quick Stop、Fault Reset、Homing Start） |
   | RxPDO (PLC -> 驱动) | `0x607A` | Target position | 插补周期目标位置（脉冲/编码器计数） |
   | RxPDO (PLC -> 驱动) | `0x6060` | Modes of operation | 运行模式切换（`8 = CSP`，`6 = Homing`） |
   | TxPDO (驱动 -> PLC) | `0x6041` | Statusword | 驱动器真实使能、报错、回零完成状态反馈 |
   | TxPDO (驱动 -> PLC) | `0x6064` | Position actual value | 编码器实际位置反馈 |
   | TxPDO (驱动 -> PLC) | `0x6061` | Modes of operation display | 当前生效模式反馈 |
   | TxPDO (驱动 -> PLC) | `0x603F` | Error code | 驱动器故障码（映射到 `MC_ReadAxisError.AxisErrorID`） |

3. **机械当量（Scaling / Mapping）标定**：
   打开每个轴的 `General` 与 `Scaling/Mapping` 页面，将工程单位 `[u]` 标定为 **`mm`**：
   - 设电机编码器单圈分辨率为 $P_{rev}$（如 23-bit 编码器为 $8388608\text{ inc/rev}$），减速比为 $i$，丝杠导程（或同步带/齿轮齿条每圈行程）为 $L\text{ [mm/rev]}$：
     $$\text{Increments} = P_{rev} \times i,\qquad \text{Units in application} = L\text{ [mm]}$$
   - 在 `Dynamic Limits` 页设置单轴最大速度 `fSWMaxVelocity`、最大加减速度与加加速度（**必须大于** `GVL_CNC` 与 G 代码中的最大速度/加速度，否则 `SMC_ControlAxisByPos` 会持续触发 `bStopIpo` 报间隙/超速保护）。
   - 若现场某轴安装方向与坐标系相反，在轴配置中勾选方向取反（Invert direction），使 **`Z+` 严格对应向上抬刀/抬笔**。

4. **回零参数（CiA 402 `MC_Home`）配置**：
   - 当前工程使用 `MC_Home`（由伺服驱动器内部执行 CiA 402 回零）。必须在驱动器参数或 EtherCAT Startup Parameters（SDO 初始化）中写入：
     - `0x6098`：Homing method（如负限位+Z相脉冲回零，或原点开关+Z相脉冲回零，需按你的机械开关接法设定）
     - `0x6099:01`：Search switch speed（高速寻开关速度）
     - `0x6099:02`：Search zero speed（低速寻 Z 相/离开开关速度）
     - `0x609A`：Homing acceleration（回零加速度）
     - `0x607C`：Home offset（一般设为 `0`，因为 `PRG_CNC_Circle` 会通过 `MC_Home.Position := stCfg.rHomePos` 将 Z 轴顶部原点设为 `50.0 mm`、XY 设为 `0.0 mm`）
   - **替代方案（若原点开关接在 PLC DI 而非伺服驱动器 DI）**：将 `FB_AxisSafetyCtrl.st` 中的 `fbHome : MC_Home;` 替换为 `SMC_Homing`（传入 `bReferenceSwitch`、`fVelocityFast`、`fVelocitySlow`、`nHomingMode` 等），并在设备树轴配置的 `Homing` 参数页确认一致。

---

### 第 3 步：运动控制任务（Task Configuration）设置
1. 打开 `Application -> Task Configuration`，确认或新建高优先级周期任务（如 `EtherCAT_Task` / `MotionTask`）：
   - **Priority**：设为较高实时优先级（如 `0` 或 `1`）。
   - **Type**：`Cyclic`，周期设为 **`4 ms`**（若你的驱动器支持 `1 ms` 或 `2 ms` 同步周期，可设为 `1 ms` / `2 ms`）。
   - **Watchdog**：建议启用（例如 `Enable` 设为 `TRUE`，Time 设为周期的 2~3 倍，Sensitivity = 1）。
2. 在该任务下添加唯一调用项：`PRG_CNC_Circle`（保证 `FB_AxisSafetyCtrl`、`SMC_Interpolator`、`SMC_TRAFO_Gantry3`、`SMC_ControlAxisByPos`、`SMC_TRAFOF_Gantry3` 全部在同一周期任务中按顺序执行，严禁拆分到不同步的任务）。
3. **关键对齐**：将 `GVL_CNC.st` 中的 `c_dwIpoTimeUs` 设为任务周期的**微秒数**：
   - `4 ms` 任务 -> `c_dwIpoTimeUs := 4000;`
   - `2 ms` 任务 -> `c_dwIpoTimeUs := 2000;`
   - `1 ms` 任务 -> `c_dwIpoTimeUs := 1000;`
   > [!WARNING]
   > 如果硬件总线通信周期与 `c_dwIpoTimeUs` 不一致，实际进给速度与加减速会成比例失真，甚至引发伺服跟随误差过大报警。

---

### 第 4 步：创建内建 CNC Program 对象 `CNC_Circle`
1. 右键 `Application -> Add Object -> CNC Program`，名称严格设为 **`CNC_Circle`**。
2. 在 CNC 编辑器右上角或右键 `Properties -> CNC` 选项卡中设置：
   - **Compile mode**：选择 **`SMC_OutQueue`**（直接编译生成全局 `SMC_OUTQUEUE` 数据结构，无需在 PLC 中写 `SMC_NCInterpreter`）。
   - **Start position**：`X = 0.0`, `Y = 0.0`, `Z = 50.0`（必须与 `GVL_CNC.rStartX/Y` 和 `GVL_CNC.rSafeZ` 完全一致，否则插补开始瞬间会产生位置跳变！）。
   - **Path Preprocessing（路径预处理）**：**务必勾选 `Check velocities`**（不勾选将导致运行时 `SMC_Interpolator` 报错 `1006: SMC_INT_NO_CHECKVELOCITIES`）。
3. 切换到文本编辑模式（Text mode），粘贴 [CNC_Circle.cnc](file:///E:/ObsidianVault/20_Projects/项目2/CNC_Circle.cnc) 的全部内容（支持切回表格视图预览圆轨迹）：
   - `N010 G90`：绝对坐标模式
   - `N020 G17`：XY 工作平面
   - `N030 G99`：圆心参数 `I/J` 为**相对起点增量**模式
   - `N040`~`N070`：在安全高度 `Z=50` 移至圆弧切入点 `(50, 100)`，快速降至 `Z=10`，再以 `F15 mm/s` 垂直下刀至 `Z=0`
   - `N080 G02 X50 Y100 I50 J0 F30 E150 E-150`：起点 `(50,100)`、终点 `(50,100)`、圆心增量 `I50 J0`（即圆心 `(100,100)`，半径 `50 mm`），以 `30 mm/s` 顺时针画 360° 整圆
   - `N090`~`N110`：抬刀至 `Z=10` -> `Z=50` 安全高度 -> 返回待机点 `(0, 0, 50)`

> **扩展说明（若未来需要运行时动态改圆心/半径）**：
> 当前使用 `Compile mode = SMC_OutQueue` 属于静态编译路径。如果后续需要 HMI 在线修改半径或圆心坐标，可将 `CNC_Circle` 的 Compile mode 改为 `SMC_CNC_REF`（在 G 代码中用 `$var$` 变量），并在低优先级任务中串接 `SMC_NCInterpreter` -> `SMC_CheckVelocities`，再将 `checkVelocities.poqDataOut` 传入 `SMC_Interpolator.poqDataIn`。

---

### 第 5 步：导入 DUT、GVL、POU 源码与硬件 I/O 映射
1. 按顺序在 `Application` 中添加对象并粘贴对应文件源码：
   - **DUT**：`E_CNC_State`、`E_CNC_Fault`、`ST_AxisConfig`、`ST_CNC_HMI_Cmd`、`ST_CNC_HMI_Status`
   - **GVL**：`GVL_IO`、`GVL_CNC`
   - **POU**：`FB_AxisSafetyCtrl`（Function Block）、`PRG_CNC_Circle`（Program）
2. 在物理数字量输入/输出模块（EtherCAT DI/DO 端子）的 `I/O Mapping` 中绑定 `GVL_IO` 变量：
   - **故障安全常闭（NC）原则**：`bDI_EStop_NC` 及 6 个限位 `bDI_*_Lim*_NC` 在正常未触发时必须为 `TRUE`（24V 闭合），断线/触发/未映射时均为 `FALSE`。程序启动默认值为 `FALSE`，防止未接线时误认为安全。
   - **硬接线安全红线**：PLC 软件急停（`ST_ESTOP`）仅做运动层受控减速与软件去使能；**真实设备必须由独立双通道安全继电器直接切断伺服驱动器的 STO（Safe Torque Off）或主接触器**，不能仅依赖 PLC 程序停机。
   - `bDO_ToolEnable` 仅在 `ST_CNC_RUN`、非暂停、无急停无限位、且 `Z <= GVL_CNC.rWorkZThreshold`（默认 `1.0 mm`）时输出 `TRUE`，可用于控制画笔气缸下压、点胶阀或主轴。

---

### 第 6 步：可视化与轨迹监控配置
1. 在 `Application` 添加 `Visualization` 对象（或 Trace）：
   - 绑定控制按钮/指示灯到 `GVL_CNC.stCmd.*` 与 `GVL_CNC.stStatus.*`。
   - **轨迹监控**：
     - 可直接使用 SoftMotion 内置可视化模板 `SMC_VISU_Gantry3` 关联 `PRG_CNC_Circle.fbTrafoFGantry3`，或使用 CODESYS `Trace` 采集 `GVL_CNC.stStatus.rCartPosX` 与 `rCartPosY` 绘制 XY 散点/XY 图表验证圆度。
   - 如需在可视化界面直接调节 `rOverride`，建议设置滑块范围为 `0.0` ~ `1.5`（对应 `0%` ~ `150%`）。

---

### 第 7 步：真实硬件分阶段安全调试清单（按序执行，不可跳步）

1. **阶段 1：仅上控制电、电机脱开机械负载（或虚轴/半联轴器测试）**
   - 确认 EtherCAT / CANopen 进入 `OP` 状态，观察 `GVL_CNC.stStatus.bBusReady = TRUE`，`eState` 从 `ST_INIT` 变为 `ST_DISABLED`。
   - 逐一手动按压急停按钮与 6 个限位开关，核对 `GVL_IO` 对应 NC 变量在触发时变为 `FALSE`，状态机立即切入 `ST_ESTOP` / `ST_ERROR` 并锁定对应 `eFault`。
   - 点动方向核对：给 `bServoEnable := TRUE` 后在 `ST_WAIT_HOME` 状态下低速点动 `bJogXPos/Neg`、`bJogYPos/Neg`、`bJogZPos/Neg`，确认物理运动方向与坐标正方向（尤其 `Z+` 向上）完全一致。

2. **阶段 2：限位脱困与急停复位逻辑验证**
   - 手动触发某轴限位开关 -> 确认进入 `ST_ERROR` 并报对应 `FAULT_HW_LIMIT_*` -> 确认向限位同方向点动被禁止，**按 `bReset` 后在 `bLimitRecoveryAllowed = TRUE` 下仅允许反方向点动脱困**，脱开开关后再按 `bReset` 恢复正常状态。
   - 触发急停 -> 确认 `ST_ESTOP` 先执行受控急减速并在 `500 ms` 内切断使能（保护 Z 轴抱闸） -> 旋起急停并按 `bReset` -> 确认按 `bRequireRehomeAfterEStop` 要求重新回零。

3. **阶段 3：Z 轴先行回零验证**
   - 触发 `bHome` 脉冲 -> 确认系统先执行 `ST_HOME_Z`（Z 轴先回安全顶部 `50.0 mm`），Z 回零完成后再执行 `ST_HOME_XY`，最终进入 `ST_READY`。

4. **阶段 4：抬高 Z 轴空跑 + 低倍率试画圆**
   - 将工件移走，或在 `GVL_CNC` 中临时设 `rOffsetZ := 20.0`（把整套路径整体抬高 20 mm 悬空运行），设置 `GVL_CNC.stCmd.rOverride := 0.2`（20% 倍率）。
   - 触发 `bStart`，核对运行顺序：`ST_PREPOS_Z`（Z 先到位） -> `ST_PREPOS_XY`（XY 到 `(0,0)`） -> `ST_CNC_RUN` -> `ST_DONE` -> 回到 `ST_READY`。
   - 测试运行中按 `bPause`（平滑暂停/恢复）与 `bStop`（沿路径快速减速后先回 `ST_RETRACT_Z` 抬刀至安全高度）。

5. **阶段 5：全速正式画圆**
   - 恢复 `rOffsetZ := 0.0`（或实际标定后的工件零点偏置），将 `rOverride := 1.0`，安装画笔/刀具完成实际画圆加工，通过 Trace 检查圆度与接刀点平滑度。

---

## 3. 常见报警码与避坑排查表

| 现象 / 报警码 | 常见原因 | 解决方案 |
| :--- | :--- | :--- |
| **`1006: SMC_INT_NO_CHECKVELOCITIES`** | CNC 对象未勾选 `Check velocities`，或离线修改队列后未经过速度检查 | 打开 `CNC_Circle` 属性 -> `CNC` 选项卡 -> 勾选 `Check velocities` 后重新编译下载 |
| **`11: SMC_DI_HWLIMITS_EXCEEDED`** | 触发硬限位后仍试图向限位方向运动 | 使用 `FB_AxisSafetyCtrl` 的方向互锁点动向**反方向**移出限位，再复位 |
| **`10: SMC_DI_SWLIMITS_EXCEEDED`** | `GVL_CNC.rSWLim*` 范围小于运动轨迹（圆弧边界或回零点超出软限位） | 本例画圆范围 X/Y 为 `[0, 150]`，Z 为 `[0, 50]`，确保软限位留有余量（当前默认 X/Y `[-2, 220]`、Z `[-5, 60]`） |
| **实际进给速度慢 60 倍（如几乎不动）** | 误将 CNC 常用 `mm/min` 当成 CODESYS 单位 | CODESYS DIN 66025 的 `F`/`FF` 单位为 **`[u/s]`（即 `mm/s`）**；`1800 mm/min` 应写为 `F30` |
| **倍率调节无效或快 100 倍** | 将 `dOverride` 当成百分比 `100.0` 传入 | `SMC_Interpolator.dOverride` 为倍率系数，**`1.0` = 100%**，`0.2` = 20% |
| **运动速度与周期严重不符** | `dwIpoTime` 填成毫秒（如 `4`）而非微秒 | `SMC_Interpolator.dwIpoTime` 单位为 **微秒（µs）**，4 ms 任务必须填 `4000` |
| **触发 `MC_Stop` 后无法启动新运动** | `MC_Stop.Execute` 一直保持 `TRUE`，轴锁死在 `Stopping` 状态 | `PRG_CNC_Circle` 已在 `Done` 后自动拉低 `bStopCmd`；切勿将 `bStopCmd` 常置 `TRUE` |
| **画圆卡顿或 `bStopIpo` 频繁置位** | `SMC_ControlAxisByPos` 检测到目标位置跳变或超速（`fSWMaxVelocity` 过小） | 1）检查 CNC Start Position 是否与 `ST_PREPOS_*` 一致；2）确认轴 `Dynamic Limits` 大于 G 代码 `F`/`E`；3）确认程序在唯一同步周期任务中运行 |

---

## 4. 不确定项与现场待确认清单（默认假设对照）

由于无法直接读取你的现场硬件图纸、机械参数与驱动器配置，代码中以下关键参数均采用**保守工程默认值**；上线前**必须与你的现场实际一一核对**：

| 序号 | 不确定项 | 程序当前默认假设 | 现场确认与修改位置 |
| :---: | :--- | :--- | :--- |
| 1 | **硬件总线与伺服驱动型号** | EtherCAT / CANopen 标准 CiA 402 驱动，CSP 模式，轴实例名 `Axis_X` / `Axis_Y` / `Axis_Z` | 若品牌为非标准 CiA 402 或轴名称不同，需修改设备树映射及 [PRG_CNC_Circle.st](file:///E:/ObsidianVault/20_Projects/项目2/POU/PRG_CNC_Circle.st) 轴名 |
| 2 | **运动任务周期** | 周期任务为 **4 ms**（`c_dwIpoTimeUs := 4000`） | 若改为 1 ms 或 2 ms 任务，必须同步修改 [GVL_CNC.st](file:///E:/ObsidianVault/20_Projects/项目2/GVL/GVL_CNC.st) 的 `c_dwIpoTimeUs` |
| 3 | **机械导程 / 电子齿轮比与正方向** | 1 工程单位 = `1 mm`，且 **`Z+` 为向上抬刀**、`Z=0` 为工作表面 | 在 CODESYS 轴配置 `Scaling/Mapping` 与方向取反中校准；若 `Z-` 才是向上，必须反转轴方向与 `rSafeZ` |
| 4 | **回零方式与开关接线** | 使用驱动器内部 CiA 402 回零（`MC_Home`），且 Z 轴顶部机械原点对应 `50.0 mm` | 若原点开关接在 PLC DI 而非驱动器，需把 [FB_AxisSafetyCtrl.st](file:///E:/ObsidianVault/20_Projects/项目2/POU/FB_AxisSafetyCtrl.st) 的 `MC_Home` 替换为 `SMC_Homing`；按机械位置修改 `stCfgX/Y/Z.rHomePos` |
| 5 | **限位开关与急停电气逻辑** | 全部采用 **故障安全常闭（NC）** 接法（正常为 `TRUE`，触发/断线为 `FALSE`） | 若现场是常开（NO）开关，需改硬件或调整 `FB_AxisSafetyCtrl` 与 `PRG_CNC_Circle` 极性（建议改为 NC 接线） |
| 6 | **回零期间是否会压到硬限位** | `bIgnoreHWLimitsDuringHoming := FALSE`（限位与回零开关独立） | 若现场用正/负限位开关兼作回零原点开关，需先核对机械缓冲行程再决定是否临时置 `TRUE` |
| 7 | **画圆几何尺寸与坐标系原点** | 圆心 `(100, 100)`、半径 `50 mm`（范围 X/Y `[50,150]`），安全高度 `Z=50 mm` | 在 [CNC_Circle.cnc](file:///E:/ObsidianVault/20_Projects/项目2/CNC_Circle.cnc) 与 [GVL_CNC.st](file:///E:/ObsidianVault/20_Projects/项目2/GVL/GVL_CNC.st) 的 `rSWLim*` / `rOffset*` 中按实际行程修改 |
| 8 | **画笔 / 刀具 / 主轴控制方式** | 由 `GVL_IO.bDO_ToolEnable` 在 `Z <= 1.0 mm` 时输出使能 | 根据实际执行机构（气缸笔/主轴/点胶阀）修改 `rWorkZThreshold` 或增加起弧/落笔延时 |
| 9 | **实际负载加减速能力** | 进给 `30 mm/s`、加速度 `150 mm/s²`、Z 轴更保守（`15~20 mm/s`） | 根据伺服电机额定扭矩与机械刚性微调 `CNC_Circle.cnc` 的 `F/E` 与 `GVL_CNC.st` 的 `stCfg*` |
