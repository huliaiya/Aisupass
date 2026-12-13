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
        // 挂载 SmartDialog，ToastMessage 依赖它。
        //
        // 背景层包在路由内容之外、SmartDialog 之内：页面全都不必各自处理背景，
        // 而 Toast 仍然画在最上面。
        builder: (BuildContext context, Widget? child) =>
            FlutterSmartDialog.init()(
              context,
              AppBackgroundShell(child: child),
            ),
      ),
    );
  }
}
