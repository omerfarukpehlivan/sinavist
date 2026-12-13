import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/core/services/purchase_service.dart';
import 'package:sinavist/app/theme.dart';
import 'package:sinavist/features/profile/presentation/widgets/paywall_plan_card.dart';

void main() {
  Widget host({double textScale = 1}) => MaterialApp(
    theme: AppTheme.light,
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final plan in SubscriptionPlan.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PaywallPlanCard(
                  title: plan.title,
                  priceText: plan.priceText,
                  subText: plan.subText,
                  badge: plan.badge,
                  isSelected: plan == SubscriptionPlan.yearly,
                  isRecommended: plan == SubscriptionPlan.yearly,
                  onTap: () {},
                ),
              ),
          ],
        ),
      ),
    ),
  );

  for (final scale in [1.0, 1.5]) {
    testWidgets(
      'PaywallPlanCard: 3 kart aynı yükseklikte, 360px ve ${scale}x yazıda taşmaz',
      (tester) async {
        tester.view.physicalSize = const Size(360, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        await tester.pumpWidget(host(textScale: scale));
        await tester.pumpAndSettle();

        final heights = tester
            .elementList(find.byType(PaywallPlanCard))
            .map((e) => (e.renderObject! as RenderBox).size.height)
            .toSet();
        expect(heights.length, 1, reason: 'tüm plan kartları eşit yükseklikte');
        expect(tester.takeException(), isNull);
      },
    );
  }
}
