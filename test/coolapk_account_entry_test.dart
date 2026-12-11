import 'package:Aisupass/common/widgets/app_bootstrap.dart';
import 'package:Aisupass/features/chat/domain/enums/chat_tool_status.dart';
import 'package:Aisupass/features/chat/domain/models/chat_tool_call.dart';
import 'package:Aisupass/features/chat/presentation/widgets/chat/chat_widgets/coolapk_login_panel.dart';
import 'package:Aisupass/features/coolapk/domain/models/coolapk_auth_state.dart';
import 'package:Aisupass/features/coolapk/presentation/providers/coolapk_auth_query_provider.dart';
import 'package:Aisupass/features/coolapk/presentation/widgets/coolapk_account_setting_row.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 酷安账号的两处入口：设置页那一行，以及对话里那张登录卡片。
///
/// 关键约定有两条：
/// 1. 未登录时对话里必须还能出现登录入口，不能因为设置里有了入口就撤掉；
/// 2. 登录生效后卡片跟着变成已登录态，用户不用自己找地方确认。
void main() {
  const CoolapkAuthState guest = CoolapkAuthState.guest;
  const CoolapkAuthState signedIn = CoolapkAuthState(
    cookie: 'SESSID=abc',
    uid: '123456',
    username: '小明',
    captchaValidate: '',
    captchaSavedAt: 0,
    savedAt: 1765000000000,
  );

  Widget wrap(Widget child, {required CoolapkAuthState state}) =>
      ProviderScope(
        overrides: [
          coolapkAuthProvider.overrideWith(
            (Ref ref) => Future<CoolapkAuthState>.value(state),
          ),
        ],
        child: AppBootstrap(
          builder: (BuildContext context) => MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: SingleChildScrollView(child: child)),
          ),
        ),
      );

  ChatToolCall failedCall({required String error}) => ChatToolCall(
    callId: 'c1',
    name: 'coolapk_feed_detail',
    argumentsJson: '{}',
    status: ChatToolStatus.failed,
    result: '',
    error: error,
    duration: Duration.zero,
  );

  group('coolapkLoginPanelFor', () {
    test('未登录失败才挂登录卡片', () {
      final Widget? panel = coolapkLoginPanelFor(
        failedCall(error: 'COOLAPK_AUTH_REQUIRED: 用户还没登录酷安'),
      );
      expect(panel, isA<CoolapkLoginPanel>());
    });

    test('其它失败不挂登录卡片', () {
      expect(
        coolapkLoginPanelFor(failedCall(error: 'SocketException: 超时')),
        isNull,
      );
    });

    test('成功的调用不挂登录卡片', () {
      expect(
        coolapkLoginPanelFor(
          ChatToolCall(
            callId: 'c2',
            name: 'coolapk_login',
            argumentsJson: '{}',
            status: ChatToolStatus.succeeded,
            result: '{"loggedIn":true}',
            error: '',
            duration: Duration.zero,
          ),
        ),
        isNull,
      );
    });
  });

  group('CoolapkLoginPanel', () {
    testWidgets('未登录时给出登录按钮，并指向设置入口', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const CoolapkLoginPanel(), state: guest),
      );
      await tester.pumpAndSettle();

      expect(find.text('需要登录酷安'), findsOneWidget);
      expect(find.text('登录酷安'), findsOneWidget);
      expect(find.textContaining('设置 › 酷安'), findsOneWidget);

      final ButtonStyleButton button = tester.widget<ButtonStyleButton>(
        find.byWidgetPredicate((Widget widget) => widget is ButtonStyleButton),
      );
      expect(button.onPressed, isNotNull);
    });

    testWidgets('已登录后卡片变成已登录态，按钮不再引导登录', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const CoolapkLoginPanel(), state: signedIn),
      );
      await tester.pumpAndSettle();

      expect(find.text('已登录酷安'), findsOneWidget);
      expect(find.text('登录酷安'), findsNothing);
      expect(find.textContaining('设置 › 酷安'), findsNothing);

      final ButtonStyleButton button = tester.widget<ButtonStyleButton>(
        find.byWidgetPredicate((Widget widget) => widget is ButtonStyleButton),
      );
      expect(button.onPressed, isNull);
    });
  });

  group('CoolapkAccountSettingRow', () {
    testWidgets('未登录时显示登录按钮与说明', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const CoolapkAccountSettingRow(), state: guest),
      );
      await tester.pumpAndSettle();

      expect(find.text('酷安账号'), findsOneWidget);
      expect(find.text('未登录，帖子正文和评论要登录后才能读'), findsOneWidget);
      expect(find.text('登录'), findsOneWidget);
      expect(find.text('退出'), findsNothing);
    });

    testWidgets('已登录时显示昵称与退出按钮', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const CoolapkAccountSettingRow(), state: signedIn),
      );
      await tester.pumpAndSettle();

      expect(find.text('已登录：小明'), findsOneWidget);
      expect(find.text('退出'), findsOneWidget);
      expect(find.text('登录'), findsNothing);
    });
  });
}
