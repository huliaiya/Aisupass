/// 内置的 root 管理器下载目录。
///
/// 设备上一个管理器都没装时，用户需要知道去哪儿拿——这份目录给的就是那些
/// 「官方下载入口」。全部指向项目自己的仓库 / release 页，不托管 APK、不做镜像，
/// 也不参与任何识别逻辑：装了哪个仍然只由原生扫描（ksud 指纹）决定。
///
/// 只收录 KernelSU 系（内核里带 `ksud`、支持 `late-load` 的方案），因为本应用的
/// 移交链路依赖这套契约；Magisk / APatch 这类走别的机制的方案列出来只会让用户
/// 选完才失败，因此不在目录内。
class RootManagerDownload {
  const RootManagerDownload({
    required this.name,
    required this.packageName,
    required this.downloadUrl,
    required this.repositoryUrl,
  });

  /// 管理器自己的名字，与安装包里显示的一致（可能带分支后缀）。
  final String name;

  /// 管理器包名，用于和扫描结果去重；分支改名频繁，拿不准的留空。
  final String packageName;

  /// 官方下载页：release 列表，点进去就能下最新一版。
  final String downloadUrl;

  /// 官方仓库首页，展示给用户确认来源。
  final String repositoryUrl;

  /// 仓库地址去掉协议头，作为条目的副标题（比整条 URL 省地方）。
  String get repositoryLabel => repositoryUrl
      .replaceFirst(RegExp('^https?://'), '')
      .replaceAll(RegExp(r'/+$'), '');

  /// 这条是不是已经装在设备上了。
  ///
  /// 包名优先；包名没登记（[packageName] 为空）时退回比名字，大小写不敏感。
  bool isInstalledOn({
    required String installedPackage,
    required String installedDisplayName,
  }) {
    if (packageName.isNotEmpty && packageName == installedPackage) return true;
    return name.toLowerCase() == installedDisplayName.trim().toLowerCase();
  }
}

/// 内置目录：官方 KernelSU 打头，其余为社区主流分支，按知名度排序。
///
/// 增删条目只需改这里；下载页指向 `releases/latest`，版本号变了也不用跟着改。
const List<RootManagerDownload> rootManagerDownloads = <RootManagerDownload>[
  RootManagerDownload(
    name: 'KernelSU',
    packageName: 'me.weishu.kernelsu',
    downloadUrl: 'https://github.com/tiann/KernelSU/releases/latest',
    repositoryUrl: 'https://github.com/tiann/KernelSU',
  ),
  RootManagerDownload(
    name: 'KernelSU Next',
    packageName: 'com.rifsxd.ksunext',
    downloadUrl: 'https://github.com/KernelSU-Next/KernelSU-Next/releases/latest',
    repositoryUrl: 'https://github.com/KernelSU-Next/KernelSU-Next',
  ),
  RootManagerDownload(
    name: 'SukiSU Ultra',
    packageName: 'com.sukisu.ultra',
    downloadUrl: 'https://github.com/SukiSU-Ultra/SukiSU-Ultra/releases/latest',
    repositoryUrl: 'https://github.com/SukiSU-Ultra/SukiSU-Ultra',
  ),
  RootManagerDownload(
    name: 'BakaSU',
    packageName: '',
    downloadUrl: 'https://github.com/Baka-SU/BakaSU/releases/latest',
    repositoryUrl: 'https://github.com/Baka-SU/BakaSU',
  ),
  RootManagerDownload(
    name: 'RKSU',
    packageName: '',
    downloadUrl: 'https://github.com/rsuntk/KernelSU/releases/latest',
    repositoryUrl: 'https://github.com/rsuntk/KernelSU',
  ),
];

/// 目录兜底：连官方都没收录的（用户从别处拿的分支），只能回官方仓库自己找。
const String rootManagerOfficialRepoUrl =
    'https://github.com/tiann/KernelSU/releases/latest';

/// 扫描到但目录里没登记的管理器：按包名去 GitHub 搜它自己的仓库。
String rootManagerSearchUrl(String packageName) {
  final String keyword = packageName.trim();
  if (keyword.isEmpty) return rootManagerOfficialRepoUrl;
  return 'https://github.com/search?q=${Uri.encodeQueryComponent(keyword)}'
      '&type=repositories';
}
