import 'package:Aisupass/common/widgets/app_bootstrap.dart';
import 'package:Aisupass/common/widgets/app_brain_icon.dart';
import 'package:Aisupass/core/providers/chat_thinking_level_provider.dart';
import 'package:Aisupass/core/storage/preferences_store.dart';
import 'package:Aisupass/features/chat/domain/enums/chat_thinking_level.dart';
import 'package:Aisupass/features/chat/domain/models/chat_attachment.dart';
import 'package:Aisupass/features/chat/presentation/widgets/chat/chat_widgets/chat_input_bar.dart';
import 'package:Aisupass/features/chat/presentation/widgets/chat/chat_widgets/chat_thinking_sheet.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// 深度思考等级的持久化，以及底部输入框弹出的选择面板。
void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  group('ChatThinkingLevelNotifier', () {
    test('默认关闭', () async {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        await container.read(chatThinkingLevelProvider.notifier).resolve(),
        ChatThinkingLevel.off,
      );
    });

    test('选择后落盘，新实例读回', () async {
      final ProviderContainer first = ProviderContainer();
      addTearDown(first.dispose);
      await first.read(chatThinkingLevelProvider.notifier).resolve();

      await first
          .read(chatThinkingLevelProvider.notifier)
          .setLevel(ChatThinkingLevel.high);
      expect(first.read(chatThinkingLevelProvider), ChatThinkingLevel.high);

      final ProviderContainer second = ProviderContainer();
      addTearDown(second.dispose);
      expect(
        await second.read(chatThinkingLevelProvider.notifier).resolve(),
        ChatThinkingLevel.high,
      );

      final PreferencesStore store = PreferencesStore();
      expect(
        await store.read<String>(
          ChatThinkingLevelNotifier.storageKey,
          defaultValue: '',
        ),
        'high',
      );
    });

    test('非法持久化值回落关闭', () async {
      final PreferencesStore store = PreferencesStore();
      await store.write<String>(ChatThinkingLevelNotifier.storageKey, 'bogus');

      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        await container.read(chatThinkingLevelProvider.notifier).resolve(),
        ChatThinkingLevel.off,
      );
    });
  });

  group('深度思考面板', () {
    Widget wrap() => AppBootstrap(
      builder: (BuildContext context) => ProviderScope(
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: SizedBox.expand()),
        ),
      ),
    );

    Future<void> openSheet(WidgetTester tester) async {
      final BuildContext context = tester.element(find.byType(Scaffold));
      showChatThinkingSheet(context);
      await tester.pumpAndSettle();
    }

    testWidgets('列出全部等级并高亮当前项', (WidgetTester tester) async {
      await tester.pumpWidget(wrap());
      await openSheet(tester);

      expect(find.text('深度思考'), findsOneWidget);
      expect(find.text('关闭'), findsOneWidget);
      expect(find.text('低'), findsOneWidget);
      expect(find.text('中'), findsOneWidget);
      expect(find.text('高'), findsOneWidget);
      // 默认关闭：只有「关闭」这一条带对勾。
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    });

    testWidgets('选中等级后落盘并关闭面板', (WidgetTester tester) async {
      await tester.pumpWidget(wrap());
      await openSheet(tester);

      await tester.tap(find.text('中'));
      await tester.pumpAndSettle();

      // 面板已关闭。
      expect(find.text('深度思考'), findsNothing);

      final ProviderContainer container = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold)),
      );
      expect(container.read(chatThinkingLevelProvider), ChatThinkingLevel.medium);

      final PreferencesStore store = PreferencesStore();
      expect(
        await store.read<String>(
          ChatThinkingLevelNotifier.storageKey,
          defaultValue: '',
        ),
        'medium',
      );
    });

    testWidgets('输入框脑子按钮打开面板', (WidgetTester tester) async {
      await tester.pumpWidget(
        AppBootstrap(
          builder: (BuildContext context) => ProviderScope(
            child: MaterialApp(
              locale: const Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: ChatInputBar(
                  streaming: false,
                  onSend: (String _, List<ChatAttachment> _) {},
                  onStop: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppBrainIcon), findsOneWidget);
      await tester.tap(find.byTooltip('深度思考'));
      await tester.pumpAndSettle();

      expect(find.text('关闭'), findsOneWidget);
      expect(find.text('不额外消耗思考预算'), findsOneWidget);
    });
  });
}
