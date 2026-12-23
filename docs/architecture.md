<!-- 本文件由 `dart tool/architecture_diagram.dart` 自动生成，请勿手改。 -->
<!-- 结构变了就跑一次生成器；CI 会校验本文件与代码一致。 -->

# 架构图（自动生成）

> 图的唯一事实来源是代码本身：`rust/Cargo.toml` 的 workspace 成员与各 crate 的依赖、`lib/services/*_ffi.dart` 里的 `openRustLibrary(...)`、`lib/**` 的 import 关系、以及代码里出现的 URL 字面量。**没有任何人工维护的节点清单**，改代码 → 重新生成即可。
>
> 重新生成：`dart tool/architecture_diagram.dart`　校验：`dart tool/architecture_diagram.dart check`

## 图例

| 写法 | 含义 |
| --- | --- |
| `A --> B` | 同步调用（函数调用 / FFI 调用 / HTTP 请求） |
| `A -.-> B` | 横切依赖（编译期或运行时注入，不参与调用链） |
| 边上的文字 | 协议或契约：`FFI`、`HTTPS`、`WSS`、`SQL`、`stdin/stdout` |
| `[( )]` | 数据落点（本地文件 / 数据库 / 远端存储） |

## 1. Rust workspace 依赖关系

按 dependency 特征自动分组（`ureq/rustls` → 传输，`zip/sha2/mysql/milvus` → 存储，`ring` → 密码学，其余 → 编解码与基础层）。方括号内是产物类型。

```mermaid
flowchart LR
  subgraph g0["传输 / 网络"]
    direction TB
    rust_downloader["xmc_downloader<br/>dylib"]
    rust_http_client["xmc_http_client<br/>dylib"]
    rust_time_tls["xmc_time_tls<br/>rlib"]
  end
  subgraph g1["存储 / 压缩"]
    direction TB
    rust_backup["xmc_backup<br/>dylib"]
    rust_db_client["xmc_db_client<br/>dylib"]
    rust_file_ops["xmc_file_ops<br/>dylib"]
    rust_nbt["xmc_nbt<br/>dylib"]
    rust_orchestrator["xmc_orchestrator<br/>dylib"]
    rust_perf_monitor["xmc_perf_monitor<br/>dylib"]
    rust_plugin_host["xmc_plugin_host<br/>dylib"]
    rust_vector_store["xmc_vector_store<br/>dylib"]
  end
  subgraph g2["密码学"]
    direction TB
    rust_device_auth["xmc_device_auth<br/>dylib"]
  end
  subgraph g3["编解码 / 基础层"]
    direction TB
    rust_devlog["xmc_devlog<br/>dylib"]
    rust_logger["xmc_logger<br/>dylib"]
    rust_time["xmc_time<br/>dylib"]
    rust_time_base["xmc_time_base<br/>rlib"]
  end
  rust_backup --> rust_time_base
  rust_device_auth --> rust_time_base
  rust_devlog --> rust_time_base
  rust_downloader --> rust_time_tls
  rust_file_ops --> rust_time_base
  rust_http_client --> rust_time_base
  rust_http_client --> rust_time_tls
  rust_orchestrator --> rust_time_base
  rust_plugin_host --> rust_time_base
  rust_time --> rust_time_base
  rust_time_tls --> rust_time_base
```

## 2. 运行时边界：Dart ⇄ Rust ⇄ 外部

上半部分是 Flutter 侧，`FFI` 边跨过的就是原生边界（每条边都标了它真正落到哪个 `xmc_*` 动态库）；外部主机由代码里的 URL 字面量推导，协议按 scheme 判定。

