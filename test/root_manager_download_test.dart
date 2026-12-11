import 'dart:typed_data';

import 'package:Aisupass/common/widgets/app_bootstrap.dart';
import 'package:Aisupass/common/widgets/app_root_manager_pill.dart';
import 'package:Aisupass/features/escalation/domain/models/root_manager.dart';
import 'package:Aisupass/features/escalation/domain/models/root_manager_catalog.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_query_provider.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 管理器弹窗的两条约定：
/// 1. 设备上没装管理器时，必须给出可点的官方下载入口，不能只剩一句「没找到」；
/// 2. 已经装着的那个不能还挂在下载区里，否则用户会重复下载。
void main() {
  RootManager manager({
    required String packageName,
    required String displayName,
  }) => RootManager(
    packageName: packageName,
    displayName: displayName,
    icon: Uint8List(0),
  );

  Widget wrap({required List<RootManager> installed}) => ProviderScope(
    overrides: [
      installedRootManagersProvider.overrideWith(
        (Ref ref) => Future<List<RootManager>>.value(installed),
      ),
      selectedRootManagerProvider.overrideWith(
        (Ref ref) => Future<RootManager?>.value(
          installed.isEmpty ? null : installed.first,
        ),
      ),
    ],
    child: AppBootstrap(
      builder: (BuildContext context) => MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: Center(child: AppRootManagerPill())),
      ),
    ),
  );

  group('内置下载目录', () {
    test('每条都指向官方仓库，且下载页是 release 列表', () {
      expect(rootManagerDownloads, isNotEmpty);
      for (final RootManagerDownload item in rootManagerDownloads) {
        expect(item.name, isNotEmpty);
        expect(item.repositoryUrl, startsWith('https://github.com/'));
        expect(item.downloadUrl, startsWith(item.repositoryUrl));
        expect(item.downloadUrl, endsWith('/releases/latest'));
      }
    });

    test('官方 KernelSU 排在第一位', () {
      expect(rootManagerDownloads.first.name, 'KernelSU');
      expect(rootManagerDownloads.first.packageName, 'me.weishu.kernelsu');
    });

    test('包名不重复（空串表示没登记，允许多条）', () {
      final List<String> declared = rootManagerDownloads
          .map((RootManagerDownload item) => item.packageName)
          .where((String packageName) => packageName.isNotEmpty)
          .toList();
      expect(declared.toSet().length, declared.length);
    });

    test('仓库副标题去掉协议头', () {
      expect(
        rootManagerDownloads.first.repositoryLabel,
        'github.com/tiann/KernelSU',
      );
    });

    test('已装判定：包名命中、名字命中、都不命中', () {
      final RootManagerDownload kernelsu = rootManagerDownloads.first;
      expect(
        kernelsu.isInstalledOn(
          installedPackage: 'me.weishu.kernelsu',
          installedDisplayName: '随便什么名字',
        ),
        isTrue,
      );
      expect(
        kernelsu.isInstalledOn(
          installedPackage: 'com.example.other',
          installedDisplayName: ' kernelsu ',
        ),
        isTrue,
      );
      expect(
        kernelsu.isInstalledOn(
          installedPackage: 'com.example.other',
          installedDisplayName: 'Magisk',
        ),
        isFalse,
      );
    });

    test('未登记的管理器按包名去 GitHub 搜', () {
      expect(
        rootManagerSearchUrl('com.example.unknown'),
        'https://github.com/search?q=com.example.unknown&type=repositories',
      );
      // 空包名退回官方仓库，不能拼出个空查询。
      expect(rootManagerSearchUrl('  '), rootManagerOfficialRepoUrl);
    });
  });

  group('管理器弹窗', () {
    Future<void> openDialog(WidgetTester tester) async {
      await tester.tap(find.byType(AppRootManagerPill));
      await tester.pumpAndSettle();
    }

    testWidgets('没装管理器时给出官方下载入口', (WidgetTester tester) async {
      await tester.pumpWidget(wrap(installed: const <RootManager>[]));
      await tester.pumpAndSettle();
      await openDialog(tester);

      expect(find.text('获取 root 管理器'), findsOneWidget);
      expect(find.text('KernelSU'), findsOneWidget);
      expect(find.text('SukiSU Ultra'), findsOneWidget);
      expect(find.text('没找到想要的？去官方仓库下载'), findsOneWidget);
    });

    testWidgets('已装的管理器不出现在下载区', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          installed: <RootManager>[
            manager(
              packageName: 'me.weishu.kernelsu',
              displayName: 'KernelSU',
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await openDialog(tester);

      // 已装列表里那一条还在，下载区里的同名条目被剔掉了。
      // 胶囊自己也会显示名字，所以只看弹窗内部。
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('KernelSU'),
        ),
        findsOneWidget,
      );
      expect(find.text('SukiSU Ultra'), findsOneWidget);
    });
  });
}
