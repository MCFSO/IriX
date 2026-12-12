// FRP 提供商横排切换条测试：
// 1. 五家提供商横向排成一排（同一行、从左到右），不再是下拉框；
// 2. 点击任意一家都会回调该家的 id；
// 3. 选中项与未选中项背景色不同（一眼看出当前面板属于谁）；
// 4. 运行数徽标只在该家真有隧道在跑时出现，登录绿点跟随登录状态；
// 5. 各家的 frpc 进程 key 前缀互不重叠 —— 这是「多家 FRP 同时映射」的前提。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:irix/services/chmlfrp_provider.dart';
import 'package:irix/services/custom_frp_provider.dart';
import 'package:irix/services/frp_provider.dart';
import 'package:irix/services/hayfrp_provider.dart';
import 'package:irix/services/openfrp_provider.dart';
import 'package:irix/services/sakurafrp_provider.dart';
import 'package:irix/widgets/frp_provider_switcher.dart';

void main() {
  /// 渲染切换条（宽视口，五家一次全部可见）。
  Future<void> pumpSwitcher(
    WidgetTester tester, {
    String selectedId = 'openfrp',
    ValueChanged<String>? onChanged,
    Map<String, int> runningCounts = const {},
    Map<String, bool> loggedIn = const {},
  }) async {
    tester.view.physicalSize = const Size(1400, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: FrpProviderSwitcher(
              selectedId: selectedId,
              onChanged: onChanged ?? (_) {},
              runningCounts: runningCounts,
              loggedIn: loggedIn,
              runningTooltip: (count) => '$count 条隧道运行中',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder tab(String id) => find.byKey(ValueKey('frp-tab-$id'));

  testWidgets('五家提供商横向排成一排', (tester) async {
    await pumpSwitcher(tester);

    final rects = <Rect>[];
    for (final kind in FrpProviderKind.values) {
      expect(tab(kind.id), findsOneWidget, reason: '${kind.label} 应出现在切换条里');
      rects.add(tester.getRect(tab(kind.id)));
    }

    // 同一行：垂直中心一致。
    for (final rect in rects) {
      expect(rect.center.dy, closeTo(rects.first.center.dy, 0.5));
    }
    // 从左到右依次排开，互不重叠。
    for (var i = 1; i < rects.length; i++) {
      expect(
        rects[i].left,
        greaterThan(rects[i - 1].right),
        reason: '${FrpProviderKind.values[i].label} 应在上一家右侧',
      );
    }
  });

  testWidgets('点击任意一家都会回调对应 id', (tester) async {
    String? picked;
    await pumpSwitcher(tester, onChanged: (value) => picked = value);

    await tester.tap(tab('sakurafrp'));
    await tester.pumpAndSettle();
    expect(picked, 'sakurafrp');

    await tester.tap(tab('hayfrp'));
    await tester.pumpAndSettle();
    expect(picked, 'hayfrp');
  });

  testWidgets('选中项与未选中项的背景色不同', (tester) async {
    await pumpSwitcher(tester, selectedId: 'chmlfrp');

    Color backgroundOf(String id) => tester
        .widget<Material>(
          find.descendant(of: tab(id), matching: find.byType(Material)),
        )
        .color!;

    expect(backgroundOf('chmlfrp'), isNot(backgroundOf('openfrp')));

    await pumpSwitcher(tester, selectedId: 'openfrp');
    expect(backgroundOf('openfrp'), isNot(backgroundOf('chmlfrp')));
  });

  testWidgets('运行数徽标只在该家有运行隧道时出现', (tester) async {
    await pumpSwitcher(
      tester,
      runningCounts: const {'openfrp': 2, 'hayfrp': 1},
    );

    expect(find.byKey(const ValueKey('frp-tab-badge-openfrp')), findsOneWidget);
    expect(find.byKey(const ValueKey('frp-tab-badge-hayfrp')), findsOneWidget);
    expect(find.byKey(const ValueKey('frp-tab-badge-chmlfrp')), findsNothing);
    expect(find.byKey(const ValueKey('frp-tab-badge-sakurafrp')), findsNothing);
    // 数字就是该家正在跑的隧道条数。
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('frp-tab-badge-openfrp')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('登录状态点颜色跟随登录状态', (tester) async {
    await pumpSwitcher(tester, loggedIn: const {'openfrp': true});

    Color dotOf(String id) {
      final container = tester.widget<Container>(
        find.byKey(ValueKey('frp-tab-status-$id')),
      );
      return (container.decoration! as BoxDecoration).color!;
    }

    expect(dotOf('openfrp'), Colors.greenAccent);
    expect(dotOf('hayfrp'), isNot(Colors.greenAccent));
  });

  test('各家的 frpc 进程 key 前缀互不重叠', () {
    final providers = <FrpProvider>[
      OpenFrpProvider(),
      CustomFrpProvider(),
      ChmlFrpProvider(),
      SakuraFrpProvider(),
      HayFrpProvider(),
    ];

    final prefixes = <String>{};
    for (final provider in providers) {
      final kind = FrpProviderKind.fromId(provider.id);
      expect(provider.processKeyPrefix, kind.processKeyPrefix);
      expect(provider.tunnelKey('42'), '${kind.processKeyPrefix}42');
      prefixes.add(kind.processKeyPrefix);
    }

    // 五家前缀各不相同 ⇒ 五家的 frpc 进程与配置文件名不会互相覆盖，
    // 可以同时映射不同服务器。
    expect(prefixes.length, FrpProviderKind.values.length);
    expect(prefixes.contains('ofrp-'), isTrue);
    expect(prefixes.contains('custom-'), isTrue);
  });
}