```mermaid
flowchart TB
  subgraph flutter["Flutter（Dart）"]
    direction TB
    ui["lib/screens/*<br/>页面层"]
    svc_adb_bridge["adb_bridge"]
    svc_ai["ai<br/>2 个服务"]
    svc_app_paths["app_paths"]
    svc_backup_manager["backup_manager"]
    svc_chmlfrp_provider["chmlfrp_provider"]
    svc_config_annotation_service["config_annotation_service"]
    svc_custom_frp_provider["custom_frp_provider"]
    svc_database_manager["database_manager"]
    svc_dev_log["dev_log"]
    svc_device_auth["device_auth"]
    svc_docker_cli_backend["docker_cli_backend"]
    svc_font_settings["font_settings"]
    svc_frp_provider["frp_provider"]
    svc_frpc_manager["frpc_manager"]
    svc_hangar_api_service["hangar_api_service"]
    svc_hayfrp_provider["hayfrp_provider"]
    svc_java["java<br/>2 个服务"]
    svc_jdk_installer["jdk_installer"]
    svc_knowledge_service["knowledge_service"]
    svc_locale_settings["locale_settings"]
    svc_log_persistence["log_persistence"]
    svc_modrinth_api_service["modrinth_api_service"]
    svc_msl_api_service["msl_api_service"]
    svc_nbt_service["nbt_service"]
    svc_node["node<br/>2 个服务"]
    svc_ofrp_service["ofrp_service"]
    svc_openfrp_provider["openfrp_provider"]
    svc_orchestrator_service["orchestrator_service"]
    svc_performance_monitor_service["performance_monitor_service"]
    svc_plugin_service["plugin_service"]
    svc_process_registry["process_registry"]
    svc_remote_db_service["remote_db_service"]
    svc_sakurafrp_provider["sakurafrp_provider"]
    svc_secret_storage["secret_storage"]
    svc_server_process["server_process"]
    svc_system_memory["system_memory"]
    svc_terracotta["terracotta<br/>3 个服务"]
    svc_time_service["time_service"]
    svc_trash_store["trash_store"]
    svc_update_service["update_service"]
  end
  subgraph native["Rust（FFI 动态库）"]
    direction TB
    rust2_backup[["xmc_backup"]]
    rust2_db_client[["xmc_db_client"]]
    rust2_device_auth[["xmc_device_auth"]]
    rust2_devlog[["xmc_devlog"]]
    rust2_downloader[["xmc_downloader"]]
    rust2_http_client[["xmc_http_client"]]
    rust2_logger[["xmc_logger"]]
    rust2_nbt[["xmc_nbt"]]
    rust2_orchestrator[["xmc_orchestrator"]]
    rust2_perf_monitor[["xmc_perf_monitor"]]
    rust2_plugin_host[["xmc_plugin_host"]]
    rust2_time[["xmc_time"]]
    rust2_vector_store[["xmc_vector_store"]]
  end
  subgraph external["外部 / 本机资源"]
    direction TB
    store_sqlite[("SQLite<br/>实例 / 节点 / 设置")]
    proc_child["本机子进程<br/>java / adb / frpc / 联机核心"]
    ext_access_openfrp_net["access.openfrp.net"]
    ext_account_qzhua_net["account.qzhua.net"]
    ext_api_hayfrp_1zyq1_com["api.hayfrp.1zyq1.com"]
    ext_api_modrinth_com["api.modrinth.com"]
    ext_api_mslmc_cn["api.mslmc.cn"]
    ext_api_natfrp_com["api.natfrp.com"]
    ext_api_openfrp_net["api.openfrp.net"]
    ext_cf_v1_uapis_cn["cf-v1.uapis.cn"]
    ext_cf_v2_uapis_cn["cf-v2.uapis.cn"]
    ext_github_com["github.com"]
    ext_hangar_papermc_io["hangar.papermc.io"]
    ext_nya_globalslb_net["nya.globalslb.net"]
    ext_update_mcfso_org["update.mcfso.org"]
  end
  l10n["AppLocalizations<br/>en / zh · 1872 keys<br/>（gen-l10n 生成）"]
  svc_adb_bridge -->|stdin/stdout| proc_child
  svc_ai -->|FFI| rust2_http_client
  svc_ai -->|SQL| store_sqlite
  svc_app_paths -->|SQL| store_sqlite
  svc_backup_manager -->|FFI| rust2_backup
  svc_chmlfrp_provider -->|FFI| rust2_http_client
  svc_chmlfrp_provider -->|HTTPS| ext_account_qzhua_net
  svc_chmlfrp_provider -->|HTTPS| ext_cf_v2_uapis_cn
  svc_chmlfrp_provider -->|SQL| store_sqlite
  svc_config_annotation_service -->|SQL| store_sqlite
  svc_custom_frp_provider -->|SQL| store_sqlite
  svc_database_manager -->|SQL| store_sqlite
  svc_dev_log -->|FFI| rust2_devlog
  svc_device_auth -->|FFI| rust2_device_auth
  svc_device_auth -->|SQL| store_sqlite
  svc_docker_cli_backend -->|stdin/stdout| proc_child
  svc_font_settings -->|SQL| store_sqlite
  svc_frp_provider -->|SQL| store_sqlite
  svc_frpc_manager -->|FFI| rust2_downloader
  svc_frpc_manager -->|FFI| rust2_http_client
  svc_frpc_manager -->|HTTPS| ext_api_hayfrp_1zyq1_com
  svc_frpc_manager -->|HTTPS| ext_cf_v1_uapis_cn
  svc_frpc_manager -->|HTTPS| ext_github_com
  svc_frpc_manager -->|HTTPS| ext_nya_globalslb_net
  svc_frpc_manager -->|stdin/stdout| proc_child
  svc_hangar_api_service -->|FFI| rust2_http_client
  svc_hangar_api_service -->|HTTPS| ext_github_com
  svc_hangar_api_service -->|HTTPS| ext_hangar_papermc_io
  svc_hayfrp_provider -->|FFI| rust2_http_client
  svc_hayfrp_provider -->|HTTPS| ext_api_hayfrp_1zyq1_com
  svc_hayfrp_provider -->|SQL| store_sqlite
  svc_java -->|stdin/stdout| proc_child
  svc_jdk_installer -->|FFI| rust2_downloader
  svc_jdk_installer -->|FFI| rust2_http_client
  svc_jdk_installer -->|SQL| store_sqlite
  svc_knowledge_service -->|FFI| rust2_http_client
  svc_knowledge_service -->|FFI| rust2_vector_store
  svc_locale_settings -->|SQL| store_sqlite
  svc_log_persistence -->|FFI| rust2_logger
  svc_modrinth_api_service -->|FFI| rust2_http_client
  svc_modrinth_api_service -->|HTTPS| ext_api_modrinth_com
  svc_modrinth_api_service -->|HTTPS| ext_github_com
  svc_msl_api_service -->|FFI| rust2_http_client
  svc_msl_api_service -->|HTTPS| ext_api_mslmc_cn
  svc_msl_api_service -->|HTTPS| ext_github_com
  svc_nbt_service -->|FFI| rust2_nbt
  svc_node -->|FFI| rust2_downloader
  svc_node -->|FFI| rust2_http_client
  svc_node -->|stdin/stdout| proc_child
  svc_ofrp_service -->|FFI| rust2_http_client
  svc_ofrp_service -->|HTTPS| ext_access_openfrp_net
  svc_ofrp_service -->|HTTPS| ext_api_openfrp_net
  svc_ofrp_service -->|HTTPS| ext_github_com
  svc_ofrp_service -->|SQL| store_sqlite
  svc_openfrp_provider -->|SQL| store_sqlite
  svc_orchestrator_service -->|FFI| rust2_orchestrator
  svc_performance_monitor_service -->|FFI| rust2_perf_monitor
  svc_plugin_service -->|FFI| rust2_plugin_host
  svc_process_registry -->|SQL| store_sqlite
  svc_process_registry -->|stdin/stdout| proc_child
  svc_remote_db_service -->|FFI| rust2_db_client
  svc_remote_db_service -->|SQL| store_sqlite
  svc_sakurafrp_provider -->|FFI| rust2_http_client
  svc_sakurafrp_provider -->|HTTPS| ext_api_natfrp_com
  svc_sakurafrp_provider -->|SQL| store_sqlite
  svc_secret_storage -->|FFI| rust2_device_auth
  svc_server_process -->|FFI| rust2_logger
  svc_server_process -->|stdin/stdout| proc_child
  svc_system_memory -->|stdin/stdout| proc_child
  svc_terracotta -->|FFI| rust2_downloader
  svc_terracotta -->|FFI| rust2_http_client
  svc_terracotta -->|stdin/stdout| proc_child
  svc_time_service -->|FFI| rust2_time
  svc_time_service -->|SQL| store_sqlite
  svc_trash_store -->|SQL| store_sqlite
  svc_update_service -->|FFI| rust2_downloader
  svc_update_service -->|FFI| rust2_http_client
  svc_update_service -->|HTTPS| ext_update_mcfso_org
  svc_update_service -->|stdin/stdout| proc_child
  ui --> svc_adb_bridge
  ui --> svc_ai
  ui --> svc_app_paths
  ui --> svc_backup_manager
  ui --> svc_chmlfrp_provider
  ui --> svc_config_annotation_service
  ui --> svc_custom_frp_provider
  ui --> svc_database_manager
  ui --> svc_dev_log
  ui --> svc_font_settings
  ui --> svc_frp_provider
  ui --> svc_frpc_manager
  ui --> svc_hangar_api_service
  ui --> svc_hayfrp_provider
  ui --> svc_knowledge_service
  ui --> svc_locale_settings
  ui --> svc_log_persistence
  ui --> svc_modrinth_api_service
  ui --> svc_msl_api_service
  ui --> svc_nbt_service
  ui --> svc_node
  ui --> svc_ofrp_service
  ui --> svc_openfrp_provider
  ui --> svc_orchestrator_service
  ui --> svc_performance_monitor_service
  ui --> svc_plugin_service
  ui --> svc_remote_db_service
  ui --> svc_sakurafrp_provider
  ui --> svc_system_memory
  ui --> svc_time_service
  ui --> svc_trash_store
  ui --> svc_update_service
  ui -.->|l10n| l10n
```

