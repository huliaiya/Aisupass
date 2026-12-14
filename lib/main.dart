import 'dart:ui' show PlatformDispatcher;

import 'package:Aisupass/common/widgets/app_background.dart';
import 'package:Aisupass/common/widgets/app_bootstrap.dart';
import 'package:Aisupass/core/providers/channel_exec_provider.dart';
import 'package:Aisupass/core/providers/locale_provider.dart';
import 'package:Aisupass/core/providers/theme_provider.dart';
import 'package:Aisupass/core/routes/app_router.dart';
import 'package:Aisupass/core/themes/app_theme.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Flutter 框架层的错误默认会红色屏，但框架之外的异常仍可能直接带崩进程；
  // 两个钩子把「静默闪退」变成可诊断日志，且都只记录、不改变原有错误展示。
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('FlutterError: ${details.exceptionAsString()}\n${details.stack}');
  };
  // 返回 true 表示异常已被处理，避免再抛到 zone 顶层导致进程退出。
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Uncaught (platform): $error\n$stack');
    return true;
  };
  // 系统栏必须透明：背景层铺到屏幕最底，不透明的手势条底色会在底部切出
  // 一条跟背景对不上的亮边。
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );
  // `.env` 缺失时按未配置处理，不阻断启动。
  await dotenv.load(isOptional: true);
  runApp(const ProviderScope(child: AiSuPassApp()));
}

class AiSuPassApp extends HookConsumerWidget {
  const AiSuPassApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Locale locale = ref.watch(localeProvider);
    final AppThemeSettings themeSettings = ref.watch(themeSettingsProvider);
    // 通道切换要同步到原生：GhostKey / GhostLock 的会话在 Kotlin 侧执行，
    // 不经过 Dart 的执行出口选择器，只能靠这里下发。
    ref.watch(shellChannelSyncProvider);

    return AppBootstrap(
      builder: (context) => MaterialApp.router(
        title: 'AiSuPass',
        debugShowCheckedModeBanner: false,
        // 页面与系统栏都透明，MaterialApp 必须在首帧就向系统声明透明 overlay：
        // main() 里设过一次也会被 MaterialApp 按主题重建时覆盖，首帧会闪回白底。
        builder: (BuildContext context, Widget? child) =>
            AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness:
                    Theme.of(context).brightness == Brightness.dark
                        ? Brightness.light
                        : Brightness.dark,
                statusBarBrightness:
                    Theme.of(context).brightness == Brightness.dark
                        ? Brightness.dark
                        : Brightness.light,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarDividerColor: Colors.transparent,
                systemNavigationBarIconBrightness:
                    Theme.of(context).brightness == Brightness.dark
                        ? Brightness.light
                        : Brightness.dark,
              ),
              child: FlutterSmartDialog.init()(
                context,
                AppBackgroundShell(child: child),
              ),
            ),
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        // 语言由 localeProvider 决定，不再跟随系统。
        localeResolutionCallback: (deviceLocale, supportedLocales) => locale,
        routerConfig: ref.watch(appRouterProvider),
        theme: AppTheme.light(themeSettings.seedColor),
        darkTheme: AppTheme.dark(themeSettings.seedColor),
        themeMode: themeSettings.themeMode,
      ),
    );
  }
}
