// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get common_save => '保存';

  @override
  String get common_cancel => '取消';

  @override
  String get common_delete => '删除';

  @override
  String get common_edit => '编辑';

  @override
  String get common_refresh => '刷新';

  @override
  String get common_retry => '重试';

  @override
  String get common_confirm => '确定';

  @override
  String get common_close => '关闭';

  @override
  String get common_add => '添加';

  @override
  String get common_search => '搜索';

  @override
  String get common_name => '名称';

  @override
  String get common_status => '状态';

  @override
  String get common_action => '操作';

  @override
  String get common_loading => '加载中…';

  @override
  String get common_unknownError => '未知错误';

  @override
  String get common_error => '错误';

  @override
  String get common_success => '成功';

  @override
  String get common_copy => '复制';

  @override
  String get common_remove => '移除';

  @override
  String get common_ok => '好的';

  @override
  String get common_back => '返回';

  @override
  String get common_reset => '重置';

  @override
  String get common_apply => '应用';

  @override
  String get common_confirmDelete => '确认删除';

  @override
  String get common_open => '打开';

  @override
  String get common_enabled => '已启用';

  @override
  String get common_disabled => '已关闭';

  @override
  String common_deleteItemConfirm(String name) {
    return '确定删除「$name」吗？此操作不可撤销。';
  }

  @override
  String common_itemCount(int count) {
    return '$count 个项目';
  }

  @override
  String common_timeMinutesAgo(int minutes) {
    return '$minutes 分钟前';
  }

  @override
  String common_timeHoursAgo(int hours) {
    return '$hours 小时前';
  }

  @override
  String common_timeDaysAgo(int days) {
    return '$days 天前';
  }

  @override
  String common_timeMonthsAgo(int months) {
    return '$months 个月前';
  }

  @override
  String common_timeYearsAgo(int years) {
    return '$years 年前';
  }

  @override
  String get common_language => '界面语言';

  @override
  String get common_languageSystem => '跟随系统';

  @override
  String get common_languageChinese => '简体中文';

  @override
  String get common_languageEnglish => 'English';

  @override
  String get settings_title => '设置';

  @override
  String get settings_multiMode => '多机管理模式';

  @override
  String get settings_multiModeOn => '实例分布到多个节点，自动分配资源、崩溃迁移与数据同步';

  @override
  String get settings_singleMode => '单机模式：实例在本机运行';

  @override
  String get settings_multiModeHint => '多机模式需至少 2 个节点，可在「主页」中添加。';

  @override
  String get settings_vault => 'Vault 加密保险库';

  @override
  String get settings_vaultOn => '已启用：节点详情 / 解锁 / 初始化 / 证书绑定等保险库能力可用';

  @override
  String get settings_vaultOff => '关闭：不展示保险库相关能力（节点需以 -vault 开启并配置 TLS）';

  @override
  String get settings_developer => '开发者模式';

  @override
  String get settings_developerOn => '已开启：记录应用运行、操作、网络与崩溃日志到程序目录 logs/';

  @override
  String get settings_developerOff => '关闭：不记录开发者日志';

  @override
  String get settings_developerHint =>
      '开启后把一切（运行日志流、操作轨迹、网络请求明细、启动与崩溃堆栈）记录到程序所在目录 logs/ 下的会话日志文件，便于排查问题。';

  @override
  String settings_pluginsBatchSize(int count) {
    return '每次加载 $count 个';
  }

  @override
  String get settings_pluginsBatchSizeHint =>
      '插件/Mod 列表分批加载：滚动到底部自动加载下一批，新条目淡入显示。';

  @override
  String settings_downloadThreads(int count) {
    return '下载线程数: $count';
  }

  @override
  String get settings_downloadThreadsHint => '多线程分片断点续传；服务端不支持 Range 时自动回退单线程。';

  @override
  String settings_dbPageSize(int count) {
    return '数据库每页行数: $count';
  }

  @override
  String get settings_dbPageSizeHint => '浏览数据库表数据时每页显示的行数。';

  @override
  String get settings_font => '字体';

  @override
  String get settings_fontHint =>
      '终端（控制台 / 日志 / 代码）与其余界面字体分开设置；其余界面默认 MiSans，终端默认 JetBrains Mono。';

  @override
  String get settings_uiFont => '界面字体';

  @override
  String get settings_terminalFont => '终端字体';

  @override
  String get settings_fontFallbackHint =>
      '未安装的系统字体（如 JetBrains Mono）会自动回退到默认字体。';

  @override
  String get node_renameTitle => '重命名节点';

  @override
  String get node_nameHint => '节点名称';

  @override
  String node_deleteConfirmTitle(String name) {
    return '删除节点「$name」？';
  }

  @override
  String get node_deleteConfirmContent => '仅删除本地保存的节点信息，不会影响服务器上的数据。';

  @override
  String get node_online => '在线';

  @override
  String get node_offline => '离线';

  @override
  String get node_renameMenu => '重命名';

  @override
  String get node_credentialsMenu => '账户登录';

  @override
  String get nodeCredentials_title => '节点账户凭据';

  @override
  String get nodeCredentials_description =>
      'irix-node 自 v1.2.0 起已移除密钥通道，全部接口需账户会话 token。填写节点账户后应用会自动登录，并在会话过期时重新登录。节点首次启动日志中会显示一次随机生成的管理员账户。';

  @override
  String get nodeCredentials_saved => '凭据已保存';

  @override
  String get nodeCredentials_saveAnywayTitle => '登录校验未通过';

  @override
  String get nodeCredentials_saveAnywayContent =>
      '以当前凭据登录节点失败（节点离线或凭据有误）。仍要保存该凭据吗？';

  @override
  String get nodeCredentials_saveAnyway => '仍然保存';

  @override
  String get node_deleteMenu => '删除';

  @override
  String get container_tabContainers => '容器';

  @override
  String get container_tabRelease => '发行';

  @override
  String get container_tabForward => '转发';

  @override
  String get container_tabSettings => '设置';

  @override
  String get container_tabImages => '镜像';

  @override
  String get container_tabVolumes => '卷';

  @override
  String get container_tabNetworks => '网络';

  @override
  String get container_jailList => 'Jail 列表';

  @override
  String get container_containerList => '容器列表';

  @override
  String get container_import => '导入';

  @override
  String get container_createJail => '创建 Jail';

  @override
  String get container_createContainer => '创建容器';

  @override
  String get container_noJails => '暂无 Jail';

  @override
  String get container_noContainers => '暂无容器';

  @override
  String get container_bootstrappedReleases => '已 Bootstrap 的发行版';

  @override
  String get container_imageList => '镜像列表';

  @override
  String get container_bootstrap => 'Bootstrap';

  @override
  String get container_pull => '拉取';

  @override
  String get container_build => '构建';

  @override
  String get container_noReleases => '暂无发行版，点击 Bootstrap 拉取（如 14.2-RELEASE）';

  @override
  String get container_noImages => '暂无镜像';

  @override
  String get container_deleteImage => '删除镜像';

  @override
  String get container_bootstrapRelease => 'Bootstrap 发行版';

  @override
  String get container_pullImage => '拉取镜像';

  @override
  String get container_releaseName => '发行版名称';

  @override
  String get container_imageName => '镜像名称';

  @override
  String get container_releaseNameHint => '如 14.2-RELEASE';

  @override
  String get container_imageNameHint => '如 itzg/minecraft-server:latest';

  @override
  String get container_rdrRules => '端口转发规则（bastille rdr）';

  @override
  String get container_addForward => '添加转发';

  @override
  String get container_noRdrRules => '暂无转发规则';

  @override
  String get container_deleteForward => '删除转发';

  @override
  String get container_forwardDeleted => '转发规则已删除';

  @override
  String get container_forwardAdded => '转发规则已添加';

  @override
  String get container_deleteVolume => '删除卷';

  @override
  String get container_volumeList => '卷列表';

  @override
  String get container_networkList => '网络列表';

  @override
  String get container_noVolumes => '暂无卷';

  @override
  String get container_noNetworks => '暂无网络';

  @override
  String get container_start => '启动';

  @override
  String get container_stop => '停止';

  @override
  String get container_manageDetail => '管理（详情）';

  @override
  String get container_moreActions => '更多操作';

  @override
  String get container_restart => '重启';

  @override
  String get container_clone => '克隆';

  @override
  String get container_resourceLimit => '资源限制';

  @override
  String get container_exportArchive => '导出归档';

  @override
  String get container_status => '状态';

  @override
  String get container_image => '镜像';

  @override
  String get container_ports => '端口';

  @override
  String get container_createdAt => '创建时间';

  @override
  String get container_confirmOperation => '确认操作';

  @override
  String get container_exportSavedPath => '归档已保存到节点上的路径：';

  @override
  String get container_redetect => '重新检测';

  @override
  String get container_envUnavailableBastille =>
      'Bastille 运行在 FreeBSD 节点上：请在「节点管理」中添加在线 FreeBSD 节点（irix-node）后，从节点详情页的「容器」Tab 管理 jail。';

  @override
  String get container_envUnavailableDocker =>
      '本机使用 Docker 环境：安装并启动 Docker Desktop（或安装 docker CLI）后点击「重新检测」即可使用全部容器功能。';

  @override
  String get container_nameHelperBastille => '仅字母、数字、- 和 _，不能为纯数字';

  @override
  String get container_release => '发行版';

  @override
  String get container_imageHelper => '如 itzg/minecraft-server:latest';

  @override
  String get container_releaseHelper => '如 14.2-RELEASE（需先 Bootstrap）';

  @override
  String get container_ipAddress => 'IP 地址';

  @override
  String get container_ipHelper => '含前缀，如 192.168.1.50/24';

  @override
  String get container_jailType => 'Jail 类型';

  @override
  String get container_jailTypeThin => 'thin — 符号链接样板（默认）';

  @override
  String get container_jailTypeThick => 'thick — 厚容器（-T 解压样板）';

  @override
  String get container_jailTypeClone => 'clone — 克隆现有发行版';

  @override
  String get container_jailTypeEmpty => 'empty — 空容器（-E，仅需名称）';

  @override
  String get container_jailTypeLinux => 'linux — Linux Jail（-L）';

  @override
  String get container_vnetMode => 'VNET 模式';

  @override
  String get container_vnetModeNone => '不使用 VNET（共享宿主网络）';

  @override
  String get container_vnetModeVnet => 'VNET（-V，网卡须为物理网卡）';

  @override
  String get container_vnetModeBridge => '桥接 VNET（-B，网卡须为桥接网卡）';

  @override
  String get container_bridgeNic => '桥接网卡';

  @override
  String get container_physicalNic => '物理网卡';

  @override
  String get container_bridgeNicHint => '如 bridge0';

  @override
  String get container_physicalNicHint => '如 em0';

  @override
  String get container_portMapping => '端口映射';

  @override
  String get container_portMappingHelper => '宿主机端口:容器端口，多个用逗号分隔';

  @override
  String get container_portMappingHelperBastille =>
      '宿主机端口:jail 端口，多个用逗号分隔；创建后经 rdr 自动应用';

  @override
  String get container_dataMount => '数据目录挂载（nullfs）';

  @override
  String get container_volumeMount => '卷挂载';

  @override
  String get container_dataMountHelper => '宿主机路径:jail 内路径，多个用逗号分隔';

  @override
  String get container_volumeMountHelper => '宿主机路径:容器路径，多个用逗号分隔';

  @override
  String get container_envVars => '环境变量';

  @override
  String get container_envVarsHelper => '每行一个 KEY=VALUE，如 MEMORY=2G、EULA=TRUE';

  @override
  String get container_restartPolicy => '重启策略';

  @override
  String get container_restartNo => 'no — 不自动重启';

  @override
  String get container_restartUnlessStopped => 'unless-stopped — 退出自动重启';

  @override
  String get container_restartAlways => 'always — 总是重启';

  @override
  String get container_restartOnFailure => 'on-failure — 异常退出时重启';

  @override
  String get container_startCommand => '启动命令（留空用镜像默认）';

  @override
  String get container_workdir => '工作目录（留空默认）';

  @override
  String get container_workdirHelper => '如 /data —— 强制在挂载的数据目录内启动';

  @override
  String get container_memoryLimit => '内存上限（MB，留空不限）';

  @override
  String get container_cpuCores => 'CPU 核数（留空不限）';

  @override
  String get container_diskLimit => '磁盘上限（MB，留空不限）';

  @override
  String get container_diskLimitHelper => '依赖存储驱动支持 size 配额';

  @override
  String get container_diskLimitHelperBastille => 'ZFS 数据集配额';

  @override
  String get container_createHintBastille =>
      '提示：thin（默认）/ thick（-T）/ clone（-C）/ empty（-E，仅需名称）/ linux（-L）为互斥的创建方式；Linux Jail 不能与 VNET（-V/-B）同时使用；VNET 需先完成「设置」页的网络初始化，IP 必须含子网掩码。';

  @override
  String get container_enterJailName => '请填写 Jail 名称';

  @override
  String get container_nameAndImageRequired => '名称与镜像 / 发行版不能为空';

  @override
  String get container_jailNameRule => 'Jail 名仅允许字母、数字、- 和 _，且不能为纯数字';

  @override
  String get container_jailIpRequired => 'Bastille 创建 Jail 必须显式声明 IP 地址';

  @override
  String get container_linuxVnetConflict => 'Linux Jail（-L）不能与 VNET（-V/-B）同时使用';

  @override
  String get container_enterBridgeNic => '请填写桥接网卡名称';

  @override
  String get container_enterPhysicalNic => '请填写物理网卡名称';

  @override
  String get container_vnetIpMustContainMask =>
      'VNET Jail 的 IP 必须含子网掩码，如 192.168.1.50/24';

  @override
  String get container_newName => '新名称';

  @override
  String get container_notPureNumber => '不能为纯数字';

  @override
  String get container_newIp => '新 IP 地址（留空沿用源，需含前缀）';

  @override
  String get container_newIpHint => '如 192.168.1.51/24';

  @override
  String get container_resourceLimits => '资源限制';

  @override
  String get container_memoryLimitKeep => '内存上限（MB，留空不变）';

  @override
  String get container_cpuCoresKeep => 'CPU 核数（留空不变）';

  @override
  String get container_diskLimitKeep => '磁盘上限（MB，留空不变）';

  @override
  String get container_diskLimitKeepHelper => 'Docker 不支持热更新磁盘上限';

  @override
  String get container_jail => 'Jail';

  @override
  String get container_protocol => '协议';

  @override
  String get container_hostPort => '宿主机端口';

  @override
  String get container_jailPort => 'Jail 内端口';

  @override
  String get container_archivePath => '归档路径（节点上的归档文件）';

  @override
  String get container_archivePathHint =>
      '如 /usr/local/bastille/backups/xxx.txz';

  @override
  String get container_specifyRelease => '指定发行版（留空按归档内名称）';

  @override
  String get container_specifyReleaseHint => '如 14.2-RELEASE';

  @override
  String get container_skipChecksum => '跳过校验和验证（-f / --force）';

  @override
  String get container_importImage => '导入镜像';

  @override
  String get container_localArchivePath => '本地归档路径（节点导出 / docker save 的 tar）';

  @override
  String get container_localArchivePathHint =>
      '如 /home/user/irix/container_exports/xxx.tar';

  @override
  String get container_targetImageName => '目标镜像名（留空按归档文件名推导）';

  @override
  String get container_targetImageNameHint => '如 myimage:latest';

  @override
  String get container_importJail => '导入 Jail';

  @override
  String get container_setupDefaultTitle => '一键默认初始化';

  @override
  String get container_setupDefaultDesc =>
      '不带选项执行 bastille setup：自动配置 loopback（bastille0）、firewall 与 storage。多数场景足够使用。';

  @override
  String get container_setupDefaultRun => '执行 bastille setup';

  @override
  String get container_setupFirewallTitle => '防火墙（firewall）';

  @override
  String get container_setupFirewallDesc =>
      '配置 PF 防火墙：启用服务并生成默认 pf.conf —— 端口转发（bastille rdr）的前提。';

  @override
  String get container_setupFirewallRun => '执行 bastille setup firewall';

  @override
  String get container_setupVnetTitle => 'VNET 网络（vnet）';

  @override
  String get container_setupVnetDesc =>
      '为 VNET jail（-V）配置宿主网络。参数为可选项（部分版本为交互式，由服务端注入）。';

  @override
  String get container_setupVnetRun => '执行 bastille setup vnet';

  @override
  String get container_setupBridgeTitle => '桥接网络（bridge）';

  @override
  String get container_setupBridgeDesc =>
      '配置桥接网卡 —— 桥接 VNET jail（-B）的前提。需先在系统上创建 bridge 接口（如 ifconfig bridge create）。';

  @override
  String get container_setupBridgeRun => '执行 bastille setup bridge';

  @override
  String get container_setupSharedTitle => '共享网卡（shared）';

  @override
  String get container_setupSharedDesc =>
      '将指定网卡设为共享接口：create 未指定 INTERFACE 时默认使用。与 loopback 互斥（配置其一将禁用另一项）。';

  @override
  String get container_setupSharedRun => '执行 bastille setup shared';

  @override
  String get container_setupLinuxTitle => 'Linux Jail（linux）';

  @override
  String get container_setupLinuxDesc =>
      '初始化 Linuxulator —— 创建 Linux jail（-L）的前提：加载所需内核模块并安装 debootstrap 包。';

  @override
  String get container_setupLinuxRun => '执行 bastille setup linux';

  @override
  String get container_setupFieldExtIf => '外网网卡';

  @override
  String get container_setupFieldExtIfHint => '如 em0';

  @override
  String get container_setupFieldTunIf => '桥接网卡';

  @override
  String get container_setupFieldTunIfHint => '默认 bastille0';

  @override
  String get container_setupFieldAddr => '网段';

  @override
  String get container_setupFieldAddrHint => '如 10.99.0.0/24';

  @override
  String get container_setupFieldNic => '网卡';

  @override
  String get container_enterNicName => '请填写网卡名称';

  @override
  String get container_initDone => '初始化完成';

  @override
  String get container_initFailed => '初始化失败';

  @override
  String get container_buildImage => '构建镜像';

  @override
  String get container_tag => '标签';

  @override
  String get container_dockerfile => 'Dockerfile';

  @override
  String get container_buildContextNote =>
      '构建上下文为 stdin（与 MCSM dockerFile 一致）；需要 COPY 本地文件时请把文件放进镜像基础层。';

  @override
  String get container_startBuild => '开始构建';

  @override
  String get container_buildDone => '构建完成';

  @override
  String get container_buildFailed => '构建失败';

  @override
  String get container_building => '构建中...';

  @override
  String get container_waitingBuildOutput => '等待构建输出...';

  @override
  String get container_buildInBackground => '后台构建';

  @override
  String container_operationSuccess(String name) {
    return '操作成功：$name';
  }

  @override
  String container_created(String name) {
    return '已创建：$name';
  }

  @override
  String container_cloned(String name) {
    return '已克隆为：$name';
  }

  @override
  String container_limitsUpdated(String name) {
    return '资源限制已更新：$name';
  }

  @override
  String container_exportDone(String name) {
    return '导出完成：$name';
  }

  @override
  String container_importDone(String name) {
    return '导入完成：$name';
  }

  @override
  String container_buildTitle(String imageName) {
    return '构建 $imageName';
  }

  @override
  String container_envUnavailable(String name) {
    return '$name 不可用';
  }

  @override
  String container_envLabel(String name) {
    return '$name 环境';
  }

  @override
  String container_deleteConfirmContainer(String name) {
    return '确定删除容器 $name 吗？';
  }

  @override
  String container_deleteConfirmJail(String name) {
    return '确定删除 Jail $name 吗？';
  }

  @override
  String container_deleteVolumeConfirm(String name) {
    return '确定删除卷 $name 吗？';
  }

  @override
  String container_bootstrapSubmitted(String name) {
    return 'Bootstrap 任务已提交：$name（后台进行，稍后刷新列表）';
  }

  @override
  String container_pullDone(String name) {
    return '镜像拉取完成：$name';
  }

  @override
  String container_cloneTitle(String source) {
    return '克隆 $source';
  }

  @override
  String container_portFormatError(String port) {
    return '端口格式错误：$port（应为 宿主机:容器端口）';
  }

  @override
  String container_deleteImageConfirm(String tag) {
    return '确定删除镜像 $tag 吗？';
  }

  @override
  String container_rdrSubtitle(String proto, int hostPort, int containerPort) {
    return '$proto  宿主机 $hostPort → jail $containerPort';
  }

  @override
  String container_deleteForwardConfirm(
    String container,
    String proto,
    int hostPort,
    int containerPort,
  ) {
    return '确定删除 $container 的 $proto $hostPort→$containerPort 吗？';
  }

  @override
  String get addNode_title => '添加节点';

  @override
  String get addNode_fillAddressFirst => '请先填写地址';

  @override
  String get addNode_connectSuccess => '连接成功';

  @override
  String get addNode_connectFailed => '连接失败，请检查地址与 API Key';

  @override
  String get addNode_fillNodeAddress => '请填写节点地址';

  @override
  String get addNode_mcsmApiKeyRequired => 'MCSM 节点需要填写 API Key';

  @override
  String get addNode_accountRequired =>
      '请填写节点账户用户名与密码（irix-node v1.2.0 起不再使用密钥）';

  @override
  String get addNode_accountTitle => '节点账户';

  @override
  String get addNode_accountUser => '账户用户名';

  @override
  String get addNode_accountUserHint => '节点首次启动日志中显示的管理员账户名';

  @override
  String get addNode_accountPassword => '账户密码';

  @override
  String get addNode_accountHelper =>
      'irix-node v1.2.0 起已移除密钥通道，全部接口走账户会话 token；凭据可在节点端账户管理中修改，应用会自动登录并续期。';

  @override
  String get addNode_loginSuccess => '登录成功';

  @override
  String get addNode_loginSuccessAdmin => '登录成功（管理员账户）';

  @override
  String addNode_loginFailed(String message) {
    return '登录失败：$message';
  }

  @override
  String get addNode_plaintextWarningTitle => '明文连接警告';

  @override
  String get addNode_plaintextWarningContent =>
      '该节点地址使用明文 HTTP（非 https），节点凭据（API Key 或账户密码/会话 token）与全部控制流量（含文件读写、命令执行）可被同网段窃听或篡改。';

  @override
  String get addNode_continueAnyway => '仍然继续';

  @override
  String get addNode_cancelledEnableHttps => '已取消：请为节点启用 HTTPS';

  @override
  String get addNode_prevStep => '上一步';

  @override
  String get addNode_nextStep => '下一步';

  @override
  String get addNode_testConnection => '测试连接';

  @override
  String get addNode_finish => '完成';

  @override
  String get addNode_stepType => '类型';

  @override
  String get addNode_stepName => '名称';

  @override
  String get addNode_stepKey => '凭据';

  @override
  String get addNode_selectType => '选择节点类型';

  @override
  String get addNode_mcsmSubtitle => '连接远程 MCSManager 面板\n需填写面板 API Key';

  @override
  String get addNode_nodeSubtitle =>
      'IriX 本地 Go 语言节点\n使用节点账户登录（v1.2.0 起不再使用密钥）';

  @override
  String get addNode_nameHint => '例如：我的面板 / 本地节点';

  @override
  String get addNode_address => '节点地址';

  @override
  String get addNode_mcsmAddressHelper =>
      'MCSManager 面板地址（含端口，如 23333）；远程建议使用 https';

  @override
  String get addNode_nodeAddressHelper => '本地节点守护进程地址（默认 12346 端口）';

  @override
  String get addNode_keyTitle => '节点 Key / API Key';

  @override
  String get addNode_mcsmKeyHint => 'MCSManager 用户 API Key';

  @override
  String get addNode_copiedApiKey => '已复制 API Key';

  @override
  String get addNode_show => '显示';

  @override
  String get addNode_hide => '隐藏';

  @override
  String get addNode_mcsmKeyHelper => '在 MCSManager 面板「用户信息」中生成并复制';

  @override
  String get common_skip => '跳过';

  @override
  String get ai_stop => '停止';

  @override
  String get ai_clearConversation => '清空对话';

  @override
  String get ai_modelMcpSettings => '模型与 MCP 设置';

  @override
  String get ai_closePanel => '关闭 AI 面板';

  @override
  String get ai_addModel => '添加模型';

  @override
  String get ai_startChat => '开始和 AI 对话吧';

  @override
  String get ai_addModelFirst => '请先添加模型';

  @override
  String get ai_emptyHintHasModel => '可以让 AI 查看日志、分析报错、管理文件';

  @override
  String get ai_emptyHintNoModel =>
      '配置 OpenAI 兼容 API 模型（DeepSeek / OpenAI / Ollama 等）后即可使用';

  @override
  String get ai_thinking => 'AI 思考中…';

  @override
  String get ai_compressingHistory => '对话历史较长，正在压缩…';

  @override
  String get ai_requestSensitiveOp => 'AI 申请执行敏感操作';

  @override
  String get ai_deny => '拒绝';

  @override
  String get ai_allow => '允许';

  @override
  String get ai_viewLog => '看日志';

  @override
  String get ai_viewLogHint => '从实例 logs/ 文件夹挑选日志，解析后发送给 AI 分析';

  @override
  String get ai_pickLogFileTooltip => '选择日志文件（.log / .log.gz），解析后发送给 AI';

  @override
  String get ai_askHint => '向 AI 提问…';

  @override
  String get ai_addModelToChat => '请先添加模型再开始对话';

  @override
  String get ai_title => 'AI 助手';

  @override
  String get ai_milvusSaved => 'Milvus 连接已保存';

  @override
  String get ai_configMilvusFirst => '请先在上方配置 Milvus 连接再导入知识库';

  @override
  String get ai_addModelForEmbedding => '请先添加 AI 模型，知识库导入需要调用 Embedding 接口';

  @override
  String get ai_knowledgeImported => '知识库导入完成';

  @override
  String get ai_deleteDocumentTitle => '删除文档';

  @override
  String get ai_settingsTitle => 'AI 设置';

  @override
  String get ai_models => '模型';

  @override
  String get ai_noModelsYet => '还没有模型，点击右上角「添加模型」';

  @override
  String get ai_knowledgeBase => '知识库';

  @override
  String get ai_importing => '导入中…';

  @override
  String get ai_importDoc => '导入文档';

  @override
  String get ai_milvusConnection => '向量库（Milvus）连接';

  @override
  String get ai_milvusAddress => 'Milvus 地址';

  @override
  String get ai_milvusToken => 'Token（可选）';

  @override
  String get ai_milvusCollection => '集合名称';

  @override
  String get ai_saving => '保存中…';

  @override
  String get ai_saveConnection => '保存连接';

  @override
  String get ai_milvusNotConfigured => '尚未配置 Milvus 连接，导入/检索知识库前请先保存';

  @override
  String get ai_knowledgeEmpty =>
      '知识库为空。导入 .txt/.md 文档后，AI 对话时可检索知识库内容。\n（需在模型设置中配置 Embedding 模型，或留空使用同名模型）';

  @override
  String get ai_localMcpServer => '本地 MCP 服务器';

  @override
  String get ai_port => '端口';

  @override
  String get ai_mcpNotRunning => '未运行';

  @override
  String get ai_copyEndpoint => '复制端点';

  @override
  String get ai_mcpConfigNote =>
      '在 Claude Desktop / Cursor 等工具中配置（已启用鉴权，token 每次启动随机生成）：';

  @override
  String get ai_mcpConfigNoteTail => '点击复制按钮可直接复制完整配置。';

  @override
  String get ai_selectLogFile => '选择日志文件（logs/）';

  @override
  String get ai_noLogFiles => 'logs/ 文件夹内没有 .log / .log.gz 文件';

  @override
  String get ai_send => '发送';

  @override
  String get ai_deleteModelTitle => '删除模型';

  @override
  String get ai_mcpConfigCopied => '已复制 MCP 完整配置（含鉴权 token）';

  @override
  String get ai_milvusTokenHint => '未启用鉴权可留空';

  @override
  String get frp_title => 'FRP 端口映射';

  @override
  String get frp_logoutTitle => '退出登录';

  @override
  String get frp_logoutConfirm => '确定要退出登录吗？';

  @override
  String get frp_logout => '退出';

  @override
  String get frp_tunnelCreated => '隧道创建成功';

  @override
  String get frp_addTunnel => '添加隧道';

  @override
  String get frp_openfrpDisclaimer => '此项目由社区开发，OpenFrp 官方不负责除节点问题以外的技术支持';

  @override
  String get frp_log => '日志';

  @override
  String get frp_clearMemoryLog => '清空内存日志';

  @override
  String get frp_noLogYet => '暂无日志\n\n点击左侧隧道卡片可查看对应日志';

  @override
  String get frp_portMapping => '端口映射';

  @override
  String get frp_loginPromptCustom =>
      '配置你的 frps 服务器地址与认证 token，\n隧道保存在本地，一键启动 frpc 实现内网穿透。';

  @override
  String get frp_loginPromptChml =>
      '登录 ChmlFrp 账号后可为服务器创建端口映射（隧道），\n并在 IriX 内一键启动 frpc 实现内网穿透。';

  @override
  String frp_loginPromptOpen(String provider) {
    return '登录 $provider 后可为服务器创建端口映射（隧道），\n并在 IriX 内一键启动 frpc 实现内网穿透。';
  }

  @override
  String get frp_configFrps => '配置 frps';

  @override
  String get frp_login => '登录';

  @override
  String get frp_noAccountRegister => '还没有账号？去注册';

  @override
  String get frp_traffic => '剩余流量';

  @override
  String get frp_tunnels => '隧道';

  @override
  String get frp_status => '状态';

  @override
  String get frp_noTunnelsYet => '还没有隧道';

  @override
  String get frp_addTunnelHint => '点击右上角「添加隧道」创建端口映射';

  @override
  String get frp_online => '在线';

  @override
  String get frp_connecting => '连接中';

  @override
  String get frp_offline => '离线';

  @override
  String get frp_start => '启动';

  @override
  String get frp_stop => '停止';

  @override
  String get frp_stopAll => '全部停止 frpc';

  @override
  String frp_runningTunnels(int count) {
    return '$count 条隧道运行中';
  }

  @override
  String get about_title => '关于';

  @override
  String get about_tagline => 'Minecraft 服务器管理工具';

  @override
  String about_version(String version) {
    return '版本 $version';
  }

  @override
  String about_build(String build) {
    return '构建号 $build';
  }

  @override
  String get about_runtimeTitle => '运行环境';

  @override
  String get about_checkUpdate => '检查更新';

  @override
  String get about_checking => '正在检查…';

  @override
  String about_upToDate(String version) {
    return '已是最新版本（$version）';
  }

  @override
  String get about_openLicenses => '开源许可';

  @override
  String get about_projectHome => '项目主页';

  @override
  String get about_feedback => '问题反馈';

  @override
  String get about_openFailed => '无法打开链接，请检查系统默认浏览器';

  @override
  String get about_creditsTitle => '鸣谢';

  @override
  String get about_creditsIntro => 'IriX 站在这些开源项目与第三方服务之上，感谢作者们的付出。';

  @override
  String get about_creditsUi => '界面与运行时';

  @override
  String get about_creditsRust => 'Rust 底层依赖';

  @override
  String get about_creditsTunnel => '联机与内网穿透';

  @override
  String get about_creditsServices => '第三方服务与 API';

  @override
  String get about_creditsDesign => '设计参考';

  @override
  String get about_creditsFonts => '内置字体';

  @override
  String get about_servicesNotice =>
      '第三方服务由其提供商独立运营，账号、服务条款与数据归各自所有；IriX 仅调用其公开 API。';

  @override
  String about_copyright(String year) {
    return '© $year IriX contributors · 本项目与 Mojang / Microsoft 无关';
  }

  @override
  String get frp_encrypt => '加密';

  @override
  String get frp_compress => '压缩';

  @override
  String get frp_disabledLabel => '未启用';

  @override
  String get frp_requestingAuth => '正在请求授权…';

  @override
  String get frp_cannotOpenBrowser => '无法打开浏览器，请重试';

  @override
  String get frp_authorizedDecrypting => '已授权，正在解密…';

  @override
  String get frp_waitingBrowserAuth => '等待浏览器授权…';

  @override
  String get frp_authTimeout => '授权超时，请重试';

  @override
  String get frp_loginOpenFrpTitle => '登录 OpenFrp';

  @override
  String get frp_openfrpAuthDesc =>
      '点击下方按钮后将在浏览器中打开 OpenFrp 授权页：\n登录并在授权页确认后，IriX 会自动完成登录，无需复制任何内容。\n轮询最长 5 分钟，超时或取消需重新发起。';

  @override
  String get frp_authorizeInBrowser => '在浏览器中授权';

  @override
  String get frp_enterServerAddress => '请输入服务器地址';

  @override
  String get frp_configSelfHosted => '配置自建 frps';

  @override
  String get frp_serverAddress => '服务器地址';

  @override
  String get frp_authToken => '认证 token';

  @override
  String get frp_authTokenHint => 'frps 配置中的 auth.token（可留空）';

  @override
  String get frp_selfHostedHint => '隧道将保存在本地，启动时生成 frpc TOML 配置并运行。';

  @override
  String get frp_authCallbackTimeout => '等待网页授权超时或已取消';

  @override
  String get frp_noAccessToken => '授权回调中未获取到 access_token，请重试';

  @override
  String get frp_loginChmlFrpTitle => '登录 ChmlFrp';

  @override
  String get frp_chmlfrpAuthDesc =>
      '点击下方按钮后将在浏览器中打开 ChmlFrp 授权页：\n登录并授权后会自动跳回 IriX，无需复制粘贴任何内容。';

  @override
  String get frp_chmlfrpNoRegister => 'IriX 不提供 ChmlFrp 账号注册，请前往官网注册后登录。';

  @override
  String get frp_loginSakuraFrpTitle => '登录 SakuraFrp';

  @override
  String get frp_accessToken => '访问密钥 (Access Token)';

  @override
  String get frp_accessTokenHint => '粘贴 SakuraFrp 访问密钥';

  @override
  String get frp_show => '显示';

  @override
  String get frp_hide => '隐藏';

  @override
  String get frp_sakurafrpTokenHint =>
      '获取方式：打开 SakuraFrp 控制台 → 账户信息 → 访问密钥，点击复制后粘贴到此处。';

  @override
  String get frp_loginHayFrpTitle => '登录 HayFrp';

  @override
  String get frp_usernameOrEmail => '用户名或邮箱';

  @override
  String get frp_password => '密码';

  @override
  String get frp_hayfrpTokenHint => '登录获取的 Token 有效期 7 天，每次登录会使上次 Token 失效。';

  @override
  String get frp_tunnelNameRule => '隧道名称仅支持英文、数字、- 和 _';

  @override
  String get frp_selectNode => '请选择节点';

  @override
  String get frp_enterLocalAddr => '请输入本地地址';

  @override
  String get frp_localPortRange => '本地端口需在 1-65535 之间';

  @override
  String get frp_webNeedsDomain => 'HTTP/HTTPS 隧道需要填写绑定域名';

  @override
  String get frp_remotePortRange => '远程端口需在 1-65535 之间';

  @override
  String get frp_tunnelName => '隧道名称';

  @override
  String get frp_tunnelNameHint => '例如 my_server（不支持中文）';

  @override
  String get frp_tunnelType => '隧道类型';

  @override
  String get frp_localAddress => '本地地址';

  @override
  String get frp_selectInstance => '选择实例';

  @override
  String get frp_manualInput => '手动填写';

  @override
  String get frp_localPort => '本地端口';

  @override
  String get frp_localPortExample => '例如 25565';

  @override
  String get frp_localPortAuto => '本地端口（自动读取）';

  @override
  String get frp_remotePortHint => '开放给外部的端口';

  @override
  String get frp_bindDomain => '绑定域名';

  @override
  String get frp_noAvailableNodes => '没有可用的节点';

  @override
  String get frp_node => '节点';

  @override
  String get frp_noAvailableInstances =>
      '没有可用实例（需存在 server.properties 才能自动读取端口）';

  @override
  String get frp_instanceAutoPort => '实例（自动读取 server-port）';

  @override
  String get frp_create => '创建';

  @override
  String get frp_cannotOpenRegisterPage => '无法打开注册页面';

  @override
  String get frp_deleteTunnelTitle => '删除隧道';

  @override
  String get frp_enterAccessToken => '请输入访问密钥';

  @override
  String get frp_enterUsernamePassword => '请输入用户名和密码';

  @override
  String ai_logParseFailed(String e) {
    return '日志解析失败: $e';
  }

  @override
  String ai_compressedHistory(String summary) {
    return '已压缩对话历史：$summary';
  }

  @override
  String ai_saveFailed(String e) {
    return '保存失败: $e';
  }

  @override
  String ai_readFileFailed(String e) {
    return '读取文件失败: $e';
  }

  @override
  String ai_importFailed(String e) {
    return '导入失败: $e';
  }

  @override
  String ai_deleteDocumentConfirm(String title) {
    return '确定从知识库删除 \"$title\" 吗？';
  }

  @override
  String ai_deleteFailed(String e) {
    return '删除失败: $e';
  }

  @override
  String ai_deleteModelConfirm(String name) {
    return '确定删除模型 \"$name\" 吗？';
  }

  @override
  String ai_mcpStartFailed(String e) {
    return 'MCP 服务器启动失败: $e';
  }

  @override
  String ai_modelSubtitle(String baseUrl, int contextWindow) {
    return '$baseUrl\n上下文窗口: $contextWindow tokens';
  }

  @override
  String ai_milvusConfigured(String uri) {
    return '已配置 Milvus 连接：$uri';
  }

  @override
  String ai_docSubtitle(int chunkCount, String createdAt) {
    return '$chunkCount 个分块 · $createdAt';
  }

  @override
  String ai_mcpRunning(String endpoint) {
    return '运行中 $endpoint';
  }

  @override
  String frp_loginFailed(String e) {
    return '登录失败: $e';
  }

  @override
  String frp_createFailed(String e) {
    return '创建失败: $e';
  }

  @override
  String frp_deleteFailed(String e) {
    return '删除失败: $e';
  }

  @override
  String frp_startFailed(String e) {
    return '启动失败: $e';
  }

  @override
  String frp_deleteTunnelConfirm(String name) {
    return '确定删除隧道 \"$name\" 吗？';
  }

  @override
  String frp_deleted(String name) {
    return '已删除 $name';
  }

  @override
  String frp_domainLabel(String domain) {
    return '域名: $domain';
  }

  @override
  String frp_remotePort(String port) {
    return '远程端口 $port';
  }

  @override
  String frp_localMapping(String localAddr, int localPort, String remoteText) {
    return '本地 $localAddr:$localPort  →  $remoteText';
  }

  @override
  String frp_connectAddress(String address) {
    return '连接地址 $address';
  }

  @override
  String frp_nodeLoadFailed(String error) {
    return '节点加载失败: $error';
  }

  @override
  String frp_instancePort(String name, int port) {
    return '$name · 端口 $port';
  }

  @override
  String frp_tunnelCount(int count) {
    return '隧道 ($count)';
  }

  @override
  String get dbDetail_connectionInfo => '连接信息';

  @override
  String get dbDetail_connected => '已连接';

  @override
  String get dbDetail_type => '类型';

  @override
  String get dbDetail_address => '地址';

  @override
  String get dbDetail_user => '用户';

  @override
  String get dbDetail_database => '数据库';

  @override
  String get dbDetail_none => '无';

  @override
  String get dbDetail_testConnection => '测试连接';

  @override
  String get dbDetail_runSql => '执行 SQL';

  @override
  String get dbDetail_userManagement => '用户管理';

  @override
  String get dbDetail_newUser => '新建用户';

  @override
  String get dbDetail_redisNoUserManagement => 'Redis 不支持用户管理';

  @override
  String get dbDetail_noUsers => '暂无用户';

  @override
  String get dbDetail_view => '查看';

  @override
  String get dbDetail_noData => '无数据';

  @override
  String get dbDetail_databases => '数据库';

  @override
  String get dbDetail_newDatabase => '新建数据库';

  @override
  String get dbDetail_noDatabases => '未找到数据库';

  @override
  String get dbDetail_noTables => '该数据库没有表';

  @override
  String get dbDetail_addRow => '添加行';

  @override
  String get dbDetail_noDataInTable => '该表没有数据';

  @override
  String get dbDetail_noDataInPage => '当前页无数据';

  @override
  String get dbDetail_prevPage => '上一页';

  @override
  String get dbDetail_nextPage => '下一页';

  @override
  String get dbDetail_saved => '已保存';

  @override
  String get dbDetail_noMatchingRow => '未找到匹配行，数据未修改';

  @override
  String get dbDetail_rowAdded => '已添加行';

  @override
  String get dbDetail_deleteRow => '删除行';

  @override
  String get dbDetail_deleteRowConfirm => '确定要删除这一行吗？此操作不可恢复！';

  @override
  String get dbDetail_connectionSuccess => '连接成功';

  @override
  String get dbDetail_dropDatabaseTitle => '删除数据库';

  @override
  String get dbDetail_dropUserTitle => '删除用户';

  @override
  String get dbDetail_searchKeyPrefix => '前缀搜索 Key';

  @override
  String get dbDetail_addRedisKey => '添加 Key';

  @override
  String get dbDetail_noMatchingKeys => '没有匹配的 Key';

  @override
  String get dbDetail_emptyValue => '(空)';

  @override
  String get dbDetail_keyRequired => 'Key 不能为空';

  @override
  String get dbDetail_keyName => 'Key 名称';

  @override
  String get dbDetail_value => '值';

  @override
  String get dbDetail_usernameRequired => '请输入用户名';

  @override
  String get dbDetail_passwordRequired => '请输入密码';

  @override
  String get dbDetail_hostRequired => '请输入登录主机';

  @override
  String get dbDetail_username => '用户名';

  @override
  String get dbDetail_password => '密码';

  @override
  String get dbDetail_loginHost => '登录主机';

  @override
  String get dbDetail_loginHostHint => '例如 % 或 localhost';

  @override
  String get dbDetail_create => '创建';

  @override
  String get dbDetail_databaseNameRequired => '请输入数据库名称';

  @override
  String get dbDetail_databaseName => '数据库名称';

  @override
  String get dbDetail_databaseNameHintPg => '小写字母/数字/下划线';

  @override
  String get dbDetail_databaseNameHint => '例如 minecraft';

  @override
  String get dbDetail_databaseAccount => '数据库专用账号';

  @override
  String get dbDetail_autoGenerate => '自动生成';

  @override
  String get dbDetail_custom => '自定义';

  @override
  String get dbDetail_regenerate => '重新生成';

  @override
  String get dbDetail_databaseAccountNote => '将创建独立数据库并授予该账号全部权限';

  @override
  String get dbDetail_execute => '执行';

  @override
  String get dbDetail_selectDatabase => '选择数据库';

  @override
  String get dbDetail_resultShownAfterRun => '执行后在此显示结果';

  @override
  String get dbDetail_queryNoRows => '查询返回 0 行';

  @override
  String get jailDetail_tabRun => '运行';

  @override
  String get jailDetail_tabFiles => '文件';

  @override
  String get jailDetail_tabConsole => '控制台';

  @override
  String get jailDetail_tabPackages => '软件包';

  @override
  String get jailDetail_tabMounts => '挂载';

  @override
  String get jailDetail_tabSettings => '设置';

  @override
  String get jailDetail_tabTemplates => '模板';

  @override
  String get jailDetail_sectionTemplates => 'Jail 模板（bastille template）';

  @override
  String get jailDetail_templatesHint =>
      '模板来自节点 bastille 模板目录，应用后以长任务执行，可查看实时日志。';

  @override
  String get jailDetail_noTemplates => '节点上没有可用模板';

  @override
  String get jailDetail_applyTemplate => '应用';

  @override
  String jailDetail_applyTemplateTitle(String name) {
    return '应用模板：$name';
  }

  @override
  String get jailDetail_templateArgs => '模板参数（可选，每行 KEY=VALUE）';

  @override
  String get jailDetail_templateArgsHint => '如 MC_VERSION=1.21.1';

  @override
  String get jailDetail_templateLog => '任务日志';

  @override
  String get jailDetail_templateDone => '模板应用完成';

  @override
  String get jailDetail_templateFailed => '模板应用失败';

  @override
  String get jailDetail_loadingTemplates => '正在加载模板…';

  @override
  String get jailDetail_running => '运行中';

  @override
  String get jailDetail_stopped => '已停止';

  @override
  String get jailDetail_sectionInstanceMount => '实例挂载（bastille mount）';

  @override
  String get jailDetail_selectInstance => '选择节点实例（自动填充路径与命令）';

  @override
  String get jailDetail_loadingInstances => '正在加载实例列表…';

  @override
  String get jailDetail_manualFill => '手动填写（不选择实例）';

  @override
  String get jailDetail_hostPath => '实例目录（节点上的宿主机路径）';

  @override
  String get jailDetail_hostPathHint =>
      '如 /usr/local/irix-node/instances/mc-survival';

  @override
  String get jailDetail_jailPath => 'Jail 内路径（默认 /data）';

  @override
  String get jailDetail_mounted => '已挂载';

  @override
  String get jailDetail_notMounted => '未挂载';

  @override
  String get jailDetail_mountButton => '挂载';

  @override
  String get jailDetail_unmountButton => '卸载';

  @override
  String get jailDetail_sectionRunInstance => '在 Jail 内运行实例（bastille cmd）';

  @override
  String get jailDetail_startCommand => '启动命令';

  @override
  String get jailDetail_startCommandHint =>
      '如 java -Xmx2G -jar server.jar nogui';

  @override
  String get jailDetail_workdir => '运行目录（容器内工作目录，默认 /data）';

  @override
  String get jailDetail_watchdog => '看门狗：进程退出后自动停止 Jail';

  @override
  String get jailDetail_watchdogSubtitle =>
      '容器内进程（如 MC 服务端）停止运行后，自动执行 bastille stop';

  @override
  String get jailDetail_startRun => '启动运行';

  @override
  String get jailDetail_stopProcess => '停止进程';

  @override
  String get jailDetail_sessionRunning => '会话运行中';

  @override
  String get jailDetail_sessionEnded => '会话已结束';

  @override
  String get jailDetail_runHint =>
      '提示：未挂载实例目录时，启动运行会自动挂载（默认 /data）。查看输出 / 发送命令请在下方控制台进行。';

  @override
  String get jailDetail_sessionConsole => '运行会话控制台';

  @override
  String get jailDetail_sessionNoOutput => '（尚未启动运行，输出将显示在这里）';

  @override
  String get jailDetail_commandInputHint => '输入命令（如 say hello），回车发送';

  @override
  String get jailDetail_jailPathLabel => 'Jail 内路径';

  @override
  String get jailDetail_jailPathHint => '如 /data 或 /usr/local/bin';

  @override
  String get jailDetail_goto => '跳转';

  @override
  String get jailDetail_mountPoints => '挂载点：';

  @override
  String get jailDetail_upload => '上传';

  @override
  String get jailDetail_newFolder => '新建目录';

  @override
  String get jailDetail_newFile => '新建文件';

  @override
  String get jailDetail_upLevel => '返回上级';

  @override
  String get jailDetail_download => '下载';

  @override
  String get jailDetail_fillHostPath => '请填写实例目录（节点上的宿主机路径）';

  @override
  String get jailDetail_jailNotRunning => 'Jail 未运行，请先在顶部启动 Jail';

  @override
  String get jailDetail_fillStartCommand =>
      '请填写启动命令（如 java -Xmx2G -jar server.jar nogui）';

  @override
  String get jailDetail_mountInstanceFailed => '实例目录挂载失败';

  @override
  String get jailDetail_noSessionId => '节点未返回会话 id：可能节点版本过旧，缺少运行会话接口';

  @override
  String get jailDetail_runStartedWatch => '已在 Jail 内启动';

  @override
  String get jailDetail_watchdogSuffix => '（看门狗开启：进程退出后自动停止 Jail）';

  @override
  String get jailDetail_jailStoppedSuffix => '，Jail 已停止';

  @override
  String get jailDetail_startFailed => '启动失败';

  @override
  String get jailDetail_noRunningSession => '没有运行中的会话';

  @override
  String get jailDetail_sendFailed => '发送失败';

  @override
  String get jailDetail_noConsoleLog => '（Jail 未运行，无控制台日志）';

  @override
  String get jailDetail_noOutput => '（无输出）';

  @override
  String get jailDetail_execFailed => '执行失败';

  @override
  String get jailDetail_fillPkgName => '请填写包名（如 openjdk17-jre）';

  @override
  String get jailDetail_procMounted => '/proc 已挂载';

  @override
  String get jailDetail_procfsMounted => '已挂载 procfs → /proc';

  @override
  String get jailDetail_loadFilesFailed => '加载文件列表失败';

  @override
  String get jailDetail_folderName => '目录名称';

  @override
  String get jailDetail_fileName => '文件名称';

  @override
  String get jailDetail_uploadFailed => '上传失败';

  @override
  String get jailDetail_saveFile => '保存文件';

  @override
  String get jailDetail_downloadFailed => '下载失败';

  @override
  String get jailDetail_fileTooLarge => '文件过大（>2MB），请下载后编辑';

  @override
  String get jailDetail_readFileFailed => '读取文件失败';

  @override
  String get jailDetail_saveFailed => '保存失败';

  @override
  String get jailDetail_editText => '编辑（文本）';

  @override
  String get jailDetail_downloadLocal => '下载到本地';

  @override
  String get jailDetail_folder => '目录';

  @override
  String get jailDetail_file => '文件';

  @override
  String get jailDetail_deleteFailed => '删除失败';

  @override
  String get jailDetail_removeConfigContent => '从 jail.conf 中移除该参数（下次启动生效）。';

  @override
  String get jailDetail_configTitle => 'Jail 配置（bastille config）';

  @override
  String get jailDetail_addConfig => '添加配置项';

  @override
  String get jailDetail_noConfig => '暂无配置项，点击「添加配置项」';

  @override
  String get jailDetail_removeConfig => '删除配置项';

  @override
  String get jailDetail_consoleHint =>
      'Jail 系统控制台日志（bastille console 视角）· 下方命令在 jail 内执行（sh 语义）';

  @override
  String get jailDetail_noLogOutput => '（暂无日志输出）';

  @override
  String get jailDetail_consoleCmdHint =>
      'jail 内执行命令（如 ls /data、java -version）';

  @override
  String get jailDetail_runCommand => '执行命令';

  @override
  String get jailDetail_refreshLog => '刷新日志';

  @override
  String get jailDetail_pkgManage => '软件包管理（bastille pkg）';

  @override
  String get jailDetail_pkgName => '包名（逗号 / 空格分隔）';

  @override
  String get jailDetail_pkgNameHint => '如 openjdk17-jre openjdk21-jre';

  @override
  String get jailDetail_pkgInstall => '安装（install）';

  @override
  String get jailDetail_pkgDelete => '删除（delete）';

  @override
  String get jailDetail_pkgUpdate => '更新索引（update）';

  @override
  String get jailDetail_pkgUpgrade => '升级全部（upgrade）';

  @override
  String get jailDetail_pkgAutoremove => '清理无用依赖（autoremove）';

  @override
  String get jailDetail_executing => '执行中…';

  @override
  String get jailDetail_execute => '执行';

  @override
  String get jailDetail_detectJava => '检测 Java';

  @override
  String get jailDetail_javaEnv => 'Java 环境';

  @override
  String get jailDetail_mountProc => '挂载 /proc（procfs）';

  @override
  String get jailDetail_mountProcSubtitle =>
      '部分 Java 版本 / JVM 特性（GC 日志等）需要 jail 内有 /proc；仅需执行一次，写入 fstab 后重启自动生效。';

  @override
  String get jailDetail_installJava => '安装 Java 运行环境';

  @override
  String get jailDetail_installJavaSubtitle =>
      '在「操作」选择安装，包名填写 openjdk17-jre 等（见上方快捷包），然后点击「执行」。安装完成后可用「检测 Java」验证。';

  @override
  String get jailDetail_mountListTitle => '挂载列表（bastille mount / fstab）';

  @override
  String get jailDetail_noMounts => '暂无挂载，点击「添加挂载」';

  @override
  String get jailDetail_openDir => '打开目录（文件 Tab）';

  @override
  String get jailDetail_fstabPersist => 'fstab 持久化（重启自动挂载）';

  @override
  String get jailDetail_tempMount => '仅当前挂载（重启后需重新挂载）';

  @override
  String get jailDetail_addMount => '添加挂载';

  @override
  String get jailDetail_fstype => '文件系统类型';

  @override
  String get jailDetail_fstypeNullfs => 'nullfs（宿主机目录）';

  @override
  String get jailDetail_fstypeProcfs => 'procfs（/proc，Java 需要）';

  @override
  String get jailDetail_srcPath => '宿主机源路径';

  @override
  String get jailDetail_dstPath => 'Jail 内目标路径';

  @override
  String get jailDetail_dstPathHint => '如 /data 或 /proc';

  @override
  String get jailDetail_mountOption => '挂载选项（默认 rw）';

  @override
  String get jailDetail_fstabPersistSubtitle =>
      '写入 fstab：jail 启动时自动挂载，重启不丢失（推荐）';

  @override
  String get jailDetail_nullfsHint =>
      '提示：nullfs 实时挂载需要 jail 运行中；jail 未运行时只能写入 fstab（下次启动生效）。挂载后可在「文件」Tab 查看目录内容。';

  @override
  String get jailDetail_unmountTitle => '卸载挂载';

  @override
  String get jailDetail_configKey => '配置键（如 ip4.addr、hostname）';

  @override
  String get jailDetail_configValue => '配置值';

  @override
  String get jailDetail_configValueHint => '如 192.168.1.51/24、yes';

  @override
  String get jailDetail_clearOutput => '清空输出';

  @override
  String get jailDetail_noRunningSessionInput => '（无运行中的会话）';

  @override
  String get jailDetail_send => '发送';

  @override
  String get jailDetail_mountAddedPersist => '挂载已添加（fstab 持久化，重启自动挂载）';

  @override
  String get jailDetail_mountAddedTemp => '挂载已添加（仅当前挂载，重启后需重新挂载）';

  @override
  String get jailDetail_operationFailed => '操作失败';

  @override
  String get jailDetail_stopFailed => '停止失败';

  @override
  String get jailDetail_configHintIp4Addr => 'IPv4 地址（如 192.168.1.50/24）';

  @override
  String get jailDetail_configHintIp6Addr => 'IPv6 地址';

  @override
  String get jailDetail_configHintHostname => 'jail 主机名';

  @override
  String get jailDetail_configHintExecStart => '启动时执行的命令';

  @override
  String get jailDetail_configHintExecStop => '停止时执行的命令';

  @override
  String get jailDetail_configHintExecConsolelog => '控制台日志路径';

  @override
  String get jailDetail_configHintAutostart => '开机自启（yes/no）';

  @override
  String get jailDetail_configHintAllowMount => '允许 jail 内挂载';

  @override
  String get jailDetail_configHintAllowMountProcfs => '允许挂载 procfs';

  @override
  String get jailDetail_configHintVnet => 'VNET 网络模式';

  @override
  String get jailDetail_configHintInterface => '网络接口';

  @override
  String get jailDetail_configHintSecurelevel => '安全级别';

  @override
  String dbDetail_title(String name) {
    return '$name - 数据库';
  }

  @override
  String dbDetail_databasePrefix(String name) {
    return '数据库: $name';
  }

  @override
  String dbDetail_tablePrefix(String name) {
    return '表: $name';
  }

  @override
  String dbDetail_pageInfo(int page, int maxPage, int totalRows, int pageSize) {
    return '第 $page / $maxPage 页 · 共 $totalRows 行 · 每页 $pageSize 行';
  }

  @override
  String dbDetail_saveFailed(String error) {
    return '保存失败: $error';
  }

  @override
  String dbDetail_addFailed(String error) {
    return '添加失败: $error';
  }

  @override
  String dbDetail_rowsDeleted(int count) {
    return '已删除 $count 行';
  }

  @override
  String dbDetail_connectionFailed(String error) {
    return '连接失败: $error';
  }

  @override
  String dbDetail_databaseCreated(String name) {
    return '已创建数据库 $name';
  }

  @override
  String dbDetail_createFailed(String error) {
    return '创建失败: $error';
  }

  @override
  String dbDetail_dropDatabaseConfirm(String name) {
    return '确定要删除数据库 $name 吗？\n此操作不可恢复！';
  }

  @override
  String dbDetail_databaseDeleted(String name) {
    return '已删除数据库 $name';
  }

  @override
  String dbDetail_deleteFailed(String error) {
    return '删除失败: $error';
  }

  @override
  String dbDetail_redisKeyDeleted(String name) {
    return '已删除 $name';
  }

  @override
  String dbDetail_userCreated(String name) {
    return '已创建用户 $name';
  }

  @override
  String dbDetail_dropUserConfirm(String name) {
    return '确定要删除用户 $name 吗？';
  }

  @override
  String dbDetail_userDeleted(String name) {
    return '已删除用户 $name';
  }

  @override
  String dbDetail_affectedRows(int count) {
    return '受影响行数: $count';
  }

  @override
  String jailDetail_releaseOf(String name) {
    return '发行版 $name';
  }

  @override
  String jailDetail_forwardOf(String ports) {
    return '转发 $ports';
  }

  @override
  String jailDetail_pathEmpty(String path) {
    return '$path 为空\n挂载实例目录后，文件会出现在这里';
  }

  @override
  String jailDetail_mountedPersist(String src, String dst) {
    return '已挂载 $src → $dst（fstab 持久化，重启不丢失）';
  }

  @override
  String jailDetail_unmounted(String path) {
    return '已卸载 $path';
  }

  @override
  String jailDetail_processExited(String code) {
    return '容器内进程已退出（exit $code）';
  }

  @override
  String jailDetail_execFailedDetail(String error) {
    return '执行失败：$error';
  }

  @override
  String jailDetail_detectFailedDetail(String error) {
    return '检测失败：$error';
  }

  @override
  String jailDetail_locatedAt(String path) {
    return '位于 $path';
  }

  @override
  String jailDetail_selectUpload(String path) {
    return '选择要上传到 $path 的文件';
  }

  @override
  String jailDetail_uploadedFiles(int count, String path) {
    return '已上传 $count 个文件到 $path';
  }

  @override
  String jailDetail_downloadedTo(String path) {
    return '已下载到 $path';
  }

  @override
  String jailDetail_editFile(String name) {
    return '编辑 $name';
  }

  @override
  String jailDetail_savedFile(String name) {
    return '已保存 $name';
  }

  @override
  String jailDetail_deleteConfirm(String type) {
    return '删除$type？';
  }

  @override
  String jailDetail_deletePathConfirm(String path, bool dir) {
    return '确定删除 $path 吗？\n$dir';
  }

  @override
  String jailDetail_deletedPath(String path) {
    return '已删除 $path';
  }

  @override
  String jailDetail_configSaved(String key) {
    return '已保存 $key';
  }

  @override
  String jailDetail_removeConfigTitle(String key) {
    return '删除配置项 $key？';
  }

  @override
  String jailDetail_configRemoved(String key) {
    return '已删除 $key';
  }

  @override
  String jailDetail_configAdded(String key) {
    return '已添加 $key';
  }

  @override
  String jailDetail_optionOf(String options) {
    return '选项 $options';
  }

  @override
  String jailDetail_unmountConfirm(String display) {
    return '确定卸载 $display 吗？\n（fstab 条目也会一并移除）';
  }

  @override
  String get nbt_title => 'NBT 编辑器';

  @override
  String get nbt_importNbt => '导入 .nbt';

  @override
  String get nbt_pasteSnbt => '粘贴 SNBT';

  @override
  String get nbt_exportNbt => '导出 .nbt';

  @override
  String get nbt_exportViewSnbt => '导出/查看 SNBT';

  @override
  String get nbt_domainTree => '通用树';

  @override
  String get nbt_domainItem => '物品';

  @override
  String get nbt_domainEntity => '实体';

  @override
  String get nbt_domainVillager => '村民交易';

  @override
  String get nbt_domainRcon => '连服务器';

  @override
  String get nbt_mode => '模式';

  @override
  String get nbt_advancedTree => '高级树';

  @override
  String get nbt_simpleMode => '简易模式';

  @override
  String get nbt_treeOnlyAdvanced => '通用树模式仅提供高级树编辑。';

  @override
  String get nbt_searchPath => '搜索路径…';

  @override
  String get nbt_root => '(root)';

  @override
  String get nbt_emptyList => '(空列表)';

  @override
  String get nbt_emptyCompound => '(空 Compound)';

  @override
  String get nbt_editValue => '编辑值';

  @override
  String get nbt_addChild => '添加子节点';

  @override
  String get nbt_type => '类型';

  @override
  String get nbt_keyName => '键名';

  @override
  String get nbt_rootUndeletable => '根节点不可删除';

  @override
  String get nbt_loadFailed => '加载失败';

  @override
  String get nbt_snbtParsed => '已解析 SNBT';

  @override
  String get nbt_currentSnbt => '当前 SNBT';

  @override
  String get nbt_rconHost => '主机';

  @override
  String get nbt_rconPort => '端口';

  @override
  String get nbt_rconPassword => 'RCON 密码';

  @override
  String get nbt_rconConnect => '连接';

  @override
  String get nbt_rconDisconnect => '断开';

  @override
  String nbt_rconConnected(String host, int port) {
    return '已连接 $host:$port';
  }

  @override
  String get nbt_rconDisconnected => '未连接';

  @override
  String get nbt_rconCommandHint => '输入命令（如 /data merge …）';

  @override
  String get nbt_rconSend => '发送';

  @override
  String get nbt_rconEmpty => '暂无命令记录';

  @override
  String get nbt_rconNoResponse => '（无返回内容）';

  @override
  String get nbt_rconInvalidAddress => '主机或端口无效';

  @override
  String nbt_rconConnectFailed(String e) {
    return '连接失败：$e';
  }

  @override
  String get nbt_rconEmptyCommand => '请输入命令';

  @override
  String get nbt_itemId => '物品 ID';

  @override
  String get nbt_itemCount => '数量 Count';

  @override
  String get nbt_itemCustomName => '自定义名称 custom_name';

  @override
  String get nbt_itemLore => 'Lore（逗号分隔）';

  @override
  String get nbt_itemUnbreakable => '是否损坏 Unbreakable';

  @override
  String get nbt_itemFireResistant => '防火 Fire-resistant';

  @override
  String get nbt_itemEnchantments => '附魔（JSON 数组）';

  @override
  String get nbt_itemDamage => '伤害值 damage';

  @override
  String get nbt_entityCustomName => '自定义名称 CustomName';

  @override
  String get nbt_entityHealth => '生命值 Health';

  @override
  String get nbt_entitySilent => '静音 Silent';

  @override
  String get nbt_entityGlowing => '发光 Glowing';

  @override
  String get nbt_entityNoGravity => '无重力 NoGravity';

  @override
  String get nbt_entityInvulnerable => '无敌 Invulnerable';

  @override
  String get nbt_entityPoiCounted => '已捕获 Poicounted';

  @override
  String get nbt_villagerProfession => '职业 profession';

  @override
  String get nbt_villagerLevel => '等级 level（经验）';

  @override
  String get nbt_villagerType => '村民类型 type';

  @override
  String get nbt_villagerOffers => '交易数量 Offers（JSON）';

  @override
  String get configEditor_noConfigFiles => '该目录中暂无配置文件';

  @override
  String get configEditor_configGeneratedAfterStart => '启动服务器后会生成配置文件';

  @override
  String get configEditor_configFiles => '配置文件';

  @override
  String get configEditor_importCsv => '导入CSV注释';

  @override
  String get configEditor_undo => '撤销';

  @override
  String get configEditor_searchHint => '搜索配置项（中英文均可）';

  @override
  String get configEditor_unsavedChanges => '未保存的修改';

  @override
  String get configEditor_discardConfirm => '当前文件有未保存的修改，是否丢弃？';

  @override
  String get configEditor_discard => '丢弃';

  @override
  String get configEditor_parseFailedTextMode => '解析失败，已切换到文本模式';

  @override
  String get configEditor_emptyOrUnparseable => '该文件为空或无法解析为表单，请切换到文本模式编辑';

  @override
  String get remoteTab_selectJarToUpload => '选择要上传的 .jar 文件';

  @override
  String get remoteTab_saveFile => '保存文件';

  @override
  String get remoteTab_deleteFileHint => '将从节点实例中删除该文件。';

  @override
  String get remoteTab_deleteZipHint => '将从节点实例中删除该压缩包。';

  @override
  String get remoteTab_plugins => '插件（plugins/）';

  @override
  String get remoteTab_mods => 'Mod（mods/）';

  @override
  String get remoteTab_metaDetectionHint =>
      '已从 jar 元数据检测（plugin.yml / fabric.mod.json 等）。上传的 .jar 会直接写入节点实例对应目录。';

  @override
  String get remoteTab_fileListHint =>
      '节点未提供插件元数据（版本过旧？），仅显示文件列表。上传的 .jar 会直接写入节点实例对应目录（mods 支持版本子目录，此处统一列出）。';

  @override
  String get remoteTab_uploadJar => '上传 .jar';

  @override
  String get remoteTab_emptyNoDetection => '（空）未检测到插件/Mod';

  @override
  String get remoteTab_download => '下载';

  @override
  String get remoteTab_delete => '删除';

  @override
  String get remoteTab_empty => '（空）';

  @override
  String get remoteTab_selectRestoreZip => '选择要恢复的备份 (.zip)';

  @override
  String get remoteTab_restoreBackupTitle => '恢复备份？';

  @override
  String get remoteTab_restoreBackupContent =>
      '将把压缩包上传到实例根目录并解压，同名文件会被覆盖。建议先停止实例再恢复。';

  @override
  String get remoteTab_restore => '恢复';

  @override
  String get remoteTab_statusCreatingSnapshot => '创建快照中…';

  @override
  String get remoteTab_restoreSnapshotTitle => '恢复快照？';

  @override
  String get remoteTab_statusRestoringSnapshot => '恢复快照中…';

  @override
  String get remoteTab_saveSnapshot => '保存快照';

  @override
  String get remoteTab_statusDownloadingSnapshot => '下载快照中…';

  @override
  String get remoteTab_deleteSnapshotHint => '将从节点快照区永久删除，不可恢复。';

  @override
  String get remoteTab_instanceBackup => '实例备份';

  @override
  String get remoteTab_instanceBackupDesc =>
      '备份在节点端压缩整个实例目录后下载到本地；恢复会覆盖同名文件，建议先停止实例。';

  @override
  String get remoteTab_startBackup => '开始备份';

  @override
  String get remoteTab_restoreBackup => '恢复备份';

  @override
  String get remoteTab_statusProcessing => '处理中…';

  @override
  String get remoteTab_nodeSnapshot => '节点端快照';

  @override
  String remoteTab_nodeSnapshotDesc(String data) {
    return '快照由节点在 $data/backups/<实例> 保管，恢复会先停止实例再覆盖。';
  }

  @override
  String get remoteTab_createSnapshot => '创建快照';

  @override
  String get remoteTab_noSnapshots => '（暂无快照）';

  @override
  String get remoteTab_nodeBackupFiles => '节点端备份文件';

  @override
  String get remoteTab_noZipBackups => '（暂无 .zip 备份文件）';

  @override
  String get remoteTab_backupRestored => '备份已恢复';

  @override
  String nbt_searchResults(int count) {
    return '搜索结果（$count）';
  }

  @override
  String nbt_imported(String name) {
    return '已导入 $name';
  }

  @override
  String nbt_importFailed(String e) {
    return '导入失败：$e';
  }

  @override
  String nbt_parseFailed(String e) {
    return '解析失败：$e';
  }

  @override
  String nbt_exported(String path) {
    return '已导出 $path';
  }

  @override
  String nbt_exportFailed(String e) {
    return '导出失败：$e';
  }

  @override
  String nbt_generateSnbtFailed(String e) {
    return '生成 SNBT 失败：$e';
  }

  @override
  String nbt_searchFailed(String e) {
    return '搜索失败：$e';
  }

  @override
  String nbt_editValueTitle(String type) {
    return '编辑值（$type）';
  }

  @override
  String configEditor_saved(String name) {
    return '已保存 $name';
  }

  @override
  String configEditor_saveFailed(String e) {
    return '保存失败：$e';
  }

  @override
  String configEditor_importedAnnotations(int count) {
    return '已导入 $count 条注释';
  }

  @override
  String configEditor_importFailed(String e) {
    return '导入失败：$e';
  }

  @override
  String configEditor_noMatch(String query) {
    return '未找到匹配「$query」的配置项';
  }

  @override
  String remoteTab_downloadedTo(String path) {
    return '已下载到 $path';
  }

  @override
  String remoteTab_deleteJar(String name) {
    return '删除 $name？';
  }

  @override
  String remoteTab_statusDownloadingEntry(String name) {
    return '下载 $name…';
  }

  @override
  String remoteTab_deleteZip(String name) {
    return '删除 $name？';
  }

  @override
  String remoteTab_restoreSnapshotContent(String name) {
    return '将停止实例并解压覆盖「$name」到实例目录，恢复后实例保持停止。';
  }

  @override
  String remoteTab_deleteSnapshot(String name) {
    return '删除快照 $name？';
  }

  @override
  String get home_mcpRequestTitle => 'AI 申请执行敏感操作';

  @override
  String get home_mcpDeny => '拒绝';

  @override
  String get home_mcpAllow => '允许';

  @override
  String get home_navInstances => '实例';

  @override
  String get home_navNodes => '节点';

  @override
  String get home_navMarket => '市场';

  @override
  String get home_navDatabase => '数据库';

  @override
  String get home_navAi => 'AI';

  @override
  String get home_navFrp => 'FRP';

  @override
  String get home_navHome => '主页';

  @override
  String get home_navContainers => '容器';

  @override
  String get home_navOrchestration => '编排';

  @override
  String get home_newInstance => '新建实例';

  @override
  String get home_nbtEditor => 'NBT 编辑器';

  @override
  String get common_settings => '设置';

  @override
  String get instanceDetail_title => '实例详情';

  @override
  String get instanceDetail_notFound => '实例不存在';

  @override
  String get instanceDetail_adoptedTooltip =>
      '该进程由上次启动的 IriX 遗留，已接管其日志；stdin 已断开，无法发送指令，仅可强制停止';

  @override
  String get instanceDetail_adopted => '已接管';

  @override
  String get instanceDetail_closeAi => '关闭 AI 助手';

  @override
  String get instanceDetail_openAi => '打开 AI 助手';

  @override
  String get instanceDetail_tabOverview => '总览';

  @override
  String get instanceDetail_tabConfig => '配置';

  @override
  String get instanceDetail_tabPlugins => '插件/Mod';

  @override
  String get instanceDetail_tabFiles => '文件';

  @override
  String get instanceDetail_tabBackup => '备份';

  @override
  String get instanceDetail_tabSettings => '设置';

  @override
  String get instanceDetail_commandHintAdopted => '已接管的进程无法发送指令（请使用强制停止）';

  @override
  String get instanceDetail_commandHint => '输入服务器指令（无需 /）后按回车';

  @override
  String get instanceDetail_control => '控制';

  @override
  String get instanceDetail_start => '启动';

  @override
  String get instanceDetail_restart => '重启';

  @override
  String get instanceDetail_stop => '停止';

  @override
  String get instanceDetail_forceStop => '强制停止';

  @override
  String get instanceDetail_currentStatus => '当前状态';

  @override
  String get instanceDetail_adoptedStatusNote =>
      '该进程由上次启动的 IriX 遗留，已接管其日志；stdin 已断开，无法发送指令。';

  @override
  String get instanceDetail_selectAtLeastOne => '请至少选择一个文件或文件夹';

  @override
  String get instanceDetail_backupCancelled => '备份已取消';

  @override
  String get instanceDetail_selectAll => '全选';

  @override
  String get instanceDetail_emptyRoot => '根目录为空';

  @override
  String get instanceDetail_folder => '文件夹';

  @override
  String get instanceDetail_file => '文件';

  @override
  String get instanceDetail_startBackup => '开始备份';

  @override
  String get instanceDetail_backingUp => '正在备份...';

  @override
  String get instanceDetail_startCommand => '启动命令';

  @override
  String get instanceDetail_startCommandHelper =>
      '如：java -jar paper.jar nogui（内存与优化参数由下方注入，无需手写 -Xmx）';

  @override
  String get instanceDetail_deleteInstance => '删除实例';

  @override
  String get instanceDetail_stopBeforeSwitch => '请先停止服务器再切换运行方式';

  @override
  String get instanceDetail_runMode => '运行方式';

  @override
  String get instanceDetail_nativeProcess => '原生进程';

  @override
  String get instanceDetail_nativeProcessDesc => '直接以 java 进程运行（默认）';

  @override
  String get instanceDetail_dockerContainer => 'Docker 容器';

  @override
  String get instanceDetail_dockerDesc => '服务器运行在 Docker 容器中，启停/控制台/文件走容器';

  @override
  String get instanceDetail_dockerNotFound =>
      '未检测到 Docker CLI，请先安装并启动 Docker Desktop';

  @override
  String get instanceDetail_unavailable => '不可用';

  @override
  String get instanceDetail_containerConfig => '容器配置';

  @override
  String get instanceDetail_containerConfigSaved => '容器配置已保存';

  @override
  String get instanceDetail_image => '镜像';

  @override
  String get instanceDetail_imageHelper => '如 itzg/minecraft-server:latest';

  @override
  String get instanceDetail_containerName => '容器名称（留空自动生成）';

  @override
  String get instanceDetail_portMappingHelper =>
      '宿主机端口:容器端口，多个用逗号分隔，如 25565:25565, 8123:8123';

  @override
  String get instanceDetail_volumeMountHelper => '宿主机路径:容器路径；留空默认挂载实例目录到 /data';

  @override
  String get instanceDetail_workdirHelper => '如 /data，强制在数据目录启动';

  @override
  String get instanceDetail_containerNameDerived =>
      '容器由实例名派生，如 xmc-<名称>-<id后缀>';

  @override
  String get instanceDetail_deleteInstanceConfirm => '确定要删除此实例吗？';

  @override
  String get instanceDetail_deleteFiles => '同时删除服务器文件';

  @override
  String get instanceDetail_deleteFilesDesc =>
      '勾选后将删除服务器根目录下的所有文件，包括世界、配置和核心。此操作不可撤销。';

  @override
  String get instanceDetail_nameUpdated => '实例名称已更新';

  @override
  String get instanceDetail_instanceName => '实例名称';

  @override
  String get instanceDetail_backupCompressionLevel => '备份压缩级别';

  @override
  String get instanceDetail_compressionLevelDesc =>
      '级别越低压缩越快但文件更大，级别越高压缩比越好但更慢。0=不压缩(仅存储)，6=标准，9=最佳压缩比。';

  @override
  String get instanceDetail_eulaAccepted => '已同意 EULA';

  @override
  String get instanceDetail_eulaRevoked => '已撤销 EULA 同意';

  @override
  String get instanceDetail_eulaTitle => 'EULA 最终用户许可协议';

  @override
  String get instanceDetail_eulaNotFound => '未找到 eula.txt，将在同意后自动创建。';

  @override
  String get instanceDetail_eulaAccept => '同意 Mojang EULA';

  @override
  String get instanceDetail_eulaAcceptedSubtitle => '已同意，服务器可正常启动';

  @override
  String get instanceDetail_eulaNotAcceptedSubtitle => '未同意，服务器启动后将自动退出';

  @override
  String get instanceDetail_eulaNote =>
      '同意后将写入 eula=true 到 eula.txt。详见 Mojang EULA。';

  @override
  String get nodeDetail_notFoundOrDeleted => '节点不存在或已被删除';

  @override
  String get nodeDetail_tabOverview => '概览';

  @override
  String get nodeDetail_tabInstances => '实例';

  @override
  String get nodeDetail_tabUsers => '用户';

  @override
  String get nodeDetail_tabOps => '运维';

  @override
  String get nodeDetail_title => '节点';

  @override
  String get nodeDetail_launchLocal => '启动本地节点';

  @override
  String get nodeDetail_cannotLaunch => '无法启动';

  @override
  String get nodeDetail_hostInfo => '主机信息';

  @override
  String get nodeDetail_hostname => '主机名';

  @override
  String get nodeDetail_system => '系统';

  @override
  String get nodeDetail_platform => '平台';

  @override
  String get nodeDetail_uptime => '运行时间';

  @override
  String get nodeDetail_resourceUsage => '资源占用';

  @override
  String get nodeDetail_memory => '内存';

  @override
  String get nodeDetail_cpu => 'CPU';

  @override
  String get nodeDetail_nodeProcessMemory => '节点进程内存';

  @override
  String get nodeDetail_nodeVersion => '节点版本';

  @override
  String get nodeDetail_instanceStats => '实例统计';

  @override
  String get nodeDetail_daemons => '守护进程';

  @override
  String get nodeDetail_daemonList => '守护进程列表';

  @override
  String get nodeDetail_versionUnknown => '版本未知';

  @override
  String get nodeDetail_noDaemonId => '无法确定守护进程 ID，请检查节点连接';

  @override
  String get nodeDetail_selectDaemonToManage => '选择守护进程后管理其实例';

  @override
  String get nodeDetail_newInstance => '新建实例';

  @override
  String get nodeDetail_noInstances => '暂无实例\n点击右上角「新建实例」创建';

  @override
  String get nodeDetail_cwdUnknown => '工作目录未知';

  @override
  String get nodeDetail_onlinePlayers => '在线玩家  /  ';

  @override
  String get nodeDetail_start => '启动';

  @override
  String get nodeDetail_stop => '停止';

  @override
  String get nodeDetail_restart => '重启';

  @override
  String get nodeDetail_kill => '强杀';

  @override
  String get nodeDetail_userManagement => '用户管理（面板 API）';

  @override
  String get nodeDetail_newUser => '新建用户';

  @override
  String get nodeDetail_noUsers => '暂无用户';

  @override
  String get nodeDetail_admin => '管理员';

  @override
  String get nodeDetail_normalUser => '普通用户';

  @override
  String get nodeDetail_setAdmin => '设为管理员';

  @override
  String get nodeDetail_setNormalUser => '设为普通用户';

  @override
  String get nodeDetail_unban => '解除禁用';

  @override
  String get nodeDetail_create => '创建';

  @override
  String get nodeDetail_username => '用户名';

  @override
  String get nodeDetail_password => '密码';

  @override
  String get nodeDetail_permission => '权限';

  @override
  String get nodeDetail_instanceName => '实例名称';

  @override
  String get nodeDetail_workdirAbsolute => '工作目录（服务器上的绝对路径）';

  @override
  String get nodeDetail_serverCommandHelper =>
      '启动命令（如 java -Xmx2G -jar server.jar nogui）';

  @override
  String get nodeDetail_processType => '进程类型';

  @override
  String get nodeDetail_processUniversal => '通用（直接运行进程）';

  @override
  String get nodeDetail_processDocker => 'Docker（容器内运行）';

  @override
  String get nodeDetail_dockerImage => 'Docker 镜像（如 mcsm-ubuntu:22.04）';

  @override
  String get nodeDetail_memoryLimit => '内存限制（MB）';

  @override
  String get nodeDetail_networkMode => '网络模式';

  @override
  String get nodeDetail_portMappingHelper => '端口映射（逗号分隔，如 25565:25565/tcp）';

  @override
  String get nodeDetail_extraVolumes => '额外挂载卷（逗号分隔，如 /data:/data）';

  @override
  String get nodeDetail_containerNameOptional => '容器名称（可留空自动生成）';

  @override
  String get nodeDetail_importFailed => '导入失败';

  @override
  String get nodeDetail_gomaxprocs => 'GOMAXPROCS';

  @override
  String get nodeDetail_gcPercent => 'GC 百分比';

  @override
  String get nodeDetail_cpuUsage => 'CPU 占用';

  @override
  String get nodeDetail_goroutines => 'goroutine 数';

  @override
  String get nodeDetail_heapMemory => '堆内存';

  @override
  String get nodeDetail_cpuCores => 'CPU 核数';

  @override
  String get nodeDetail_nodeLoad => '节点负载';

  @override
  String get nodeDetail_importInstanceTitle => '从目录导入实例';

  @override
  String get nodeDetail_importInstanceDesc => '指定节点侧已存在的服务端目录，节点扫描特征后创建实例。';

  @override
  String get nodeDetail_import => '导入';

  @override
  String get nodeDetail_downloadCoreTitle => '下载服务端核心到实例';

  @override
  String get nodeDetail_downloadCoreDesc =>
      '节点直连 URL 下载核心 jar 到实例根目录（支持 sha512 校验）。';

  @override
  String get nodeDetail_downloadCore => '下载核心';

  @override
  String get nodeDetail_nodeLoadDesc =>
      '守护进程自身负载调谐状态（idle/normal/busy、GOMAXPROCS、GC）。';

  @override
  String get nodeDetail_view => '查看';

  @override
  String get nodeDetail_auditLog => '审计日志';

  @override
  String get nodeDetail_auditLogDesc => '记录每一次 API 请求（来源 IP、方法、路径、状态码、耗时）。';

  @override
  String get nodeDetail_javaRuntime => 'Java 运行时';

  @override
  String get nodeDetail_noJavaRuntime => '（未检测到 Java 运行时）';

  @override
  String get nodeDetail_unavailableParen => '（不可用）';

  @override
  String get nodeDetail_processing => '处理中…';

  @override
  String get nodeDetail_instanceNameOptional => '实例名（可空，默认取目录名）';

  @override
  String get nodeDetail_nodeDirPath => '节点侧目录绝对路径';

  @override
  String get nodeDetail_nodeDirPathHint => '如 /home/mc/server';

  @override
  String get nodeDetail_targetUuid => '目标实例 UUID';

  @override
  String get nodeDetail_downloadUrl => '下载链接 (http/https)';

  @override
  String get nodeDetail_fileName => '文件名（如 server.jar）';

  @override
  String get nodeDetail_sha512 => 'sha512 校验（可选）';

  @override
  String get nodeDetail_startDownload => '开始下载';

  @override
  String get nodeDetail_auditLogRecent => '审计日志（最近 200 行）';

  @override
  String get nodeDetail_noAuditLog => '（无审计日志）';

  @override
  String get nodeDetail_uninstall => '卸载';

  @override
  String instanceDetail_startFailed(String error) {
    return '启动失败：$error';
  }

  @override
  String instanceDetail_restartFailed(String error) {
    return '重启失败：$error';
  }

  @override
  String instanceDetail_backupSaved(String path) {
    return '备份已保存到 $path';
  }

  @override
  String instanceDetail_backupFailed(String error) {
    return '备份失败：$error';
  }

  @override
  String instanceDetail_errorCode(int code) {
    return '错误码 $code';
  }

  @override
  String instanceDetail_selectedCount(int selected, int total) {
    return '已选择 $selected / $total 项';
  }

  @override
  String instanceDetail_switchedToMode(String mode) {
    return '已切换为「$mode」运行';
  }

  @override
  String instanceDetail_eulaWriteFailed(String error) {
    return '写入 eula.txt 失败：$error';
  }

  @override
  String nodeDetail_onlineWithAddr(String address) {
    return '节点在线 · $address';
  }

  @override
  String nodeDetail_offlineWithError(String error) {
    return '节点离线：$error';
  }

  @override
  String nodeDetail_notLocalAddress(String name) {
    return '「$name」不是本地地址，请确认 irix-node 已在该服务器上运行。';
  }

  @override
  String nodeDetail_cannotGetInfo(String url) {
    return '无法获取节点信息（$url）';
  }

  @override
  String nodeDetail_daemonCount(int count) {
    return '$count 个';
  }

  @override
  String nodeDetail_runningTotal(int running, int total) {
    return '运行 $running / 共 $total';
  }

  @override
  String nodeDetail_daemonListLine(
    String status,
    String version,
    String ip,
    int port,
  ) {
    return '$status · $version · $ip:$port';
  }

  @override
  String nodeDetail_instanceCount(int count) {
    return '共 $count 个实例';
  }

  @override
  String nodeDetail_deleteUserConfirm(String username) {
    return '删除用户「$username」？';
  }

  @override
  String nodeDetail_registered(String time) {
    return '注册 $time';
  }

  @override
  String nodeDetail_instancesCount(int count) {
    return '实例 $count 个';
  }

  @override
  String nodeDetail_installingJdk(int major) {
    return '安装 JDK $major 中…';
  }

  @override
  String nodeDetail_jdkInstalled(int major) {
    return 'JDK $major 安装完成';
  }

  @override
  String nodeDetail_jdkInstallFailed(int major) {
    return 'JDK $major 安装失败';
  }

  @override
  String nodeDetail_uninstallJdkTitle(int major) {
    return '卸载 JDK $major？';
  }

  @override
  String nodeDetail_uninstallJdkContent(String data) {
    return '将从节点 $data/jdk 删除该版本。';
  }

  @override
  String nodeDetail_importedInstance(String uuid) {
    return '已导入实例 $uuid，请在「实例」标签页查看';
  }

  @override
  String nodeDetail_importFailedWith(String error) {
    return '导入失败：$error';
  }

  @override
  String nodeDetail_coreDownloadStarted(String jobId) {
    return '已开始下载核心（任务 $jobId），进度见节点日志';
  }

  @override
  String nodeDetail_coreDownloadFailed(String error) {
    return '核心下载失败：$error';
  }

  @override
  String nodeDetail_loadFailed(String error) {
    return '读取负载失败：$error';
  }

  @override
  String nodeDetail_auditFailed(String error) {
    return '读取审计日志失败：$error';
  }

  @override
  String nodeDetail_javaRuntimeDesc(String data) {
    return '检测节点上的 Java 安装；可安装 Adoptium JDK 到 $data/jdk。';
  }

  @override
  String nodeDetail_installJdk(int major) {
    return '安装 JDK $major';
  }

  @override
  String get frp_remotePortLabel => '远程端口';

  @override
  String get nodeDetail_cannotConnect => '无法连接';

  @override
  String nodeDetail_uptimeDaysHours(int days, int hours) {
    return '$days天 $hours小时';
  }

  @override
  String nodeDetail_uptimeHoursMinutes(int hours, int minutes) {
    return '$hours小时 $minutes分钟';
  }

  @override
  String nodeDetail_uptimeMinutes(int minutes) {
    return '$minutes分钟';
  }

  @override
  String get nodeDetail_startCommandHelper =>
      '启动命令（如 java -Xmx2G -jar server.jar nogui）';

  @override
  String get remoteTab_statusListRoot => '获取实例根目录列表…';

  @override
  String get remoteTab_statusCompressing => '节点端压缩实例目录…（大实例可能较慢）';

  @override
  String get remoteTab_saveBackup => '保存备份';

  @override
  String get remoteTab_statusDownloading => '下载备份…';

  @override
  String remoteTab_backupSaved(String path) {
    return '备份已保存到 $path';
  }

  @override
  String get clusterHome_title => '主页';

  @override
  String get clusterHome_refreshStatus => '刷新状态';

  @override
  String get clusterHome_addNode => '添加节点';

  @override
  String get clusterHome_noNodes => '还没有节点，点击右上角 + 添加';

  @override
  String get clusterHome_noNodesHint => '多机模式需要至少 2 个节点（MCSM 面板或 IriX 本地节点）';

  @override
  String get clusterHome_monitorMutual => '节点互相监控';

  @override
  String get clusterHome_monitorNoEligible =>
      '节点 ≥3 台，但均为 MCSM，无可用监控节点（MCSM 不支持节点互联）';

  @override
  String get clusterHome_monitorInsufficient => '至少需要 2 个节点才能形成集群';

  @override
  String get clusterHome_networkThroughput => '网络吞吐（所有节点）';

  @override
  String get clusterHome_resourceOverview => '节点资源总览';

  @override
  String get clusterHome_colNode => '节点';

  @override
  String get clusterHome_colCpu => 'CPU';

  @override
  String get clusterHome_colMemory => '内存';

  @override
  String get clusterHome_colDisk => '磁盘';

  @override
  String get clusterHome_total => '合计';

  @override
  String get clusterHome_monitor => '监控';

  @override
  String clusterHome_cpuTooltip(Object pct) {
    return 'CPU $pct%';
  }

  @override
  String clusterHome_memoryTooltip(Object detail, Object pct) {
    return '内存 $pct%（$detail）';
  }

  @override
  String clusterHome_diskTooltip(Object detail, Object pct) {
    return '磁盘 $pct%（$detail）';
  }

  @override
  String get clusterInstances_title => '实例管理';

  @override
  String get clusterInstances_newInstance => '新建实例';

  @override
  String get clusterInstances_empty => '暂无集群实例，点击右上角「新建实例」';

  @override
  String get clusterInstances_noNodeToMigrate => '没有其它节点可迁移';

  @override
  String get clusterInstances_node => '节点';

  @override
  String get clusterInstances_workdir => '工作目录（服务器上的绝对路径）';

  @override
  String get clusterInstances_autoAllocate => '自动（按资源分配）';

  @override
  String get clusterInstances_newClusterInstance => '新建集群实例';

  @override
  String get clusterInstances_selectMigrateTarget => '选择迁移目标节点';

  @override
  String get clusterInstances_migrate => '迁移';

  @override
  String get clusterContainer_noNodes => '还没有节点';

  @override
  String get clusterContainer_noNodesHint =>
      '添加 Linux 节点管理 Docker、添加 FreeBSD 节点管理 Bastille';

  @override
  String get clusterContainer_addNode => '添加节点';

  @override
  String get clusterContainer_node => '节点';

  @override
  String get clusterContainer_onlineDetecting => '在线 · 探测中…';

  @override
  String clusterContainer_nodeOffline(Object name) {
    return '节点离线：$name';
  }

  @override
  String get clusterOrch_title => '编排服务';

  @override
  String get clusterOrch_subtitle => 'K8s 风格：自动修复崩溃 · 按在线人数弹性开服 · 跨物理机迁移存档';

  @override
  String get clusterOrch_reconcileNow => '立即对账';

  @override
  String get clusterOrch_newService => '新建服务';

  @override
  String get clusterOrch_noServices => '还没有编排服务';

  @override
  String get clusterOrch_noServicesHint =>
      '新建服务后，引擎将自动调度副本到 Docker / Bastille 节点';

  @override
  String get clusterOrch_migrationTasks => '迁移任务';

  @override
  String get clusterOrch_runtimeBastille => 'Bastille';

  @override
  String get clusterOrch_runtimeDocker => 'Docker';

  @override
  String get clusterOrch_scaleDown => '缩容';

  @override
  String get clusterOrch_scaleUp => '扩容';

  @override
  String get clusterOrch_migrateArchive => '迁移存档到其它节点';

  @override
  String get clusterOrch_deleteServiceMenuItem => '删除服务';

  @override
  String get clusterOrch_autoHeal => '自动修复崩溃';

  @override
  String get clusterOrch_autoscale => '弹性开服';

  @override
  String get clusterOrch_noSchedulableNode => '无满足条件的节点';

  @override
  String get clusterOrch_continueMigration => '继续执行';

  @override
  String get clusterOrch_cancelMigration => '取消迁移';

  @override
  String get clusterOrch_newServiceDialog => '新建编排服务';

  @override
  String get clusterOrch_serviceName => '服务名称';

  @override
  String get clusterOrch_runtime => '运行时';

  @override
  String get clusterOrch_runtimeDockerLinux => 'Docker（Linux 节点）';

  @override
  String get clusterOrch_runtimeBastilleFbsd => 'Bastille（FreeBSD 节点）';

  @override
  String get clusterOrch_imageOrRelease => '镜像 / 发行版';

  @override
  String get clusterOrch_imageHintRelease => '如 14.2-RELEASE';

  @override
  String get clusterOrch_imageHintDocker => '如 itzg/minecraft-server:latest';

  @override
  String get clusterOrch_portsMapping => '端口映射（扩容时宿主端口按序号顺延）';

  @override
  String get clusterOrch_volumeMount => '数据目录挂载（宿主机:容器内）';

  @override
  String get clusterOrch_volumeMountHint => '如 /data/mc-survival:/data';

  @override
  String get clusterOrch_worldDir => '世界存档目录（容器内，迁移对象）';

  @override
  String get clusterOrch_bastilleIpBase => 'IP 基址（副本按序号顺延，如 .50 → .51）';

  @override
  String get clusterOrch_minReplicas => '最小副本';

  @override
  String get clusterOrch_desiredReplicas => '期望副本';

  @override
  String get clusterOrch_maxReplicas => '最大副本';

  @override
  String get clusterOrch_autoscaleDesc => '弹性开服（按在线人数扩缩容）';

  @override
  String get clusterOrch_targetPlayersPerReplica => '每副本目标在线人数';

  @override
  String get clusterOrch_autoHealDesc => '自动修复崩溃（指数退避重启）';

  @override
  String get clusterOrch_migrateToPhysical => '迁移存档到其它物理机';

  @override
  String get clusterOrch_replica => '副本';

  @override
  String get clusterOrch_targetNode => '目标节点';

  @override
  String get clusterOrch_migrateFlow =>
      '迁移流程：停止副本 → 压缩世界存档 → 传输 → 目标节点恢复 → 重建并启动。';

  @override
  String get clusterOrch_startMigration => '开始迁移';

  @override
  String clusterOrch_serviceCreated(Object name) {
    return '服务已创建：$name';
  }

  @override
  String clusterOrch_createFailed(Object e) {
    return '创建失败：$e';
  }

  @override
  String clusterOrch_updateFailed(Object e) {
    return '更新失败：$e';
  }

  @override
  String clusterOrch_deleteService(Object name) {
    return '删除服务 $name';
  }

  @override
  String get clusterOrch_deleteServiceConfirm => '将销毁该服务的全部副本（容器 / jail），确定继续？';

  @override
  String get clusterOrch_migrateNeedTwoNodes => '迁移需要至少 2 个节点';

  @override
  String get clusterOrch_migrationCreated => '迁移任务已创建';

  @override
  String clusterOrch_migrateFailed(Object e) {
    return '迁移失败：$e';
  }

  @override
  String clusterOrch_deleteFailed(Object e) {
    return '删除失败：$e';
  }

  @override
  String get clusterOrch_nameAndImageRequired => '名称与镜像 / 发行版不能为空';

  @override
  String clusterOrch_replicaPending(Object indexNo) {
    return 'r$indexNo · 待调度';
  }

  @override
  String clusterOrch_replicaRunning(Object indexNo, Object nodeId) {
    return 'r$indexNo · $nodeId（运行中）';
  }

  @override
  String remoteInstance_deleteTitle(Object name) {
    return '删除实例「$name」？';
  }

  @override
  String get remoteInstance_deleteContent => '同时删除实例文件需要面板 API 权限支持。';

  @override
  String get remoteInstance_tabConsole => '控制台';

  @override
  String get remoteInstance_noLogOutput => '（暂无日志输出）';

  @override
  String get remoteInstance_commandInputHint => '输入命令（如 say hello），回车发送';

  @override
  String get remoteInstance_sendCommand => '发送命令';

  @override
  String get remoteInstance_fInstanceId => '实例 ID';

  @override
  String get remoteInstance_fName => '名称';

  @override
  String get remoteInstance_fStartCommand => '启动命令';

  @override
  String get remoteInstance_fStopCommand => '停止命令';

  @override
  String get remoteInstance_fWorkdir => '工作目录';

  @override
  String get remoteInstance_fType => '类型';

  @override
  String get remoteInstance_fProcessType => '进程类型';

  @override
  String get remoteInstance_fFileEncoding => '文件编码';

  @override
  String get remoteInstance_fInputEncoding => '输入编码';

  @override
  String get remoteInstance_fOutputEncoding => '输出编码';

  @override
  String get remoteInstance_fAutoStart => '自动启动';

  @override
  String get remoteInstance_fAutoRestart => '自动重启';

  @override
  String get remoteInstance_fStartCount => '启动次数';

  @override
  String get remoteInstance_fPid => '进程 PID';

  @override
  String get remoteInstance_fContainerName => '容器名称';

  @override
  String get remoteInstance_fImage => '镜像';

  @override
  String get remoteInstance_fMemoryLimit => '内存限制';

  @override
  String get remoteInstance_fPortMapping => '端口映射';

  @override
  String get remoteInstance_fExtraVolumes => '额外挂载卷';

  @override
  String get remoteInstance_fNetworkMode => '网络模式';

  @override
  String get remoteInstance_editConfig => '编辑配置';

  @override
  String get remoteInstance_editConfigDialog => '编辑实例配置';

  @override
  String get remoteInstance_autoRestartToggle => '崩溃后自动重启';

  @override
  String get remoteInstance_processUniversal => '通用（直接运行进程）';

  @override
  String get remoteInstance_processDocker => 'Docker（容器内运行）';

  @override
  String get remoteInstance_dockerImage => 'Docker 镜像（如 mcsm-ubuntu:22.04）';

  @override
  String get remoteInstance_memoryLimitMb => '内存限制（MB）';

  @override
  String get remoteInstance_portsMapping => '端口映射（逗号分隔，如 25565:25565/tcp）';

  @override
  String get remoteInstance_extraVolumes => '额外挂载卷（逗号分隔，如 /data:/data）';

  @override
  String get remoteInstance_containerNameAuto => '容器名称（可留空自动生成）';

  @override
  String get remoteFile_noDaemonId => '无法确定守护进程 ID';

  @override
  String get remoteFile_newFolder => '新建文件夹';

  @override
  String get remoteFile_folderName => '文件夹名称';

  @override
  String get remoteFile_newFile => '新建文件';

  @override
  String get remoteFile_fileName => '文件名称';

  @override
  String get remoteFile_selectFilesToUpload => '选择要上传的文件';

  @override
  String get remoteFile_saveFile => '保存文件';

  @override
  String get remoteFile_fileTooLarge => '文件过大（>2MB），请下载后编辑';

  @override
  String remoteFile_editFile(Object name) {
    return '编辑 $name';
  }

  @override
  String get remoteFile_saved => '已保存';

  @override
  String remoteFile_rename(Object name) {
    return '重命名 $name';
  }

  @override
  String get remoteFile_newName => '新名称';

  @override
  String remoteFile_compress(Object name) {
    return '压缩 $name';
  }

  @override
  String get remoteFile_archiveName => '压缩包文件名';

  @override
  String get remoteFile_folder => '文件夹';

  @override
  String get remoteFile_download => '下载';

  @override
  String get remoteFile_edit => '编辑';

  @override
  String get remoteFile_renameAction => '重命名';

  @override
  String get remoteFile_unzipHere => '解压到当前目录';

  @override
  String get remoteFile_compressZip => '压缩为 ZIP';

  @override
  String clusterHome_monitorAssigned(String name) {
    return '已指定监控节点：$name';
  }

  @override
  String clusterHome_nodeCount(int count) {
    return '$count 台节点';
  }

  @override
  String clusterHome_systemInfo(String sys, String ver) {
    return '系统：$sys$ver';
  }

  @override
  String clusterInstances_cannotOpenDetail(String e) {
    return '无法打开详情: $e';
  }

  @override
  String clusterInstances_nodeOf(String name) {
    return '节点：$name';
  }

  @override
  String clusterInstances_crashLine(int count, String sync) {
    return '崩溃 $count 次 · 上次同步 $sync';
  }

  @override
  String clusterContainer_onlineWith(String runtime) {
    return '在线 · $runtime';
  }

  @override
  String clusterOrch_replicaStat(
    int running,
    int desired,
    int players,
    String avg,
  ) {
    return '$running/$desired 副本 · 在线 $players（均 $avg）';
  }

  @override
  String clusterOrch_scaleTarget(int target, int down, int up) {
    return '目标 $target/副本 · 阈值 $down~$up';
  }

  @override
  String remoteInstance_downloadedTo(String path) {
    return '已下载到 $path';
  }

  @override
  String get market_typePlugin => '插件';

  @override
  String get market_sortRelevance => '相关度';

  @override
  String get market_sortDownloads => '下载量';

  @override
  String get market_sortFollows => '关注数';

  @override
  String get market_sortNewest => '最新发布';

  @override
  String get market_sortUpdated => '最近更新';

  @override
  String get market_searchHint => '搜索 Mod / 插件...';

  @override
  String get market_type => '类型';

  @override
  String get market_sort => '排序';

  @override
  String get market_loader => '核心';

  @override
  String get market_all => '全部';

  @override
  String get market_gameVersion => '游戏版本';

  @override
  String get market_noResults => '未找到相关项目';

  @override
  String get market_downloads => '下载';

  @override
  String get market_stars => '收藏';

  @override
  String get hangar_downloadRejected => '下载被拒绝：文件名包含非法路径字符';

  @override
  String get hangar_viewPath => '查看路径';

  @override
  String get hangar_description => '描述';

  @override
  String get hangar_notFound => '未找到项目';

  @override
  String get hangar_downloads => '下载';

  @override
  String get hangar_stars => '收藏';

  @override
  String get hangar_platform => '平台';

  @override
  String get mod_downloadRejected => '下载被拒绝：文件名为空或包含非法路径字符';

  @override
  String get mod_openDirectory => '打开目录';

  @override
  String get mod_notFound => '未找到项目';

  @override
  String get mod_description => '描述';

  @override
  String get mod_versionList => '版本列表';

  @override
  String get mod_downloads => '下载';

  @override
  String get mod_follows => '关注';

  @override
  String get pluginsUI_empty => '暂无插件 / Mod';

  @override
  String get pluginsUI_emptyHint => '将插件放入 plugins/、Mod 放入 mods/ 后重新扫描';

  @override
  String get pluginsUI_sectionPlugins => '插件';

  @override
  String get pluginsUI_sectionMods => 'Mod';

  @override
  String get pluginsUI_kindPlugin => '插件';

  @override
  String get pluginsUI_noConfig => '无配置';

  @override
  String get pluginsUI_configOnly => '仅配置';

  @override
  String get download_title => '下载核心';

  @override
  String get download_step1 => '第一步 · 选择核心与版本';

  @override
  String get download_source => '下载来源';

  @override
  String get download_mslSource => 'MSL 镜像源';

  @override
  String get download_mslAttribution => '本服务由 MSL 开服器提供';

  @override
  String get download_serverCore => '服务器核心';

  @override
  String get download_selectCore => '请选择核心';

  @override
  String get download_serverVersion => '服务器版本';

  @override
  String get download_selectCoreFirst => '请先选择核心';

  @override
  String get download_noVersionsForCore => '该核心暂无可用版本';

  @override
  String get download_selectVersion => '请选择版本';

  @override
  String get download_nextStep => '下一步';

  @override
  String get download_scenario => '适用场景';

  @override
  String download_scenarioWithCategory(String scenario, String category) {
    return '$scenario（$category）';
  }

  @override
  String get download_loadFailed => '加载失败';

  @override
  String get download_description => '简介';

  @override
  String get download_downloadFailed => '下载失败';

  @override
  String get download_step2 => '第二步 · 下载核心文件';

  @override
  String get download_downloadingHint => '正在下载…请勿离开';

  @override
  String get dbScreen_saved => '已保存';

  @override
  String get dbScreen_deleteTitle => '删除连接';

  @override
  String get dbScreen_deleted => '已删除';

  @override
  String get dbScreen_connectionFailed => '连接失败';

  @override
  String get dbScreen_title => '数据库';

  @override
  String get dbScreen_addConnection => '添加连接';

  @override
  String get dbScreen_manageHint =>
      '管理 MySQL / MariaDB / PostgreSQL / Redis 服务器连接';

  @override
  String get dbScreen_emptyTitle => '还没有数据库连接';

  @override
  String get dbScreen_emptyAddHint => '点击右上角添加';

  @override
  String get dbScreen_connect => '连接';

  @override
  String get dbScreen_nameRequired => '请输入名称';

  @override
  String get dbScreen_hostRequired => '请输入主机地址';

  @override
  String get dbScreen_portRange => '端口需在 1-65535 之间';

  @override
  String get dbScreen_editTitle => '编辑连接';

  @override
  String get dbScreen_host => '主机';

  @override
  String get dbScreen_hostHint => '例如 127.0.0.1';

  @override
  String get dbScreen_port => '端口';

  @override
  String get dbScreen_usernameOptional => '用户名（可选）';

  @override
  String get dbScreen_passwordOptional => '密码（可选）';

  @override
  String get dbScreen_databaseNameOptional => '数据库名（可选）';

  @override
  String get dbScreen_useSsl => '使用 SSL 连接';

  @override
  String get dbScreen_sslSubtitle =>
      '加密传输（MySQL/MariaDB/PostgreSQL/Redis，验证服务器证书）';

  @override
  String get dbScreen_sslOffWarning => '远程地址未启用 SSL：数据库密码与数据将以明文传输，存在被窃听风险。';

  @override
  String get nodes_title => '节点';

  @override
  String get nodes_refreshStatus => '刷新状态';

  @override
  String get nodes_addNode => '添加节点';

  @override
  String get nodes_empty => '还没有节点，点击右上角 + 添加';

  @override
  String get nodes_emptyHint =>
      'MCSM：连接 MCSManager 面板\nNode：本地 Go 语言节点（node/ 目录）';

  @override
  String hangar_installedToNode(String nodeName) {
    return '已安装到节点 $nodeName 的 plugins/';
  }

  @override
  String hangar_downloadedTo(String path) {
    return '已下载到 $path';
  }

  @override
  String hangar_directory(String path) {
    return '目录: $path';
  }

  @override
  String hangar_downloadFailed(String error) {
    return '下载失败: $error';
  }

  @override
  String hangar_publishedOn(String date) {
    return '发布于 $date';
  }

  @override
  String hangar_versionList(int count) {
    return '版本列表 ($count)';
  }

  @override
  String mod_downloadFailed(String error) {
    return '下载失败: $error';
  }

  @override
  String mod_downloadedTo(String path) {
    return '已下载到 $path';
  }

  @override
  String mod_installedToNode(String nodeName, String dir) {
    return '已安装到节点 $nodeName 的 $dir/';
  }

  @override
  String mod_directory(String path) {
    return '目录: $path';
  }

  @override
  String mod_publishedOn(String date) {
    return '发布于 $date';
  }

  @override
  String pluginsUI_noConfigFiles(String name) {
    return '$name 暂无可管理的配置文件';
  }

  @override
  String download_downloaded(String size) {
    return '已下载 $size';
  }

  @override
  String download_speed(String speed) {
    return '速度 $speed/s';
  }

  @override
  String download_coreFile(String fileName) {
    return '核心文件：$fileName';
  }

  @override
  String dbScreen_deleteConfirm(String name) {
    return '确定删除 \"$name\"？此操作不会影响远程服务器。';
  }

  @override
  String get newInstance_download => '下载';

  @override
  String get newInstance_downloadDesc => '自动下载核心并新建服务器实例';

  @override
  String get newInstance_import => '导入';

  @override
  String get newInstance_importDesc => '导入一个服务器核心新建服务器实例';

  @override
  String get importCore_title => '导入核心';

  @override
  String get importCore_coreFile => '核心文件';

  @override
  String get importCore_coreFileHint => '选择 .jar 核心文件';

  @override
  String get importCore_browse => '浏览';

  @override
  String get importCore_rootPath => '服务器根目录路径';

  @override
  String get importCore_rootPathHint => '选择或输入服务器根目录';

  @override
  String get importCore_startCommandHint => 'java -Xmx2G -jar <jar文件名> nogui';

  @override
  String get importCore_creating => '创建中…';

  @override
  String get importCore_createInstance => '创建实例';

  @override
  String get importCore_desc => '导入已下载的核心 .jar 文件并基于它创建一个新实例。';

  @override
  String get importCore_fillAllFields => '请填写核心文件、服务器根目录路径与启动命令';

  @override
  String get importInstance_title => '导入实例';

  @override
  String get importInstance_instanceName => '实例名称';

  @override
  String get importInstance_instanceNameHint => '留空则自动分配随机名称';

  @override
  String get importInstance_rootPath => '服务器根目录路径';

  @override
  String get importInstance_rootPathHint => '选择或输入服务器根目录';

  @override
  String get importInstance_startCommandHint =>
      'java -Xmx2G -jar server.jar nogui';

  @override
  String get importInstance_browse => '浏览';

  @override
  String get importInstance_creating => '创建中…';

  @override
  String get importInstance_createInstance => '创建实例';

  @override
  String get importInstance_desc => '导入一个已存在的服务器目录，使用其原有文件结构。';

  @override
  String get importInstance_fillRequired => '请填写服务器根目录路径与启动命令';

  @override
  String get trash_title => '回收站';

  @override
  String get trash_purge => '清空';

  @override
  String get trash_empty => '回收站为空';

  @override
  String get trash_purgeTitle => '清空回收站';

  @override
  String get trash_purgeAllConfirm => '确定要永久删除所有实例回收站中的文件吗？此操作不可撤销。';

  @override
  String get trash_purgeScopeConfirm => '确定要永久删除该实例回收站中的所有文件吗？此操作不可撤销。';

  @override
  String get trash_purged => '回收站已清空';

  @override
  String get trash_restore => '恢复';

  @override
  String get trash_permanentlyDelete => '永久删除';

  @override
  String get archive_selectExtractDir => '选择解压目标文件夹';

  @override
  String get archive_extractTo => '解压到...';

  @override
  String get archive_cannotOpen => '无法打开压缩文件';

  @override
  String get archive_invalidArchiveHint => '请确认该文件是有效的 ZIP/JAR 归档文件';

  @override
  String get archive_emptyArchive => '归档文件为空';

  @override
  String get archive_colName => '文件名';

  @override
  String get archive_colSize => '大小';

  @override
  String get archive_colModified => '修改时间';

  @override
  String get textEditor_undo => '撤回';

  @override
  String get textEditor_cannotRead => '无法读取文件';

  @override
  String get onboarding_title => 'IriX';

  @override
  String get onboarding_create => '新建';

  @override
  String get onboarding_createDesc => '新建一个MC服务器实例';

  @override
  String get onboarding_import => '导入';

  @override
  String get onboarding_importDesc => '导入一个MC服务器实例';

  @override
  String get remoteTab_restoreFailed => '恢复失败';

  @override
  String get remoteTab_snapshotFailed => '快照失败';

  @override
  String get remoteTab_unzippingOnNode => '节点端解压中…';

  @override
  String get remoteTab_uploadingBackup => '上传备份…';

  @override
  String trash_purgeFailed(String e) {
    return '清空失败: $e';
  }

  @override
  String trash_restored(String path) {
    return '已恢复 \"$path\"';
  }

  @override
  String trash_restoreFailed(String e) {
    return '恢复失败: $e';
  }

  @override
  String trash_permanentlyDeleted(String path) {
    return '已永久删除 \"$path\"';
  }

  @override
  String trash_deleteFailed(String e) {
    return '删除失败: $e';
  }

  @override
  String trash_deletedAt(String date) {
    return '删除于 $date';
  }

  @override
  String trash_groupHeader(String label, int count) {
    return '$label · $count 项';
  }

  @override
  String trash_today(String time) {
    return '今天 $time';
  }

  @override
  String trash_yesterday(String time) {
    return '昨天 $time';
  }

  @override
  String archive_extracted(String name) {
    return '已解压: $name';
  }

  @override
  String archive_extractFailed(String e) {
    return '解压失败: $e';
  }

  @override
  String archive_entryCount(int count) {
    return '$count 个条目';
  }

  @override
  String archive_fileNotFound(String path) {
    return '文件不存在: $path';
  }

  @override
  String get common_download => '下载';

  @override
  String remoteFile_downloadedTo(String path) {
    return '已下载到 $path';
  }

  @override
  String get download_step3 => '正在创建实例…';

  @override
  String get download_createFailed => '创建实例失败';

  @override
  String get download_creatingHint =>
      '已自动创建实例：堆内存按系统可用内存分配，可在实例设置的「JVM 优化参数」中调整。';

  @override
  String get instanceDetail_javaTitle => 'Java 运行时';

  @override
  String get instanceDetail_javaAuto => '跟随启动命令';

  @override
  String get instanceDetail_javaAutoDesc => '执行启动命令里的 java（通常是系统 PATH 上的 Java）';

  @override
  String get instanceDetail_javaCustom => '指定 Java';

  @override
  String get instanceDetail_javaCustomDesc => '仅对本实例生效，优先级最高';

  @override
  String get instanceDetail_javaPick => '选择 Java';

  @override
  String get instanceDetail_javaRefresh => '重新扫描';

  @override
  String get instanceDetail_javaEmpty => '未检测到 Java，可到「设置 → Java 运行时管理」安装或添加';

  @override
  String instanceDetail_javaMissing(String path) {
    return '指定的 Java 不存在：$path';
  }

  @override
  String get instanceDetail_javaDockerHint =>
      'Docker 运行方式使用镜像内的 Java，本设置仅在原生进程下生效';

  @override
  String get instanceDetail_jvmDockerHint =>
      'Docker 运行方式下使用镜像内的 JVM 与容器资源限制，本设置仅在原生进程下生效';

  @override
  String get instanceDetail_advanced => '高级设置';

  @override
  String get instanceDetail_advancedDesc => '启动命令（随 JVM 优化参数自动同步）';

  @override
  String get instanceDetail_jvmPresetHint => '预设参数会写入启动命令，可在「高级设置」中查看';

  @override
  String instanceDetail_memoryWritten(String mb) {
    return '已写入启动命令：-Xms${mb}M -Xmx${mb}M';
  }

  @override
  String get instanceDetail_jvmTitle => 'JVM 优化参数';

  @override
  String get instanceDetail_memoryAuto => '自动分配内存';

  @override
  String get instanceDetail_memoryAutoDesc => '按系统可用内存计算堆大小，预留 512 MB 给系统与启动器';

  @override
  String get instanceDetail_memoryManual => '手动分配';

  @override
  String instanceDetail_memoryRecommend(String mb) {
    return '推荐 $mb MB';
  }

  @override
  String get instanceDetail_jvmPreset => '优化参数预设';

  @override
  String get instanceDetail_jvmPresetNone => '无';

  @override
  String instanceDetail_jvmNotJava(String token) {
    return '启动命令首项不是 java（$token），内存与优化参数不会注入';
  }

  @override
  String get deviceBinding_sectionTitle => '设备绑定（irix-node v1.4.0+）';

  @override
  String get deviceBinding_sectionHint =>
      '绑定后登录会用本机私钥对服务端挑战签名，之后每个请求再带会话证明（HMAC）。账户开启 required 后，未绑定设备将无法登录。';

  @override
  String get deviceBinding_unavailable =>
      '设备绑定模块不可用（缺少 xmc_device_auth 动态库，请先运行 build_rust 脚本）';

  @override
  String get deviceBinding_statusUnbound => '本机尚未绑定该节点';

  @override
  String deviceBinding_statusBound(String deviceId, String username) {
    return '已绑定 $deviceId…（账户 $username）';
  }

  @override
  String deviceBinding_keyProtection(String protection, String keyType) {
    return '私钥保护：$protection（密钥类型 $keyType）';
  }

  @override
  String deviceBinding_tlsPinned(String fingerprint) {
    return 'TLS 指纹已固定：$fingerprint…';
  }

  @override
  String get deviceBinding_tlsUnpinned => 'TLS 指纹未固定（节点未启用 TLS，只有密码 + 设备签名保护）';

  @override
  String get deviceBinding_bind => '绑定本机设备';

  @override
  String get deviceBinding_unbind => '本地解绑';

  @override
  String get deviceBinding_unbindTitle => '本地解绑设备';

  @override
  String get deviceBinding_unbindContent =>
      '只删除本机的绑定记录，服务端设备仍然保留，可随时用同一密钥重新绑定。解绑后若账户已启用 required 策略，将无法登录该节点。';

  @override
  String get deviceBinding_unbound => '已本地解绑';

  @override
  String get deviceBinding_bindSuccess => '设备绑定成功，登录与请求均已带设备证明';

  @override
  String deviceBinding_bindFailed(String message) {
    return '设备绑定失败：$message';
  }

  @override
  String get deviceBinding_manage => '设备管理';

  @override
  String get nodeDevices_title => '已绑定设备';

  @override
  String get nodeDevices_menu => '设备管理';

  @override
  String get nodeDevices_empty => '该账户还没有绑定任何设备';

  @override
  String get nodeDevices_current => '当前设备';

  @override
  String get nodeDevices_revoke => '撤销';

  @override
  String get nodeDevices_revokeTitle => '撤销设备';

  @override
  String nodeDevices_revokeContent(String deviceId) {
    return '撤销设备 $deviceId… 后，该账户的全部会话（含当前会话）立即失效，需要重新登录。';
  }

  @override
  String get nodeDevices_revokeSuccess => '设备已撤销';

  @override
  String nodeDevices_revokeFailed(String message) {
    return '撤销失败：$message';
  }

  @override
  String get nodeDevices_passwordLabel => '账户密码';

  @override
  String get nodeDevices_passwordHint => '撤销设备需要再次输入账户密码（防止仅有被窃会话 token 的人操作）';

  @override
  String get nodeDevices_refresh => '刷新';

  @override
  String nodeDevices_boundAt(String time) {
    return '绑定时间：$time';
  }

  @override
  String nodeDevices_lastSeen(String time) {
    return '最近使用：$time';
  }

  @override
  String get nodeDevices_neverSeen => '最近使用：从未';

  @override
  String get nodeDevices_bindTitle => '绑定本机设备';

  @override
  String get nodeDevices_deviceNameLabel => '设备名称';

  @override
  String get nodeDevices_deviceNameHint => '例如：家里的台式机';

  @override
  String get nodeDevices_bindAction => '绑定';

  @override
  String nodeDevices_loadFailed(String message) {
    return '加载设备列表失败：$message';
  }

  @override
  String get instanceDetail_backupFull => '全量备份';

  @override
  String get instanceDetail_backupFullDesc => '整个实例目录打包为 ZIP 归档';

  @override
  String get instanceDetail_backupIncremental => '增量备份';

  @override
  String get instanceDetail_backupIncrementalDesc => '只保存相对上次快照的变化内容';

  @override
  String get instanceDetail_backupRepoLabel => '备份仓库';

  @override
  String get instanceDetail_backupIncrementalMode => '增量方式';

  @override
  String get instanceDetail_backupStrategyRsync => 'Rsync 硬链接快照';

  @override
  String get instanceDetail_backupStrategyHardlink => 'Rust 原生硬链接快照';

  @override
  String get instanceDetail_backupStrategyCas => '哈希比对 + 内容寻址存储';

  @override
  String get instanceDetail_backupStrategyZip => 'ZIP 归档';

  @override
  String get instanceDetail_backupRsyncMissing =>
      '未检测到 rsync，增量备份使用 Rust 原生硬链接快照';

  @override
  String get instanceDetail_backupHistory => '备份历史';

  @override
  String instanceDetail_backupHistorySummary(int count, String size) {
    return '$count 个备份 · 实际占用 $size';
  }

  @override
  String get instanceDetail_backupEmpty => '还没有备份，点击上方按钮创建第一个备份';

  @override
  String get instanceDetail_backupLoading => '正在读取备份列表…';

  @override
  String instanceDetail_backupLoadFailed(String error) {
    return '读取备份列表失败：$error';
  }

  @override
  String get instanceDetail_backupRunningFull => '正在全量备份';

  @override
  String get instanceDetail_backupRunningIncremental => '正在增量备份';

  @override
  String get instanceDetail_backupRestoring => '正在恢复备份';

  @override
  String get instanceDetail_backupVerifying => '正在校验备份';

  @override
  String get instanceDetail_backupCancel => '取消操作';

  @override
  String get instanceDetail_backupProgressHint => '备份在后台线程执行，可随时取消';

  @override
  String instanceDetail_backupElapsed(String seconds) {
    return '已用 $seconds 秒';
  }

  @override
  String instanceDetail_backupFullDone(String name) {
    return '全量备份完成：$name';
  }

  @override
  String instanceDetail_backupIncrementalDone(
    String name,
    String added,
    String reused,
  ) {
    return '增量备份完成：$name（新增 $added，复用 $reused）';
  }

  @override
  String get instanceDetail_backupKindFull => '全量';

  @override
  String get instanceDetail_backupKindIncremental => '增量';

  @override
  String get instanceDetail_backupKindLabel => '类型';

  @override
  String get instanceDetail_backupDetailTitle => '备份详情';

  @override
  String get instanceDetail_backupRestore => '恢复';

  @override
  String get instanceDetail_backupVerify => '校验';

  @override
  String get instanceDetail_backupRestoreConfirmTitle => '恢复备份？';

  @override
  String instanceDetail_backupRestoreConfirmContent(String name) {
    return '将用「$name」覆盖实例目录中的同名文件，建议先停止实例再恢复。';
  }

  @override
  String get instanceDetail_backupRestoreStopHint =>
      '实例正在运行：恢复过程中写入的文件可能被服务器覆盖或锁定，建议先停止实例。';

  @override
  String instanceDetail_backupRestoreDone(String files) {
    return '恢复完成：$files 个文件';
  }

  @override
  String get instanceDetail_backupDeleteConfirmTitle => '删除备份？';

  @override
  String instanceDetail_backupDeleteConfirmContent(String name) {
    return '将删除「$name」，删除后无法找回。';
  }

  @override
  String get instanceDetail_backupDeleted => '备份已删除';

  @override
  String instanceDetail_backupVerifyOk(String checked) {
    return '校验通过：$checked 个文件';
  }

  @override
  String instanceDetail_backupVerifyFailed(String count) {
    return '校验发现 $count 个问题';
  }

  @override
  String instanceDetail_backupVerifyDetail(String hashed, String strategy) {
    return '已比对内容哈希 $hashed 个 · 策略：$strategy';
  }

  @override
  String get instanceDetail_backupSize => '逻辑大小';

  @override
  String get instanceDetail_backupStoredSize => '实际占用';

  @override
  String get instanceDetail_backupCreatedAt => '创建时间';

  @override
  String get instanceDetail_backupDuration => '耗时';

  @override
  String get instanceDetail_backupSecondsUnit => '秒';

  @override
  String get instanceDetail_backupStrategy => '策略';

  @override
  String get instanceDetail_backupParent => '增量基线';

  @override
  String get instanceDetail_backupNoParent => '首个快照（全量落盘）';

  @override
  String get instanceDetail_backupChangeLabel => '变化统计';

  @override
  String instanceDetail_backupChangeStats(
    String added,
    String modified,
    String deleted,
    String unchanged,
  ) {
    return '新增 $added · 修改 $modified · 删除 $deleted · 未变 $unchanged';
  }

  @override
  String instanceDetail_backupFileCount(String count) {
    return '$count 个文件';
  }

  @override
  String get instanceDetail_backupFileCountLabel => '文件数';

  @override
  String get instanceDetail_backupCompression => '压缩级别';

  @override
  String get instanceDetail_backupNote => '备注';

  @override
  String instanceDetail_backupSymlinksSkipped(String count) {
    return '已跳过 $count 个符号链接';
  }

  @override
  String update_availableTitle(String version) {
    return '发现新版本 $version';
  }

  @override
  String update_transition(String current, String latest) {
    return '$current → $latest';
  }

  @override
  String update_publishedAt(String date) {
    return '发布于 $date';
  }

  @override
  String update_assetInfo(String name, String size) {
    return '$name（$size）';
  }

  @override
  String get update_packageType => '安装包';

  @override
  String update_runningInstancesWarning(String count) {
    return '检测到 $count 个实例正在运行：更新会重启 IriX，重启后会自动接管这些服务器进程，建议先在控制台停服。';
  }

  @override
  String get update_releaseNotes => '更新内容';

  @override
  String get update_releaseNotesEmpty => '该版本没有填写更新说明。';

  @override
  String get update_downloading => '正在下载更新…';

  @override
  String update_downloadProgress(
    String percent,
    String downloaded,
    String total,
  ) {
    return '$percent% · $downloaded / $total';
  }

  @override
  String update_downloadProgressUnknown(String downloaded) {
    return '已下载 $downloaded';
  }

  @override
  String update_downloadSpeed(String speed) {
    return '速度 $speed/s';
  }

  @override
  String get update_downloadDone => '下载完成，安装包已校验。';

  @override
  String get update_later => '稍后提醒';

  @override
  String get update_skipVersion => '跳过此版本';

  @override
  String get update_openReleasePage => '前往发布页';

  @override
  String get update_downloadAndInstall => '下载并安装';

  @override
  String get update_keepRunningHint => '下载在后台进行，关闭窗口不会中断本次更新。';

  @override
  String get update_background => '后台下载';

  @override
  String get update_revealFile => '打开文件位置';

  @override
  String get update_installAndRestart => '安装并重启';

  @override
  String update_exitCountdown(String seconds) {
    return 'IriX 将在 $seconds 秒后退出以完成更新，安装完成后会自动重新启动。';
  }

  @override
  String get settings_update => '软件更新';

  @override
  String settings_updateVersionLine(String version, String platform) {
    return '当前版本 $version（$platform）';
  }

  @override
  String settings_updateLatestKnown(String version) {
    return '最新已知版本：$version';
  }

  @override
  String settings_updateLastChecked(String time) {
    return '上次检查：$time';
  }

  @override
  String get settings_updateNeverChecked => '尚未检查过更新';

  @override
  String get settings_updateCheckNow => '检查更新';

  @override
  String get settings_updateChecking => '正在检查…';

  @override
  String settings_updateFound(String version) {
    return '发现新版本 $version';
  }

  @override
  String settings_updateUpToDate(String version) {
    return '已是最新版本（$version）';
  }

  @override
  String settings_updateError(String error) {
    return '检查失败：$error';
  }

  @override
  String settings_updateSkipped(String version) {
    return '已跳过版本：$version';
  }

  @override
  String get settings_updateClearSkip => '取消跳过';

  @override
  String get settings_updateOpenReleases => '打开发布页';

  @override
  String get settings_updateAutoCheck => '启动时自动检查更新';

  @override
  String settings_updateAutoCheckHint(String hours) {
    return '发现新版本时弹窗提醒；每 $hours 小时最多自动检查一次。';
  }

  @override
  String get settings_updateIncludePrerelease => '包含预发布版本';

  @override
  String get settings_updateIncludePrereleaseHint => '预发布版本可能不稳定，仅在参与测试时开启。';

  @override
  String get settings_updateHint =>
      '更新来自 GitHub Releases：检查 api.github.com → 下载 → 校验 SHA-256 → 安装。提示请求过于频繁时，稍后再试即可。';

  @override
  String get settings_updateInstallHintWindows =>
      'Windows 安装版：下载后自动静默安装并重启；MSIX 与便携版会打开安装包由你确认。';

  @override
  String get settings_updateInstallHintMacos =>
      'macOS：下载 DMG 后自动挂载，请把 lrix.app 拖到“应用程序”覆盖旧版本。';

  @override
  String get settings_updateInstallHintLinux =>
      'Linux：AppImage 会自我替换并重启；deb / rpm 交给系统包管理器安装。';

  @override
  String get settings_updateFeed => '更新源';

  @override
  String get settings_updateFeedSave => '保存';

  @override
  String get settings_updateFeedReset => '用回默认';

  @override
  String get settings_updateFeedHint =>
      '留空则默认走项目自建的 Cloudflare Worker（update.mcfso.org），失败时自动回退 GitHub 官方 Releases；也可填其它 Worker / 镜像根地址（会自动补 /api/releases）。';

  @override
  String settings_updateFeedCurrent(String url) {
    return '当前生效：$url';
  }

  @override
  String get settings_updateFeedSaved => '更新源已保存。';

  @override
  String get multiplayer_tabTitle => '联机';

  @override
  String get multiplayer_statusBootstrap => '正在收集信息';

  @override
  String get multiplayer_statusUninitialized => '未下载联机核心';

  @override
  String get multiplayer_statusPreparing => '正在下载联机核心（请勿退出启动器）';

  @override
  String get multiplayer_statusLaunching => '正在初始化联机核心';

  @override
  String get multiplayer_statusWaiting => '联机核心已就绪';

  @override
  String get multiplayer_statusScanning => '正在扫描局域网世界';

  @override
  String get multiplayer_statusHostStarting => '正在启动房间';

  @override
  String get multiplayer_statusHostOk => '已启动房间';

  @override
  String get multiplayer_statusGuestStarting => '正在加入房间';

  @override
  String get multiplayer_statusGuestOk => '已加入房间';

  @override
  String get multiplayer_statusException => '房间出现异常';

  @override
  String get multiplayer_downloadCore => '下载联机核心（约 8 MiB）';

  @override
  String get multiplayer_updateCore => '更新联机核心（约 8 MiB）';

  @override
  String get multiplayer_installLocal => '从本地安装包安装';

  @override
  String get multiplayer_installLocalDesc => '若自动下载失败，可手动下载官方联机核心包后在这里导入';

  @override
  String get multiplayer_installLocalInvalid => '安装包不可用或与当前平台不匹配';

  @override
  String get multiplayer_installLocalDone => '联机核心已安装';

  @override
  String get multiplayer_downloadSources => '联机核心第三方下载渠道';

  @override
  String get multiplayer_downloadSourcesDesc => '在部分地区，内置下载渠道可能不稳定或连接缓慢';

  @override
  String multiplayer_downloadExpected(String name) {
    return '请下载名为 $name 的联机核心包';
  }

  @override
  String get multiplayer_hostTitle => '我想当房主';

  @override
  String get multiplayer_hostDesc => '创建房间并生成邀请码，与好友一起畅玩';

  @override
  String get multiplayer_hostNeedRunningTitle => '实例似乎还没启动';

  @override
  String get multiplayer_hostNeedRunningDesc =>
      '房主模式需要本机已有一个「对局域网开放」的世界：请先在 Minecraft 客户端里进入单人世界并按 ESC 选择「对局域网开放」。可以先启动本实例，也可以直接开始扫描局域网。';

  @override
  String get multiplayer_hostStartInstance => '启动实例';

  @override
  String get multiplayer_hostSkip => '直接开始扫描';

  @override
  String get multiplayer_scanningDesc =>
      '请启动 Minecraft 客户端，进入单人世界，按 ESC 键选择「对局域网开放」，点击「创建局域网世界」。';

  @override
  String get multiplayer_scanningBack => '这将同时停止扫描局域网世界。';

  @override
  String get multiplayer_hostStartingBack => '这将会取消创建房间。';

  @override
  String get multiplayer_hostOkBack => '这将彻底关闭房间，其他房客将退出且无法再加入。';

  @override
  String get multiplayer_roomCode => '邀请码（已自动复制到剪贴板）';

  @override
  String get multiplayer_roomCodeDesc => '请提醒好友在支持陶瓦联机的启动器里选择房客模式，并输入该邀请码。';

  @override
  String get multiplayer_copyRoomCode => '复制邀请码';

  @override
  String get multiplayer_roomCodeCopied => '已将邀请码复制到剪贴板';

  @override
  String get multiplayer_exceptionBack => '可再试一次';

  @override
  String get multiplayer_exceptionPingHostFail => '加入房间失败：房间已关闭或网络不稳定';

  @override
  String get multiplayer_exceptionPingHostRst => '房间连接断开：房间已关闭或网络不稳定';

  @override
  String get multiplayer_exceptionGuestEtCrash =>
      '加入房间失败：EasyTier 已崩溃，请向开发者反馈该问题';

  @override
  String get multiplayer_exceptionHostEtCrash =>
      '创建房间失败：EasyTier 已崩溃，请向开发者反馈该问题';

  @override
  String get multiplayer_exceptionPingServerRst => '房间已关闭：您已退出游戏世界，房间已自动关闭';

  @override
  String get multiplayer_exceptionScaffoldingInvalid =>
      '协议错误：对端发送了错误的响应数据，请向开发者反馈该问题';

  @override
  String get multiplayer_fatalOs => '当前平台暂不支持多人联机（需要 Windows 10 及以上 / 64 位系统）';

  @override
  String get multiplayer_fatalNetwork => '未能下载联机核心。请检查网络连接，然后再试一次';

  @override
  String get multiplayer_fatalInstall => '严重错误：无法安装联机核心';

  @override
  String get multiplayer_fatalTerracotta => '严重错误：无法与联机核心通讯';

  @override
  String get multiplayer_fatalUnknown => '严重错误：原因未知';

  @override
  String get multiplayer_retry => '重试';

  @override
  String get multiplayer_actionBack => '退出';

  @override
  String get multiplayer_actionBackDesc => '结束当前房间并回到空闲';

  @override
  String get multiplayer_hostOnlyNotice =>
      '本应用没有内置 Minecraft 客户端，因此只提供「当房主」：把自己的局域网世界共享出去并生成邀请码。想加入别人的房间，请在支持陶瓦联机的启动器里以房客身份进行。';

  @override
  String multiplayer_actionFailed(String error) {
    return '操作失败：$error';
  }

  @override
  String get multiplayer_exportLog => '导出联机核心日志';

  @override
  String get multiplayer_exportLogDesc => '便于分析错误原因';

  @override
  String multiplayer_exportLogDone(String path) {
    return '日志已导出：$path';
  }

  @override
  String get multiplayer_exportLogFailed => '导出日志失败';

  @override
  String get multiplayer_playerList => '玩家列表';

  @override
  String get multiplayer_playerKindHost => '房主';

  @override
  String get multiplayer_playerKindLocal => '你';

  @override
  String get multiplayer_playerKindGuest => '房客';

  @override
  String get multiplayer_difficultyUnknown => '正在评估当前网络状态…';

  @override
  String get multiplayer_difficultyEasiest => '当前网络状态极好：稍等一下就成功！';

  @override
  String get multiplayer_difficultySimple => '当前网络状态较好：建立连接需要一段时间……';

  @override
  String get multiplayer_difficultyMedium => '当前网络状态中等：已启用抗干扰备用线路，连接可能失败';

  @override
  String get multiplayer_difficultyTough => '当前网络状态极差：已启用抗干扰备用线路，连接可能失败';

  @override
  String get multiplayer_difficultyNote => '连接成功率由房主和房客的 NAT 类型推算得到，仅供参考。';

  @override
  String get multiplayer_attributionTitle => '关于多人联机';

  @override
  String multiplayer_attribution(String license) {
    return '多人联机由第三方开源项目 Terracotta（陶瓦联机）提供，许可协议 $license。本应用只负责下载、校验并启动未经修改的官方联机核心，通过其本地 HTTP 接口交互，不修改其二进制。';
  }

  @override
  String get multiplayer_openHomepage => '项目主页';

  @override
  String get multiplayer_resetCore => '重置联机核心';

  @override
  String multiplayer_corePort(int port) {
    return '本地控制端口：$port';
  }

  @override
  String get multiplayer_notice => '陶瓦联机是第三方开源自由软件，使用中遇到的问题请通过项目渠道反馈。';

  @override
  String get multiplayer_busyTitle => '联机功能正被其他实例使用';

  @override
  String multiplayer_busyDesc(String name) {
    return '当前房间属于实例「$name」。联机核心同一时刻只能承载一个房间，因此联机功能同一时刻只归一个实例使用。';
  }

  @override
  String get multiplayer_busyTakeOver => '强制接管';

  @override
  String get multiplayer_busyTakeOverDesc => '结束该实例的房间，把联机功能退回空闲，再由本实例创建或加入房间';

  @override
  String get multiplayer_busyToast => '联机功能正被其他实例使用';

  @override
  String get settings_labs => '实验室';

  @override
  String get settings_labsIntro => '这里放置仍在验证中的实验性功能。默认关闭，开启或关闭不会重启正在运行的实例。';

  @override
  String get settings_labsPerformanceTitle => '性能监测器';

  @override
  String get settings_labsPerformanceOn => '已开启 · 每个本地实例详情页会显示「性能」页签';

  @override
  String get settings_labsPerformanceOff => '已关闭 · 不会采集或增加任何实例页签';

  @override
  String get settings_labsPerformanceDescription =>
      '不关闭 Java 实例，查看 CPU、堆内存、GC 与热点方法；采样记录保存为标准 JFR 文件，可用 JMC 打开。';

  @override
  String get settings_labsPerformanceCompatibility =>
      '仅支持本机原生 Java 实例（JDK 14+，建议使用 JDK 17+ 的完整 JDK）。Docker 实例会显示不可用说明；远程实例不受此功能影响。';

  @override
  String get settings_labsPerformanceLocalNote =>
      '仅在本机通过 JDK Attach 读取指标；不修改实例文件或启动参数，不注入常驻代理，也不向外部发送性能数据。';

  @override
  String get settings_labsExperimentalBadge => '实验性';

  @override
  String get perf_tabTitle => '性能';

  @override
  String get perf_title => '性能监测器';

  @override
  String get perf_experimental => '实验性';

  @override
  String get perf_liveRefresh => '每 2 秒刷新';

  @override
  String get perf_diagTitle => '诊断工具箱';

  @override
  String get perf_diagDescription =>
      '通过 JDK Attach 读取 JVM 内部诊断信息：Java 字节码、线程转储、堆对象直方图与 VM 运行状态。全部在后台执行，不注入代理、不重启实例。';

  @override
  String get perf_diagTabBytecode => 'Java 字节码';

  @override
  String get perf_diagTabThreads => '线程转储';

  @override
  String get perf_diagTabHistogram => '堆直方图';

  @override
  String get perf_diagTabVm => 'VM 信息';

  @override
  String get perf_diagTabCounters => '性能计数器';

  @override
  String get perf_diagCounterHint =>
      '通过 PerfCounter.print 读取 JVM 内部性能计数器，按命名空间分组，可搜索过滤。';

  @override
  String get perf_diagCounterSearchHint => '过滤计数器名称或值…';

  @override
  String get perf_diagCounterEmpty => '没有匹配的性能计数器。';

  @override
  String perf_diagCounterCount(int count) {
    return '$count 个计数器';
  }

  @override
  String perf_diagCounterShown(int shown, int total) {
    return '显示 $shown / $total 个';
  }

  @override
  String get perf_diagVmSystemProps => '系统属性';

  @override
  String get perf_diagVmNativeMemory => '内存拆解';

  @override
  String get perf_diagVmOsMemory => '进程内存（OS）';

  @override
  String get perf_diagVmOsRss => '工作集 RSS';

  @override
  String get perf_diagVmOsPeakRss => '峰值工作集';

  @override
  String get perf_diagVmOsVirtual => '虚拟地址空间';

  @override
  String get perf_diagVmOsCommit => '提交内存';

  @override
  String get perf_diagVmOsPeakCommit => '峰值提交';

  @override
  String get perf_diagVmOsSwap => '交换区';

  @override
  String get perf_diagVmOsPageFaults => '缺页次数';

  @override
  String get perf_diagVmMemoryRegions => 'JVM 已知内存区域';

  @override
  String get perf_diagVmJavaHeap => 'Java 堆';

  @override
  String get perf_diagVmMetaspaceNonClass => 'Metaspace（非 Class）';

  @override
  String get perf_diagVmMetaspaceClass => 'Class Space';

  @override
  String perf_diagVmUsedCommitted(String used, String committed) {
    return '已用 $used · 已提交 $committed';
  }

  @override
  String perf_diagVmUsedCapacity(String used, String capacity) {
    return '已用 $used · 容量 $capacity';
  }

  @override
  String perf_diagVmMetaspaceLoaders(int loaders, int classes, int shared) {
    return '$loaders 个加载器 · $classes 个类（共享 $shared）';
  }

  @override
  String perf_diagVmMetaspaceReserved(String reserved) {
    return '保留 $reserved';
  }

  @override
  String perf_diagVmCodeCacheDetail(int nmethods, int blobs, int adapters) {
    return 'nmethods $nmethods · blobs $blobs · adapters $adapters';
  }

  @override
  String perf_diagVmNmtOn(String reserved, String committed) {
    return 'NMT 已开启 · 保留 $reserved · 提交 $committed';
  }

  @override
  String get perf_diagVmNmtOff =>
      '当前 JVM 未开启 NMT；以上为 OS 与 JVM 已知区域的实际占用。NMT 不能在运行时热开启，可点击下方「以 NMT 重启…」：应用会为本次启动临时追加 -XX:NativeMemoryTracking=summary 并重启实例，重启后自动按新 PID 读取线程栈、GC、编译器、内部等完整分类。';

  @override
  String get perf_diagVmNmtCategories => 'NMT 分类';

  @override
  String perf_diagVmNmtReserved(String reserved) {
    return '保留 $reserved';
  }

  @override
  String perf_diagVmNmtCommitted(String committed) {
    return '提交 $committed';
  }

  @override
  String get perf_diagVmSaveSnapshot => '保存内存快照';

  @override
  String get perf_diagVmSavingSnapshot => '正在保存快照…';

  @override
  String perf_diagVmSnapshotSaved(String path) {
    return '快照已保存：$path';
  }

  @override
  String perf_diagVmSnapshotFailed(String error) {
    return '保存快照失败：$error';
  }

  @override
  String get perf_diagNmtRestart => '以 NMT 重启…';

  @override
  String get perf_diagNmtRestarting => '正在以 NMT 重启…';

  @override
  String get perf_diagNmtRestartTitle => '以 NMT 重启实例？';

  @override
  String get perf_diagNmtRestartDescription =>
      '将向本次启动临时追加 -XX:NativeMemoryTracking=summary 并重启实例。重启期间服务器会中断，玩家将断开连接；该参数仅本次启动生效，不会写入启动命令。';

  @override
  String get perf_diagNmtRestartSaveSnapshot => '重启前保存内存快照';

  @override
  String get perf_diagNmtRestartSaveSnapshotHint =>
      '保存到实例性能目录的 nmt 子目录，便于重启后对比。';

  @override
  String get perf_diagNmtRestartConfirm => '重启';

  @override
  String get perf_diagNmtRestartConfirmSave => '保存并重启';

  @override
  String get perf_diagNmtRestartUnsupported =>
      '当前启动命令首项不是 java，无法追加 NMT 参数；仅支持以 java 直接启动的实例（如 java -jar ...）。';

  @override
  String get perf_diagNmtRestartWaiting => '正在以 NMT 重启，等待新的 JVM 进程…';

  @override
  String get perf_diagNmtRestartReloading => '新进程已启动，正在读取内存数据…';

  @override
  String get perf_diagNmtRestartLoaded => '已以 NMT 重启并读取内存拆解数据';

  @override
  String get perf_diagNmtRestartNotEnabled =>
      '重启完成，但目标 JVM 未报告 NMT 已启用；请检查启动命令与 JDK 版本。';

  @override
  String perf_diagNmtRestartFailed(String error) {
    return '以 NMT 重启失败：$error';
  }

  @override
  String get perf_errorHiddenClassUnavailable => '隐藏类 / 内存类字节码不可用';

  @override
  String get perf_diagVmNativeMemoryDisabled =>
      '未启用 Native Memory Tracking；在启动参数加入 -XX:NativeMemoryTracking=summary 后可查看。';

  @override
  String get perf_diagVmCompiler => 'JIT 编译统计';

  @override
  String perf_diagVmCompilerSummary(int compiled, int failed, int invalid) {
    return '已编译 $compiled · 失败 $failed · 无效 $invalid';
  }

  @override
  String perf_diagVmCompilerTime(String time) {
    return '编译耗时 $time';
  }

  @override
  String perf_diagVmCompilerFailedMethod(String method) {
    return '最近失败方法 $method';
  }

  @override
  String perf_diagVmHeapUsed(String used, String total) {
    return '堆已用 $used / 总量 $total';
  }

  @override
  String perf_diagVmPropsCount(int count) {
    return '$count 项';
  }

  @override
  String get perf_diagNeedLive =>
      '实例运行并连接 JDK Attach 后才能采集该诊断信息；字节码读取在实例停止后仍可使用。';

  @override
  String get perf_diagRefresh => '重新采集';

  @override
  String get perf_diagLoading => '正在采集诊断数据…';

  @override
  String perf_diagThreadsSummary(int total) {
    return '$total 个线程';
  }

  @override
  String perf_diagThreadsDeadlock(int count) {
    return '检测到 $count 个死锁';
  }

  @override
  String get perf_diagThreadsNoDeadlock => '未检测到死锁';

  @override
  String get perf_diagThreadsHint =>
      '由 jcmd Thread.print -l 采集，包含线程栈、锁与 ownable synchronizer。';

  @override
  String get perf_diagThreadDaemon => '守护线程';

  @override
  String perf_diagThreadPriority(int value) {
    return '优先级 $value';
  }

  @override
  String perf_diagThreadFrames(int count) {
    return '$count 个栈帧';
  }

  @override
  String get perf_diagThreadLocks => '锁与同步器';

  @override
  String get perf_diagThreadStateRunnable => '运行';

  @override
  String get perf_diagThreadStateBlocked => '阻塞';

  @override
  String get perf_diagThreadStateWaiting => '等待';

  @override
  String get perf_diagThreadStateTimedWaiting => '限时等待';

  @override
  String get perf_diagThreadStateOther => '其他';

  @override
  String perf_diagHistogramSummary(int classes, int instances) {
    return '$classes 个类 · $instances 个实例';
  }

  @override
  String perf_diagHistogramBytes(String bytes) {
    return '实例总大小 $bytes';
  }

  @override
  String get perf_diagHistogramHint =>
      '使用 GC.class_histogram -all 采集，不触发 Full GC；按对象占用字节数排序。';

  @override
  String get perf_diagHistogramEmpty => '没有读取到堆对象直方图。';

  @override
  String perf_diagHistogramTruncated(int count) {
    return '仅展示前 $count 个类';
  }

  @override
  String get perf_diagVmVersion => 'JVM 版本';

  @override
  String get perf_diagVmUptime => '运行时长';

  @override
  String get perf_diagVmFlags => 'JVM 启动参数';

  @override
  String get perf_diagVmCommand => '启动命令';

  @override
  String get perf_diagVmHeap => 'GC 堆信息';

  @override
  String get perf_diagVmClasses => '类加载统计';

  @override
  String perf_diagVmClassesSummary(int loaded, int unloaded) {
    return '已加载 $loaded 个类 · 已卸载 $unloaded 个';
  }

  @override
  String perf_diagVmClassBytes(String loaded, String time) {
    return '类元数据 $loaded · 类加载耗时 $time';
  }

  @override
  String get perf_diagVmCodeCache => '代码缓存';

  @override
  String get perf_diagVmClassloaders => '类加载器统计';

  @override
  String get perf_diagVmToolchain => 'JDK 工具链';

  @override
  String get perf_diagBytecodeClassLabel => '类名';

  @override
  String get perf_diagBytecodeMethodLabel => '方法（可选）';

  @override
  String get perf_diagBytecodeLineLabel => '行号（可选）';

  @override
  String get perf_diagBytecodeClassHint =>
      '例如 com.example.MyServer 或 java.lang.String';

  @override
  String get perf_diagBytecodeLoad => '读取字节码';

  @override
  String get perf_diagBytecodeLoading => '正在定位 class 文件并反汇编…';

  @override
  String get perf_diagBytecodeMissingClass => '请输入要读取的 Java 类名。';

  @override
  String perf_diagBytecodeOrigin(String origin) {
    return '来源：$origin';
  }

  @override
  String perf_diagBytecodeClassSummary(String name, String version, int major) {
    return '$name · Java $version（major $major）';
  }

  @override
  String perf_diagBytecodeSource(String file) {
    return '源文件 $file';
  }

  @override
  String perf_diagBytecodeExtends(String name) {
    return '继承 $name';
  }

  @override
  String get perf_diagBytecodeMethod => '方法';

  @override
  String get perf_diagBytecodeMethodPicker => '切换重载方法';

  @override
  String perf_diagBytecodeMeta(int stack, int locals, int length, int count) {
    return 'max_stack $stack · max_locals $locals · $length 字节 · $count 条指令';
  }

  @override
  String get perf_diagBytecodeCopy => '复制反汇编';

  @override
  String get perf_diagBytecodeCopied => '已复制反汇编文本';

  @override
  String get perf_diagBytecodeNoMethod => '未指定方法；请从上方方法列表选择要查看的方法。';

  @override
  String get perf_diagBytecodeNoMethods => '该类没有可反汇编的方法。';

  @override
  String get perf_diagBytecodeNoCode => '该方法没有 Code 属性（native 或 abstract）。';

  @override
  String get perf_diagBytecodeExcTable => '异常表';

  @override
  String get perf_diagBytecodeLocals => '局部变量表';

  @override
  String get perf_diagBytecodeLines => '行号表';

  @override
  String get perf_diagBytecodeFields => '字段';

  @override
  String get perf_diagBytecodeNoFields => '该类没有字段。';

  @override
  String perf_diagBytecodeMatchLine(int line) {
    return '按行号 $line 匹配方法';
  }

  @override
  String get perf_diagBytecodeInspect => '查看字节码';

  @override
  String get perf_errorClassNotFound => '找不到该类的字节码文件';

  @override
  String get perf_errorMethodNotFound => '类中找不到指定的方法';

  @override
  String get perf_errorClassTooLarge => 'class 文件超过大小上限';

  @override
  String get perf_errorBytecodeFailed => 'Java class 文件解析或反汇编失败';

  @override
  String get perf_errorUnsupportedDiagnostics => '当前性能监测器实现不支持该诊断功能';

  @override
  String get perf_waitingTitle => '等待实例运行';

  @override
  String get perf_waitingDescription =>
      '实例启动并进入运行状态后，这里会自动连接；无需修改启动参数，也不会重启 Java。';

  @override
  String get perf_probing => '正在连接 Java 实例…';

  @override
  String get perf_dockerTitle => 'Docker 实例暂不支持性能监测';

  @override
  String get perf_dockerDescription =>
      '性能监测器只对运行在本机的原生 Java 进程使用 JDK Attach；不会对容器执行命令，也不会停止或重启实例。';

  @override
  String get perf_unsupportedJdkTitle => '当前 JDK 不支持性能监测';

  @override
  String perf_unsupportedJdkDescription(String version) {
    return '检测到 JDK $version。内置 JFR 分析需要 JDK 14 或更高版本的完整 JDK（建议 JDK 17+）。';
  }

  @override
  String perf_runtimeInfo(String version, int pid) {
    return 'JDK $version · PID $pid';
  }

  @override
  String get perf_liveTitle => '实时概览';

  @override
  String perf_liveDescription(int pid) {
    return '通过 JDK Attach 读取 PID $pid，无需重启 Java 实例';
  }

  @override
  String get perf_metricCpu => 'CPU 使用率';

  @override
  String get perf_metricCpuHint => '占整机逻辑核心容量';

  @override
  String get perf_metricCpuWarming => '采样中…';

  @override
  String get perf_metricHeap => '堆内存';

  @override
  String perf_metricHeapDetail(String committed) {
    return '已提交 $committed';
  }

  @override
  String get perf_metricHeapHint => '已用 / 已提交';

  @override
  String get perf_metricRss => '进程内存';

  @override
  String get perf_metricRssHint => '操作系统工作集（RSS）';

  @override
  String get perf_metricGc => 'GC 暂停';

  @override
  String perf_metricGcSubtitle(int count) {
    return '共 $count 次回收';
  }

  @override
  String get perf_metricGcHint => '启动以来累计';

  @override
  String get perf_metricMetaspace => '元空间';

  @override
  String get perf_metricMetaspaceHint => 'Metaspace 已用';

  @override
  String get perf_metricYoungGc => 'Young GC';

  @override
  String perf_metricYoungGcDetail(int count) {
    return '共 $count 次回收';
  }

  @override
  String get perf_metricYoungGcHint => '新生代回收累计暂停';

  @override
  String get perf_metricFullGc => 'Full GC';

  @override
  String get perf_metricFullGcHint => '老年代 / 整堆回收累计暂停';

  @override
  String get perf_metricConcurrentGc => '并发 GC';

  @override
  String get perf_metricConcurrentGcHint => '并发周期累计耗时';

  @override
  String get perf_metricThreads => '线程数';

  @override
  String get perf_metricThreadsHint => '进程原生线程数';

  @override
  String get perf_recordTitle => 'JFR 性能记录';

  @override
  String get perf_recordDescription =>
      '使用 JDK 内置 profile 配置采样，在目标 JVM 内记录 CPU、分配、GC 与锁事件。记录为标准 .jfr 文件，可直接用 JMC 打开。';

  @override
  String get perf_recordDuration => '采样时长';

  @override
  String perf_durationSeconds(int seconds) {
    return '$seconds 秒';
  }

  @override
  String get perf_recordStart => '开始记录';

  @override
  String get perf_recordStarting => '正在启动记录…';

  @override
  String perf_recordActive(String remaining) {
    return '正在记录 · $remaining';
  }

  @override
  String get perf_recordStopAnalyze => '停止并分析';

  @override
  String get perf_recordStopping => '正在停止并分析…';

  @override
  String get perf_recordingsTitle => '采样记录';

  @override
  String perf_recordingsCount(int count) {
    return '$count 个标准 JFR 文件';
  }

  @override
  String get perf_recordingsEmpty => '还没有采样记录。设置时长并点击「开始记录」，结束后会自动分析。';

  @override
  String get perf_recordingsOpenDirectory => '打开目录';

  @override
  String get perf_recordingAnalyze => '分析';

  @override
  String get perf_recordingAnalyzing => '分析中…';

  @override
  String get perf_recordingOpenJmc => '用 JMC 打开';

  @override
  String get perf_recordingDeleteTooltip => '删除记录';

  @override
  String get perf_analysisTitle => 'JFR 分析';

  @override
  String get perf_analysisEmpty => '选择一条采样记录并点击「分析」，查看热点方法与分配热点。';

  @override
  String get perf_analysisAnalyzing => '正在分析 JFR 记录…';

  @override
  String perf_analysisCpuSamples(int count) {
    return '$count 个 CPU 样本';
  }

  @override
  String perf_analysisGcSummary(int count, String pause) {
    return '$count 次 GC · 暂停 $pause';
  }

  @override
  String perf_analysisAllocationTotal(String total) {
    return '分配采样总量 $total';
  }

  @override
  String get perf_analysisNoCpuSamples => '本次记录没有采集到 CPU 样本，可尝试延长采样时长。';

  @override
  String get perf_analysisNoAllocations => '本次记录没有采集到对象分配样本。';

  @override
  String perf_analysisMaxGcPause(String time) {
    return '最大 GC 暂停 $time';
  }

  @override
  String perf_analysisThreadsActive(int count) {
    return '活跃线程 $count';
  }

  @override
  String perf_analysisHeapUsed(String value) {
    return '堆使用 $value';
  }

  @override
  String get perf_hotMethodsTitle => '热点方法';

  @override
  String get perf_hotMethodsHint => '按栈顶帧的 CPU 采样数排序';

  @override
  String get perf_allocationClassesTitle => '分配最多的类';

  @override
  String get perf_allocationSitesTitle => '分配热点';

  @override
  String get perf_threadHotspotsTitle => '热点线程';

  @override
  String get perf_threadHotspotsHint => '按事件所属线程归因，区分业务线程与 JVM 后台线程';

  @override
  String get perf_cpuThreadsTitle => 'CPU 采样线程';

  @override
  String get perf_allocationThreadsTitle => '分配采样线程';

  @override
  String perf_analysisSamples(int count) {
    return '$count 个样本';
  }

  @override
  String perf_analysisJvmCpu(String value) {
    return 'JVM CPU $value%';
  }

  @override
  String perf_analysisRssPeak(String value) {
    return 'RSS 峰值 $value';
  }

  @override
  String perf_analysisThreadsPeak(int count) {
    return '线程峰值 $count';
  }

  @override
  String perf_analysisMonitorEnter(int count, String time) {
    return '同步锁竞争 $count 次 · $time';
  }

  @override
  String perf_analysisThreadPark(int count, String time) {
    return '线程挂起 $count 次 · $time';
  }

  @override
  String get perf_jmcMissingTitle => '未检测到 JMC';

  @override
  String get perf_jmcMissingDescription =>
      '记录文件是标准 JFR 格式。可安装 JDK Mission Control，将其加入 PATH 或设置 JMC_HOME 后再试；也可以使用内置分析。';

  @override
  String get perf_errorTitle => '性能监测器暂时不可用';

  @override
  String get perf_analysisGeneratedByJfr =>
      '由 Rust 解析 JDK JFR 输出并聚合；仅展示采样热点，不代表完整调用树。';

  @override
  String get perf_errorGeneric => '性能监测器操作失败';

  @override
  String get perf_errorInvalidArguments => '性能监测器请求参数无效';

  @override
  String get perf_errorProcessNotFound => '找不到运行中的 Java 进程，实例可能已停止';

  @override
  String get perf_errorToolsNotFound =>
      '未找到完整的 JDK 工具（jcmd/jfr/jstat），请确认实例使用 JDK 14+ 的完整 JDK';

  @override
  String get perf_errorJdkTooOld => '当前 JDK 版本过旧，需要 JDK 14 或更高版本';

  @override
  String get perf_errorToolTimeout => 'JDK 工具响应超时，请稍后重试';

  @override
  String get perf_errorToolFailed => 'JDK 工具执行失败';

  @override
  String get perf_errorRecordingNotFound => '找不到对应的 JFR 记录';

  @override
  String get perf_errorAnalysisFailed => 'JFR 记录分析失败';

  @override
  String get perf_errorJmcNotFound => '未检测到 JDK Mission Control（JMC）';

  @override
  String get perf_errorIo => '读写性能监测文件失败';

  @override
  String get perf_errorInternal => 'Rust 性能监测器内部异常（未影响 Java 实例）';

  @override
  String get perf_errorInvalidResponse => 'Rust 返回了无法识别的响应';
}
