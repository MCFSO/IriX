# 性能监测器（实验室）

IriX 的实验性「性能监测器」用于**在默认不停止、不重启 Java 实例的前提下**观察运行中的本机服务器。开关位于「设置 → 实验室」，默认关闭；开启后每个本地实例详情页都会出现「性能」页签（关闭开关会移除页签，不会操作任何服务器进程）。远程实例和 Docker 实例不在此功能范围内，Docker 实例的页签会保留并说明不可用原因。唯一的主动重启入口是用户在「VM 信息 → 内存拆解」里显式确认的「以 NMT 重启…」（见下文）。

## 使用

1. 打开「设置 → 实验室」，开启「性能监测器」。
2. 进入任意**本机实例** → 「性能」。
3. 实例处于运行状态时，页面每 2 秒刷新 CPU（占整机逻辑核心容量）、堆内存（已用 / 已提交）、进程 RSS、GC 累计暂停和可用的线程数。
4. 选择 15 / 30 / 60 / 120 秒，点击「开始记录」。JFR 在目标 JVM 内采集，结束后自动用 Rust 聚合 CPU 热点、热点线程、对象分配热点与 GC 摘要；也可以手动「停止并分析」。每次记录落盘为标准 `.jfr` 文件。
5. 历史记录支持重新分析、删除，以及交给外部 JDK Mission Control（JMC）打开。未检测到 JMC 时，内置分析仍然可用；可通过 `PATH` 或 `JMC_HOME` 指定 JMC。
6. 「诊断工具箱」集中提供五类只读诊断（均不需要重启或修改实例）：
   - **Java 字节码**：输入任意类名（可选方法名、行号），在 Rust 中解析 `.class` 二进制并反汇编方法。支持从运行中 JVM 的 `java.class.path` / `jdk.module.path` / `user.dir`、实例启动命令的 `-cp` / `-classpath` / `-p` / `-jar`、JDK `jmods/*.jmod` 以及实例目录内 `mods` / `plugins` / `libraries` 等 jar 定位 class 文件。结果包含类版本、来源、字段、方法列表、常量池引用解析、逐条指令（偏移、行号、原始字节、助记符、操作数、引用注释、分支目标）、异常表、局部变量表、行号表与 StackMapTable 帧数，并支持复制为 javap 风格文本。JFR 热点方法、分配热点和堆直方图中的类都可以直接点击代码图标打开字节码弹窗（按行号自动匹配重载方法并高亮对应指令）。
     - **隐藏类 / 内存类**：`defineHiddenClass` / LambdaMetafactory 生成的 `xxx/0x...` 隐藏类，以及自定义类加载器在内存中定义、磁盘上没有 `.class` 的类，在磁盘定位失败且目标 JVM 仍运行时，会通过 `jcmd JVMTI.agent_load` 把本 DLL 临时作为原生 JVMTI 代理加载到目标 JVM（仅导出 `Agent_OnAttach`，不注册事件、不启动线程、不修改类定义），使用 `GetLoadedClasses` / `GetConstantPool` / `GetBytecodes` / `GetLineNumberTable` 等读取已加载类并重建完整 class 文件字节（来源标记为 `jvmtiMemory`）。缺少 `/0x` 后缀时可用方法名消歧；该类在实例停止后无法再读取，界面会给出 `hidden_class_unavailable` 说明而不是 `class_not_found`。
   - **线程转储**：`jcmd Thread.print -l`，解析每个线程的名称、状态、守护/优先级、栈帧、锁与 ownable synchronizer，汇总 RUNNABLE / BLOCKED / WAITING / TIMED_WAITING 数量并识别 Java 级死锁。
   - **堆直方图**：`jcmd GC.class_histogram -all`（不触发 Full GC），按占用字节数展示类、实例数与模块信息，并可从类行直接打开字节码。
   - **VM 信息**：`VM.version` / `VM.uptime` / `VM.flags` / `VM.command_line` / `GC.heap_info` / `jstat -class` / `jstat -compiler` / `Compiler.codecache` / `VM.classloader_stats` / `VM.system_properties`，以及**内存拆解**：
     - 无论 NMT 是否开启，始终汇总 OS 进程内存（RSS / 峰值工作集 / 虚拟空间 / 提交内存 / 峰值提交 / 交换区 / 缺页次数，按平台可用字段）与 JVM 已知区域（`GC.heap_info` 堆、`VM.metaspace` 非 Class / Class Space 容量·提交·已用·保留、`Compiler.codecache` 各 CodeHeap 段与 nmethods/blobs/adapters）；
     - NMT 已开启时解析 `VM.native_memory summary` 的 Total 与各分类（Java Heap / Class / Thread / Code / GC / Compiler / Internal 等）并展示提交/保留占比；未开启时展示上述实测拆解与「以 NMT 重启」入口，而不是只返回提示文字。
     - **以 NMT 重启（显式操作）**：HotSpot 的 NMT 不能在运行时热开启（`VM.set_flag NativeMemoryTracking summary` 返回 `only 'writeable' flags can be set`），只能在启动命令带 `-XX:NativeMemoryTracking=summary`（或 `detail`）。点击「以 NMT 重启…」会弹出确认框并说明服务器会中断；确认后由 `AppState.restartInstance(id, enableNmt: true)` → `ServerProcessManager.restart(enableNmt: true)` 完成停止、等待退出、重新启动，启动参数在 `JvmArgs.resolve(..., enableNmt: true)` 中**仅本次启动临时注入**（已有 `summary/detail` 不重复追加，已有 `off` 会替换为 `summary`），**不会写回实例启动命令**。启动命令首项不是 `java`（例如 `./start.sh`）时按钮禁用并给出说明，代码层也在停止进程前拒绝，避免「重启了却没生效」。重启完成后新 PID 经 `AppState` 通知推送，性能页重新 probe 并按新 PID 自动采集 VM 信息（即使当时停留在其它诊断页签也会预取并提示），随后展示 NMT 分类与地图。
     - **内存快照**：内存拆解卡片底部始终提供「保存内存快照」，重启确认框也可勾选「重启前保存内存快照」（默认勾选）。快照写入 `<数据根>/performance/<实例 id>/nmt/nmt-<epochMs>.json`，内容包含 schema、实例 id、PID、采集时间（应用时间系统）、`nmtEnabled`、VM 版本/uptime 与完整结构化 `NativeMemoryInfo`（OS、堆、Metaspace、代码缓存、NMT 分类）；NMT 未开启时同样可保存当前 OS + JVM 已知区域的实测拆解，便于重启后对比。
   - **性能计数器**：`jcmd PerfCounter.print`，读取 JVM 内部性能计数器（线程、GC、运行时、编译器等），按命名空间分组并支持搜索过滤。

