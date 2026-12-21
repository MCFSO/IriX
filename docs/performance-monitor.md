# 性能监测器（实验室）

IriX 的实验性「性能监测器」用于**不停止、不重启 Java 实例**观察运行中的本机服务器。开关位于「设置 → 实验室」，默认关闭；开启后每个本地实例详情页都会出现「性能」页签（关闭开关会移除页签，不会操作任何服务器进程）。远程实例和 Docker 实例不在此功能范围内，Docker 实例的页签会保留并说明不可用原因。

## 使用

1. 打开「设置 → 实验室」，开启「性能监测器」。
2. 进入任意**本机实例** → 「性能」。
3. 实例处于运行状态时，页面每 2 秒刷新 CPU（占整机逻辑核心容量）、堆内存（已用 / 已提交）、进程 RSS、GC 累计暂停和可用的线程数。
4. 选择 15 / 30 / 60 / 120 秒，点击「开始记录」。JFR 在目标 JVM 内采集，结束后自动用 Rust 聚合 CPU 热点、热点线程、对象分配热点与 GC 摘要；也可以手动「停止并分析」。每次记录落盘为标准 `.jfr` 文件。
5. 历史记录支持重新分析、删除，以及交给外部 JDK Mission Control（JMC）打开。未检测到 JMC 时，内置分析仍然可用；可通过 `PATH` 或 `JMC_HOME` 指定 JMC。

要求：目标实例运行在本机，使用**完整 JDK 14+**（自带 `jcmd` / `jfr` / `jstat`，建议 JDK 17+）。只安装 JRE、JDK 8/11、非 HotSpot JVM（例如 OpenJ9）可能无法使用实时堆/GC 指标或 JFR 分析，界面会展示错误或不可用原因。功能不会修改实例启动参数；若正在运行的 JVM 本身未启用所需能力，不会为了采集而重启它。

## 为什么处理逻辑全部放在 Rust

Flutter UI isolate 只负责界面、计时与发起请求；所有可能耗时或产生大量数据的处理都在新 Rust crate `xmc_perf_monitor` 中完成：

- Windows 原生 API / Linux `/proc` / macOS `ps` 读取进程 CPU 时间与 RSS，并由 Rust 保存相邻采样点计算 CPU 使用率；当实例根 PID 是 `cmd.exe`、shell 脚本或 Oracle `java.exe` shim 时，Rust 从进程树解析出真正加载 JVM 的后代进程；
- 定位目标 JVM 可执行文件旁的 `jcmd`、`jfr`、`jstat`，以无 shell 的独立 argv 启动并设置超时；
- 解析 `jstat -gc` 的表头与数值（按列名，不依赖固定列位置）；
- 调用 `jfr print --json` 后，**在 Rust 中遍历原始 JFR JSON 事件并聚合**为很小的结果：CPU 栈顶帧热点、按线程归因的 CPU/分配热点、对象分配类/位置、GC 暂停、Java 监视器竞争与线程 park、线程/RSS 峰值；
- 创建、列举、删除实例目录中的 `.jfr` 文件，校验文件名/路径与记录时长，启动 JMC/资源管理器。

`PerformanceMonitorService` 每次调用通过 `Isolate.run` 进入短生命周期后台 isolate，再经 `xmc_perf_monitor` 的 `perf_request(op, argsJson)` FFI 调用 Rust。Dart 只做 JSON 信封拆包与轻量模型映射，**不解析 JFR、不解析 jstat、不聚合栈帧**。

## 架构

```text
设置 → 实验室 (SQLite perf_monitor_enabled)
        │
        ▼
InstanceDetailScreen ──「性能」Tab──► InstancePerformanceTab
                                       │ 2s tick / 按钮事件
                                       ▼
                             PerformanceMonitorService
                                       │ Isolate.run（不阻塞 UI isolate）
                                       ▼
                                perf_request FFI
                                       │
                                  xmc_perf_monitor.dll
                     ┌─────────────────┼──────────────────┐
                     ▼                 ▼                  ▼
              jstat -gc → Rust    JFR.start/stop     OS 进程指标
              jstat 输出解析       (目标 JVM 内)      CPU/RSS（Rust）
                     │                 │
                     │                 ▼
                     │        标准 .jfr 记录
                     │                 │
                     │           jfr print --json
                     │                 ▼
                     └──────► Rust 一次性聚合 ──► 精简 JSON
                                                   │
                                                   ▼
                                          Flutter 指标/热点列表
                                                   │
                                                   └─ 可选：外部 JMC 打开 .jfr
```

