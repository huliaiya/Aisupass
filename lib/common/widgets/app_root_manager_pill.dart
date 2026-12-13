import 'dart:async';

import 'package:Aisupass/common/widgets/app_glass.dart';
import 'package:Aisupass/common/widgets/loading.dart';
import 'package:Aisupass/common/widgets/ref_error.dart';
import 'package:Aisupass/common/widgets/toast.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/core/themes/app_fonts.dart';
import 'package:Aisupass/features/escalation/domain/models/root_manager.dart';
import 'package:Aisupass/features/escalation/domain/models/root_manager_catalog.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_action_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_query_provider.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// 打开外部链接，失败时给一条提示。
///
/// 一律走系统浏览器：下载页是给用户手动装 APK 用的，塞进应用内 WebView
/// 反而拿不到下载动作。
Future<void> _openUrl(BuildContext context, String url) async {
  final Uri? uri = Uri.tryParse(url.trim());
  if (uri == null) return;

  bool opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Object {
    // 没有可用浏览器时平台会抛异常，按失败处理。
    opened = false;
  }
  if (!opened && context.mounted) {
    ToastMessage.error(context.l10n.rootManagerOpenFailed(url));
  }
}

/// 标题栏右侧的 root 管理器胶囊。
///
/// 左侧图标、右侧名字，点击弹出选择框。
class AppRootManagerPill extends HookConsumerWidget {
  const AppRootManagerPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme scheme = context.colorScheme;
    final AsyncValue<RootManager?> selected = ref.watch(
      selectedRootManagerProvider,
    );

    // 读取失败时没有名字可显示，退回标题文案，点一下就地重试。
    final RootManager? manager = selected.value;
    final bool hasError = selected.hasError;
    final bool isLoading = selected.isLoading;
    final String label = manager?.displayName ?? l10n.rootManagerTitle;