要求：目标实例运行在本机，使用**完整 JDK 14+**（自带 `jcmd` / `jfr` / `jstat`，建议 JDK 17+）。只安装 JRE、JDK 8/11、非 HotSpot JVM（例如 OpenJ9）可能无法使用实时堆/GC 指标或 JFR 分析，界面会展示错误或不可用原因。除用户显式确认的「以 NMT 重启」外，功能不会修改实例启动参数，也不会为了采集而重启它；NMT 参数仅在本次启动临时生效，下次使用普通启动/重启时会恢复原启动命令。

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
| `read_bytecode` | 定位并解析 `.class` 字节码（classpath 目录/jar、JDK jmods、实例目录 jar；失败且实例运行时回退 JVMTI 代理读取已加载的隐藏类/内存类）；输出类信息、方法列表与选中方法的完整反汇编 |
| `diagnose_threads` | `jcmd Thread.print -l` → 线程状态统计、死锁识别与结构化线程栈 |
| `diagnose_heap_histogram` | `jcmd GC.class_histogram -all` → 按字节排序的堆对象直方图 |
| `diagnose_vm` | 汇总 VM 版本/uptime/flags/命令行、堆信息、类加载与 JIT 统计、代码缓存、类加载器统计、系统属性、NMT |
| `diagnose_perf_counters` | `jcmd PerfCounter.print` → JVM 内部性能计数器键值列表 |

所有响应采用 `{"ok":true,"data":...}` 或 `{"ok":false,"code":"...","error":"..."}`；`perf_request` 用 `catch_unwind` 隔离 Rust panic，不会影响目标 Java 进程或启动器其它功能。