## 3. Rust 模块清单

| crate | 产物 | Dart 绑定 | 直接使用它的 Dart 服务 |
| --- | --- | --- | --- |
| xmc_backup | 动态库 `xmc_backup` | `backup_ffi.dart` | `backup_manager` |
| xmc_db_client | 动态库 `xmc_db_client` | `db_client_ffi.dart` | `remote_db_service` |
| xmc_device_auth | 动态库 `xmc_device_auth` | `device_auth_ffi.dart` | `device_auth`、`secret_storage` |
| xmc_devlog | 动态库 `xmc_devlog` | `devlog_ffi.dart` | `dev_log` |
| xmc_downloader | 动态库 `xmc_downloader` | `downloader.dart` | `frpc_manager` 等 5 个 |
| xmc_file_ops | 动态库 `xmc_file_ops` | `jar_metadata_service.dart` | — |
| xmc_http_client | 动态库 `xmc_http_client` | `http_ffi.dart` | `ai_assistant_service` 等 14 个 |
| xmc_logger | 动态库 `xmc_logger` | `logger_ffi.dart` | `log_persistence`、`server_process` |
| xmc_nbt | 动态库 `xmc_nbt` | `nbt_ffi.dart` | `nbt_service` |
| xmc_orchestrator | 动态库 `xmc_orchestrator` | `orchestrator_ffi.dart` | `orchestrator_service` |
| xmc_perf_monitor | 动态库 `xmc_perf_monitor` | `performance_monitor_ffi.dart` | `performance_monitor_service` |
| xmc_plugin_host | 动态库 `xmc_plugin_host` | `plugin_ffi.dart` | `plugin_service` |
| xmc_time | 动态库 `xmc_time` | `time_ffi.dart` | `time_service` |
| xmc_time_base | 静态库（rlib） | — | — |
| xmc_time_tls | 静态库（rlib） | — | — |
| xmc_vector_store | 动态库 `xmc_vector_store` | `knowledge_ffi.dart` | `knowledge_service` |

## 4. 多语言（横切能力）

| 项 | 值 |
| --- | --- |
| 语言 | en / zh |
| 模板 | `app_zh.arb` |
| 文案 key 总数 | 1872 |
| 代码引用到的 key | 1838 |
| 暂未被引用 | 34（`dart tool/l10n_check.dart unused` 可列出） |
| 一致性校验 | `dart tool/l10n_check.dart`（CI 步骤） |

详见 [localization.md](localization.md)。