    return Tooltip(
      message: l10n.rootManagerPillTooltip,
      excludeFromSemantics: true,
      child: AppGlassCard(
        borderRadius: BorderRadius.circular(999.r),
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
        // 纯主色 0.12 压在模糊后的底上会和下层内容混成一片，胶囊边界就丢了；
        // 先把它叠到一层固定不透明度的面上去，边界才立得住。
        color: Color.alphaBlend(
          scheme.primary.withValues(alpha: 0.12),
          scheme.surface.withValues(alpha: context.isDark ? 0.70 : 0.80),
        ),
        borderColor: scheme.primary.withValues(alpha: hasError ? 0.6 : 0.28),
        onTap: () {
          if (hasError) {
            ref.invalidate(selectedRootManagerProvider);
            return;
          }
          unawaited(showRootManagerDialog(context));
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (isLoading)
              SizedBox(
                width: 14.sp,
                height: 14.sp,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6.r,
                  color: scheme.primary,
                ),
              )
            else if (manager == null)
              Icon(
                Icons.admin_panel_settings_rounded,
                size: 14.sp,
                color: scheme.primary,
              )
            else
              _ManagerIcon(
                manager: manager,
                size: 14.sp,
                color: scheme.primary,
              ),
            SizedBox(width: 6.w),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 96.w),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 弹出 root 管理器选择框。
Future<void> showRootManagerDialog(BuildContext context) => showDialog<void>(
  context: context,
  builder: (BuildContext context) => const _RootManagerDialog(),
);

/// root 管理器选择框：列出设备上已安装的管理器，点一条即切换。
///
/// 切换会写存储并失效查询缓存。
class _RootManagerDialog extends HookConsumerWidget {
  const _RootManagerDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme scheme = context.colorScheme;
    final AsyncValue<List<RootManager>> managers = ref.watch(
      installedRootManagersProvider,
    );
    // 当前项只用于打勾，读不到时就不标记，不影响列举。
    final String currentPackage =
        ref.watch(selectedRootManagerProvider).value?.packageName ?? '';
    // 写盘期间禁止重复点选，避免连点写出两条相互覆盖的记录。
    final ValueNotifier<bool> busy = useState<bool>(false);

    Future<void> pick(RootManager manager) async {
      if (busy.value) return;
      // 点当前项没有意义，直接关掉。
      if (manager.packageName == currentPackage) {
        Navigator.of(context).pop();
        return;
      }
      busy.value = true;
      try {
        await ref.read(rootManagerActionsProvider).select(manager);
        if (!context.mounted) return;
        Navigator.of(context).pop();
        ToastMessage.success(l10n.rootManagerSwitched(manager.displayName));
      } catch (error) {
        if (context.mounted) {
          ToastMessage.error(l10n.rootManagerSaveFailed('$error'));
        }
      } finally {
        if (context.mounted) busy.value = false;
      }
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 48.h),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: AppGlass(
        borderRadius: BorderRadius.circular(18.r),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.78,
          ),
          child: Material(
            color: Colors.transparent,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _DialogHeader(onClose: () => Navigator.of(context).pop()),
                Divider(
                  height: 1,
                  thickness: 0.5,
                  color: scheme.outline.withValues(alpha: 0.24),
                ),
                managers.when(
                  loading: () =>
                      SizedBox(height: 160.h, child: const Loading()),
                  error: (Object error, StackTrace stackTrace) => SizedBox(
                    height: 180.h,
                    child: RefError(
                      onRetry: () =>
                          ref.invalidate(installedRootManagersProvider),
                    ),
                  ),
                  data: (List<RootManager> list) {
                    // 已装的从下载区剔掉：不能让人去下载一个正开着的管理器。
                    final List<RootManagerDownload> downloads =
                        rootManagerDownloads
                            .where(
                              (RootManagerDownload item) => !list.any(
                                (RootManager manager) => item.isInstalledOn(
                                  installedPackage: manager.packageName,
                                  installedDisplayName: manager.displayName,
                                ),
                              ),
                            )
                            .toList(growable: false);

                    return ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: 420.h),
                      child: ListView(
                        shrinkWrap: true,
                        padding: EdgeInsets.symmetric(vertical: 6.h),
                        children: <Widget>[
                          if (list.isEmpty)
                            const _ManagerEmptyState()
                          else
                            for (final RootManager manager in list)
                              _ManagerTile(
                                manager: manager,
                                isCurrent:
                                    manager.packageName == currentPackage,
                                onTap: () => unawaited(pick(manager)),
                                onOpenLink: () => unawaited(
                                  _openUrl(
                                    context,
                                    manager.homeUrl.isEmpty
                                        ? rootManagerSearchUrl(
                                            manager.packageName,
                                          )
                                        : manager.homeUrl,
                                  ),
                                ),
                              ),
                          _DownloadSection(downloads: downloads),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 弹窗头部：标题 + 关闭键。
class _DialogHeader extends StatelessWidget {
  const _DialogHeader({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme scheme = context.colorScheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(20.w, 16.h, 8.w, 12.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Text(
              l10n.rootManagerTitle,
              style: TextStyle(
                fontSize: 16.sp,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 一个管理器条目：图标、名字、包名，当前项打勾，右侧是官网入口。
class _ManagerTile extends StatelessWidget {
  const _ManagerTile({
    required this.manager,
    required this.isCurrent,
    required this.onTap,
    required this.onOpenLink,
  });

  final RootManager manager;

  final bool isCurrent;

  final VoidCallback onTap;

  /// 点右侧小图标：有官网就跳官网，未登记的包名去 GitHub 搜它自己的仓库。
  final VoidCallback onOpenLink;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme scheme = context.colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
        child: Row(
          children: <Widget>[
            _ManagerIcon(
              manager: manager,
              size: 20.sp,
              color: isCurrent ? scheme.primary : scheme.onSurfaceVariant,
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    manager.displayName,
                    style: TextStyle(
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  SizedBox(height: 3.h),
                  Text(
                    manager.packageName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppFonts.code,
                      fontSize: 10.5.sp,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 10.w),
            if (isCurrent)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.check_rounded, size: 16.sp, color: scheme.primary),
                  SizedBox(width: 4.w),
                  Text(
                    l10n.rootManagerCurrent,
                    style: TextStyle(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
            SizedBox(width: 4.w),
            Tooltip(
              message: manager.homeUrl.isEmpty
                  ? l10n.rootManagerSearchRepo
                  : l10n.rootManagerOpenHome,
              excludeFromSemantics: true,
              child: InkResponse(
                onTap: onOpenLink,
                radius: 18.r,
                child: Padding(
                  padding: EdgeInsets.all(4.r),
                  child: Icon(
                    manager.homeUrl.isEmpty
                        ? Icons.travel_explore_rounded
                        : Icons.open_in_new_rounded,
                    size: 15.sp,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 弹窗下半段：内置的官方下载入口。
///
/// 已装的条目会被上层剔掉；即使一条都不剩，底部的官方仓库兜底也仍然保留——
/// 「目录里没有」正是最需要指路的时候。
class _DownloadSection extends StatelessWidget {
  const _DownloadSection({required this.downloads});

  final List<RootManagerDownload> downloads;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme scheme = context.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Divider(
          height: 1,
          thickness: 0.5,
          indent: 20.w,
          endIndent: 20.w,
          color: scheme.outline.withValues(alpha: 0.24),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 2.h),
          child: Row(
            children: <Widget>[
              Icon(Icons.download_rounded, size: 14.sp, color: scheme.primary),
              SizedBox(width: 6.w),
              Text(
                l10n.rootManagerGetTitle,
                style: TextStyle(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20.w, 0, 20.w, 6.h),
          child: Text(
            l10n.rootManagerGetHint,
            style: TextStyle(
              fontSize: 11.sp,
              height: 1.45,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        for (final RootManagerDownload item in downloads)
          _DownloadTile(
            download: item,
            onTap: () => unawaited(_openUrl(context, item.downloadUrl)),
          ),
        _RepoFallbackRow(
          onTap: () => unawaited(_openUrl(context, rootManagerOfficialRepoUrl)),
        ),
      ],
    );
  }
}

/// 一条内置下载入口：名字、仓库地址，点一下开官方下载页。
class _DownloadTile extends StatelessWidget {
  const _DownloadTile({required this.download, required this.onTap});

  final RootManagerDownload download;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = context.colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 10.h),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.system_update_alt_rounded,
              size: 18.sp,
              color: scheme.onSurfaceVariant,
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    download.name,
                    style: TextStyle(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  SizedBox(height: 3.h),
                  Text(
                    download.repositoryLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppFonts.code,
                      fontSize: 10.5.sp,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 10.w),
            Icon(
              Icons.arrow_outward_rounded,
              size: 15.sp,
              color: scheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}

/// 目录兜底：连内置清单里都没有的，只能去官方仓库自己找。
class _RepoFallbackRow extends StatelessWidget {
  const _RepoFallbackRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme scheme = context.colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20.w, 8.h, 20.w, 14.h),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.travel_explore_rounded,
              size: 14.sp,
              color: scheme.primary,
            ),
            SizedBox(width: 6.w),
            Expanded(
              child: Text(
                l10n.rootManagerFallbackRepo,
                style: TextStyle(
                  fontSize: 11.5.sp,
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 管理器图标的展示：优先用安装包自带的图标，取不到时退回通用图标。
class _ManagerIcon extends StatelessWidget {
  const _ManagerIcon({
    required this.manager,
    required this.size,
    required this.color,
  });

  final RootManager manager;

  final double size;

  final Color color;

  @override
  Widget build(BuildContext context) => manager.icon.isEmpty
      ? Icon(Icons.admin_panel_settings_rounded, size: size, color: color)
      : ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.24),
          child: Image.memory(
            manager.icon,
            width: size,
            height: size,
            gaplessPlayback: true,
            errorBuilder:
                (BuildContext context, Object error, StackTrace? stackTrace) =>
                    Icon(
                      Icons.admin_panel_settings_rounded,
                      size: size,
                      color: color,
                    ),
          ),
        );
}

/// 一个管理器都没装时的空态。
class _ManagerEmptyState extends StatelessWidget {
  const _ManagerEmptyState();

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme scheme = context.colorScheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(20.w, 28.h, 20.w, 32.h),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.search_off_rounded,
            size: 30.sp,
            color: scheme.onSurfaceVariant,
          ),
          SizedBox(height: 10.h),
          Text(
            l10n.rootManagerEmpty,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5.sp,
              height: 1.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