## 相关技术

- **Java 字节码**：`xmc_perf_monitor` 内置纯 Rust 的 class 文件解析器与 JVM 指令解码器（不调用 `javap`）。支持 Java 1.0–当前版本的常量池标签（含 Module/Package/Dynamic/InvokeDynamic）、所有标准字节码指令（含 `wide`、`tableswitch`、`lookupswitch`、`invokedynamic` 与 BootstrapMethods 解析）；类文件来源同时参考运行中 JVM 的 `VM.system_properties` 与实例启动命令，离线时仍可读取类路径 / jar / jmods 中的 class。
- **jcmd 只读诊断**：线程转储、堆直方图、VM 信息与性能计数器全部通过目标 JDK 同目录的 `jcmd` / `jstat` 以独立 argv 读取；堆直方图使用 `-all` 避免诊断本身触发 Full GC；所有命令带超时并在后台 isolate 中执行。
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
- 隐藏类/内存类的字节码提取会在首次需要时把一个约 1.6 MB 的 JVMTI 代理（即 `xmc_perf_monitor.dll` 本身）加载进目标 JVM 并常驻到该 JVM 退出，但不注册事件、不创建线程、不修改任何类；重建的 class 文件包含常量池、字段、方法、字节码与行号表，JVMTI 未授予的局部变量表以及异常表/StackMapTable 在重建结果中为空，`max_stack` 显示为未知（界面省略）。
- NMT 的启用开关在 HotSpot 中不是可写运行时 flag，无法在不重启实例的前提下打开；因此未开启 NMT 时展示 OS + JVM 已知区域的实测拆解，而不是伪造分类数据，并只通过显式确认的「以 NMT 重启」在本次启动临时追加参数。NMT 数据只存在于当前 JVM 进程内存中，进程退出即消失；跨重启对比依赖重启前保存到实例性能目录的 JSON 快照（重启后的 NMT 计数从零开始）。
- 诊断入口（`diagnose_vm` / `diagnose_threads` / `diagnose_heap_histogram` / `diagnose_perf_counters`）在采集前按进程表校验源 PID 与解析出的 JVM PID 仍存活。旧 PID 已退出或 PID 被复用导致映射失效时返回 `process_not_found`，不再把 `jcmd` 的 `AttachNotSupportedException` 文本塞进字段并返回 `ok: true`；重启后必须使用新 PID 重新 `probe`。
- 仅支持 Windows/Linux/macOS 本机原生实例。Docker 与远程实例不参与；远程实例详情页不会出现该页签。
- 所有数据留在本机 `<数据根>/performance/<实例 id>/`；不向外部发送性能数据，不修改实例文件或启动命令。

## 测试与检查

```bash
cargo test -p xmc_perf_monitor
flutter test test/performance_monitor_ffi_test.dart   # 需要 JDK 14+；无 JDK 时自动跳过
flutter test test/performance_monitor_tab_test.dart
flutter test test/performance_diagnostics_test.dart
flutter test test/performance_monitor_settings_screen_test.dart
dart tool/ffi_dlls.dart lists
dart tool/l10n_check.dart
dart tool/architecture_diagram.dart
```

`test/performance_monitor_ffi_test.dart` 会启动一个真实的本机 Java 测试负载，通过 Rust FFI 完成探测 → 实时采样 → JFR 录制 → 停止 → 聚合 → 列举 → 删除；`performance_monitor_tab_test.dart` 通过 `PerformanceMonitorOperations` 假实现离线测试等待、Docker、实时指标、分析结果与错误状态；`performance_diagnostics_test.dart` 通过 `PerformanceDiagnosticsOperations` 假实现离线覆盖诊断工具箱五个页签、字节码弹窗高亮、窄屏布局、内存快照 JSON 编解码与真实落盘、重启确认框/快照勾选、非 java 命令禁用以及「以 NMT 重启 → 等待新 PID → 自动重载 NMT」流程；`jvm_args_test.dart` 覆盖 NMT 参数的临时注入、去重与 `off` 替换。`cargo test -p xmc_perf_monitor` 覆盖 `process_exists`、`jcmd` 错误文本识别与 NMT/内存/Metaspace/代码缓存解析。
