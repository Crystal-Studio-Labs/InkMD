import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkmd_flutter/app/inkmd_app.dart';
import 'package:inkmd_flutter/core/theme.dart';
import 'package:inkmd_flutter/features/vault/local_vault_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const viewports = <Size>[
    Size(360, 640),
    Size(390, 844),
    Size(768, 1024),
    Size(1280, 800),
  ];

  testWidgets(
      'Workspace renders with zero RenderFlex overflow across 4 viewports and all 9 themes',
      (WidgetTester tester) async {
    for (final size in viewports) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      for (final spec in InkMdThemes.all) {
        SharedPreferences.setMockInitialValues({
          'inkmd_onboarding_done': true,
          'inkmd_color_theme': spec.key,
        });

        final overflowErrors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          final msg = details.exceptionAsString();
          if (msg.contains('overflowed') || msg.contains('RenderFlex')) {
            overflowErrors.add(details);
          } else {
            prevOnError?.call(details);
          }
        };

        try {
          await tester.pumpWidget(
            InkMdApp(
              key: ValueKey('${size.width}x${size.height}-${spec.key}'),
              skipSplash: true,
              vaultService: const LocalVaultService(enableDiskIo: false),
              enableUpdateCheck: false,
            ),
          );
          await tester.pumpAndSettle();
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(
          overflowErrors,
          isEmpty,
          reason:
              'Overflow at ${size.width.toInt()}x${size.height.toInt()} with theme ${spec.key}: $overflowErrors',
        );
      }
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('Key actions expose accessible tooltips/Semantics labels',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({'inkmd_onboarding_done': true});

    await tester.pumpWidget(
      const InkMdApp(
        skipSplash: true,
        vaultService: LocalVaultService(enableDiskIo: false),
        enableUpdateCheck: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Save Note (Ctrl+S)'), findsOneWidget);
    expect(find.byTooltip('Switch View Mode'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.byTooltip('About InkMD'), findsOneWidget);
    expect(find.byTooltip('Toggle Vault Sidebar'), findsOneWidget);
    expect(find.byTooltip('Toggle Outline Sidebar'), findsOneWidget);
  });
}