### FFI 操作（`perf_request`）

| op | 说明 |
|---|---|
| `probe` | 解析进程树中的真实 JVM PID，通过 JDK Attach 读取 `VM.version`，返回定位到的完整 JDK 工具、版本和 `supported` |
| `sample` | 原生 CPU/RSS + `jstat -gc` 堆/GC/元空间；CPU 差值状态保存在 Rust 中 |
| `start_recording` | 以固定的 `profile` 配置启动 JFR（时长 10–600 秒，最大 64 MB，dump-on-exit） |
| `stop_recording` | `jcmd <pid> JFR.stop name=irix-...` |
| `list_recordings` | 仅列出实例记录目录下的 `.jfr` |
| `analyze_recording` | `jfr print --json` → Rust 聚合 → 精简分析 JSON |
| `delete_recording` | 删除实例目录内的指定 `.jfr` |
| `open_in_jmc` / `open_recordings_directory` | 启动外部 JMC 或系统文件管理器 |

所有响应采用 `{"ok":true,"data":...}` 或 `{"ok":false,"code":"...","error":"..."}`；`perf_request` 用 `catch_unwind` 隔离 Rust panic，不会影响目标 Java 进程或启动器其它功能。

## 相关技术

- **JFR（JDK Flight Recorder）**：JDK 内建的低开销事件记录框架。本功能用 `profile` 配置，在目标 JVM 内采集 `jdk.ExecutionSample` / `jdk.NativeMethodSample`、`jdk.ObjectAllocationSample`、`jdk.GarbageCollection`、`jdk.CPULoad` 等事件。
- **JMC（JDK Mission Control）**：分析标准 `.jfr` 的桌面工具。IriX 不捆绑 JMC，只负责产生兼容记录并在检测到 JMC 时用外部程序打开；内置的「热点方法 / 分配热点」是面向快速排障的轻量摘要，不替代 JMC 的完整事件浏览器与时间线。
- 内置分析按**栈顶帧的采样数**统计“自耗时”热点；按样本/分配事件所属线程汇总热点线程；分配优先按 `ObjectAllocationSample.weight` 汇总，若记录中不存在该事件则回退到旧式 `ObjectAllocationInNewTLAB.tlabSize` / `ObjectAllocationOutsideTLAB.allocationSize`（两套事件不重复累计）；GC 优先取 `GarbageCollection.duration`（缺失时回退到 `GCPhasePause`）。`JavaMonitorEnter`（同步锁竞争）与 `ThreadPark`（线程挂起，包含线程池空闲等待）分别展示，不把线程 park 混称为锁竞争。采样结果代表统计热点，不等同于精确调用耗时或完整调用树。

## 借鉴来源与边界

实现未复制或打包第三方二进制/代码。编写时完整解压并查阅了随任务提供的两个源码仓库，具体对照如下：

- **Arthas**
  - `arthas-agent-attach/.../ArthasAgent.java`、`AttachArthasClassloader.java`：运行中 JVM 的动态附加、无需重启即可诊断，以及统一诊断入口。
  - `core/.../command/basic1000/JFRCommand.java`：JFR `start/status/stop/dump` 的完整生命周期、`dumponexit`、`duration`、`maxsize` 及默认上限；本项目用 `jcmd JFR.start/stop` 实现同样的生命周期约束，并对带空格路径按 `jcmd` 参数拼接规则加引号。
  - `core/.../monitor200/DashboardCommand.java`：固定周期采样 CPU/内存/GC/线程的 dashboard 模式、暂停/结束生命周期；对应本项目每 2 秒一次的后台 isolate 采样与页面销毁时取消定时器。
  - `core/.../monitor200/ProfilerCommand.java` 与 `core/.../mcp/.../ProfilerTool.java`：profiler 事件维度、JFR 输出/`jfrsync`、JFR chunk 大小/时长、限流等专业参数；本项目选择 JDK 内置 `profile` 配置以避免绑定本地 profiler 库，并把用户面参数收敛为时长/文件上限。
  - `labs/arthas-jfr-backend/.../JFR*`、`extractor/*`、`util/GCUtil.java`：参考其 JFR 维度/任务归因模型——对象分配采样与旧 TLAB 事件的互斥、CPU 样本按线程/任务聚合、`ThreadPark` 与 monitor 竞争分开统计、GC 等待/暂停分类。本项目在 Rust 中实现较轻量的对应子集：热点方法、按线程归因、分配回退与 GC 摘要。
