import 'package:Aisupass/common/widgets/app_bootstrap.dart';
import 'package:Aisupass/common/widgets/app_brain_icon.dart';
import 'package:Aisupass/features/chat/presentation/widgets/chat/chat_widgets/chat_reasoning_card.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 思考卡片默认只露两行预览，展开与否完全由用户点击决定。
///
/// 早期版本在思考中全量展开、结束又自动收回，列表会反复跳动；
/// 这里把「不随状态变化」的行为钉死，避免以后又被改回去。
void main() {
  const String reasoning = '第一步先确认内核模块版本，第二步读取 /proc 里的痕迹，第三步比对签名。';

  Widget wrap(Widget child) => AppBootstrap(
    builder: (BuildContext context) => MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );

  testWidgets('默认折叠，正文是固定两行的滚动区', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(const ChatReasoningCard(reasoning: reasoning)),
    );

    // 折叠态用定高滚动区代替截断：能手动滑，思考中自动跟到最新。
    expect(find.byKey(ChatReasoningCard.previewScrollKey), findsOneWidget);
    final Text body = tester.widget<Text>(find.text(reasoning));
    expect(body.maxLines, isNull);
    expect(ChatReasoningCard.collapsedLines, 2);
    expect(find.byType(SelectableText), findsNothing);
  });

  testWidgets('思考进行中也只露定高两行滚动区', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(const ChatReasoningCard(reasoning: reasoning, active: true)),
    );

    expect(find.byKey(ChatReasoningCard.previewScrollKey), findsOneWidget);
    final Text body = tester.widget<Text>(find.text('$reasoning▌'));
    expect(body.maxLines, isNull);
    expect(find.byType(SelectableText), findsNothing);
  });

  testWidgets('点击标题行展开全文，再点收回', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(const ChatReasoningCard(reasoning: reasoning)),
    );

    await tester.tap(find.byType(InkWell));
    await tester.pump();

    expect(find.byType(SelectableText), findsOneWidget);
    expect(
      tester
          .widgetList<Text>(find.byType(Text))
          .where((Text text) => text.data == reasoning),
      isEmpty,
    );

    await tester.tap(find.byType(InkWell));
    await tester.pump();

    expect(find.byType(SelectableText), findsNothing);
    expect(find.byKey(ChatReasoningCard.previewScrollKey), findsOneWidget);
  });

  testWidgets('思考结束不会自动收回，也不会自动展开', (WidgetTester tester) async {
    // 思考中保持折叠。
    await tester.pumpWidget(
      wrap(const ChatReasoningCard(reasoning: reasoning, active: true)),
    );
    expect(find.byType(SelectableText), findsNothing);

    // 结束思考：仍是折叠态。
    await tester.pumpWidget(
      wrap(const ChatReasoningCard(reasoning: reasoning)),
    );
    await tester.pump();
    expect(find.byType(SelectableText), findsNothing);
    expect(find.byKey(ChatReasoningCard.previewScrollKey), findsOneWidget);
  });

  testWidgets('用户手动展开后，状态变化不改变展开态', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(const ChatReasoningCard(reasoning: reasoning, active: true)),
    );
    await tester.tap(find.byType(InkWell));
    await tester.pump();
    expect(find.byType(SelectableText), findsOneWidget);

    await tester.pumpWidget(
      wrap(const ChatReasoningCard(reasoning: reasoning)),
    );
    await tester.pump();

    expect(find.byType(SelectableText), findsOneWidget);
  });

  testWidgets('标题行用脑子图标，思考中用动画而不是转圈', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(const ChatReasoningCard(reasoning: reasoning)),
    );
    expect(find.byType(AppBrainIcon), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpWidget(
      wrap(const ChatReasoningCard(reasoning: reasoning, active: true)),
    );
    await tester.pump();
    expect(find.byType(AppBrainIcon), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('标题随思考状态切换文案', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(const ChatReasoningCard(reasoning: reasoning, active: true)),
    );
    expect(find.text('正在思考…'), findsOneWidget);

    // 思考结束后改为带耗时的摘要，不再停留在「正在思考」。
    await tester.pumpWidget(
      wrap(const ChatReasoningCard(reasoning: reasoning)),
    );
    await tester.pump();
    expect(find.text('正在思考…'), findsNothing);
    expect(find.textContaining('思考了'), findsOneWidget);
  });
}