- **async-profiler**
  - `src/api/one/profiler/Agent.java`、`AsyncProfiler.java`、`src/helper/one/profiler/JfrSync.java`：agent 动态附加、统一命令入口、与 JFR 录制同步启停，以及 profiler 自己接管某类事件时按类别禁用同类内置事件（例如分配类别会同时禁用 ObjectAllocationSample 和旧 TLAB 事件，CPU/锁类别也各有对应禁用列表）的降开销思路；本项目不加载 async-profiler agent，仅借鉴“只采集所需事件并避免重复计数”和录制生命周期处理。
  - `src/flightRecorder.cpp`、`arguments.cpp`、`profiler.cpp`：采样 profiler 的 JFR 写出、chunk 切换、事件限流、每分钟 CPU 负载周期采样、CPU/分配/锁/墙钟事件维度，以及 JFR 与 JMC 兼容的输出约定；本项目直接用 JDK JFR 写出标准 `.jfr`，在 Rust 中解析并聚合，不复制其 JFR writer 或本地采样引擎。
  - `docs/JfrVisualization.md`、`ProfilingModes.md`、`ProfilerOptions.md`：JFR 与 JMC 的兼容边界、CPU/分配采样口径、JFR chunk/限流/`jfrsync` 开销选项；对应本项目的分析口径说明与不将采样结果夸大为完整调用树/锁竞争的文案。

参考仓库均为 Apache-2.0；本项目未复制其源代码、资源或二进制，也未引入 Arthas 或 async-profiler 运行时。

参考仓库均为 Apache-2.0；本项目未复制其源代码、资源或二进制。

## 开销与限制

- 实时采样每 2 秒执行一次 `jstat -gc`（Rust 子进程，带 5 秒超时），不修改 JVM 字节码、不持续导出全量线程栈。
- JFR 仅在用户点击「开始记录」后开启，默认 `profile` 配置仍会产生一定 CPU/内存开销；时长到点会自动停止并落盘。没有额外常驻代理、没有后台采集线程。
- 分析不把线程 park 当锁竞争；热点线程用于归因，不替代 Arthas 的逐任务/逐栈深钻取。若需要完整事件浏览、时间线和更细的分配/锁/IO 维度，请使用 JMC 打开同一份 `.jfr`。
- 分析通过 `jfr print --json` 输出事件，Rust 在后台 isolate 中解析；单文件上限 256 MB，应用生成的记录上限 64 MB。
- 仅支持 Windows/Linux/macOS 本机原生实例。Docker 与远程实例不参与；远程实例详情页不会出现该页签。
- 所有数据留在本机 `<数据根>/performance/<实例 id>/`；不向外部发送性能数据，不修改实例文件或启动命令。

## 测试与检查

```bash
cargo test -p xmc_perf_monitor
flutter test test/performance_monitor_ffi_test.dart   # 需要 JDK 14+；无 JDK 时自动跳过
flutter test test/performance_monitor_tab_test.dart
flutter test test/performance_monitor_settings_screen_test.dart
dart tool/ffi_dlls.dart lists
dart tool/l10n_check.dart
dart tool/architecture_diagram.dart
```

`test/performance_monitor_ffi_test.dart` 会启动一个真实的本机 Java 测试负载，通过 Rust FFI 完成探测 → 实时采样 → JFR 录制 → 停止 → 聚合 → 列举 → 删除；`performance_monitor_tab_test.dart` 通过 `PerformanceMonitorOperations` 假实现离线测试等待、Docker、实时指标、分析结果与错误状态。
