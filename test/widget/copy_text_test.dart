import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/theme/app_theme.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

void main() {
  final linux = TargetPlatformVariant.only(TargetPlatform.linux);

  Widget app(Widget child) => ShadcnApp(
    theme: AppTheme.build(const AppSettings(), Brightness.dark),
    home: AppComponentThemes(child: Center(child: child)),
  );

  Future<BuildContext> pumpContext(WidgetTester tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) {
            ctx = context;
            return const SizedBox();
          },
        ),
      ),
    );
    return ctx;
  }

  testWidgets('copyText puts the text on the clipboard, then says so', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    final ctx = await pumpContext(tester);
    await copyText(ctx, '/srv/www/index.html', 'Path copied');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(copied, ['/srv/www/index.html']);
    expect(find.text('Path copied'), findsOneWidget);
    await tester.pump(ToastDurations.message + const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Path copied'), findsNothing);
  }, variant: linux);

  test('an error toast stays long enough to read; messages are unchanged', () {
    expect(ToastDurations.error, const Duration(seconds: 15));
    expect(ToastDurations.message, const Duration(seconds: 4));
  });

  testWidgets('an error toast is still there after a message would have gone', (tester) async {
    final ctx = await pumpContext(tester);
    showError(ctx, StateError('Disk full'), title: 'Could not save');
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(find.textContaining('Could not save'), findsOneWidget);
    await tester.pump(ToastDurations.error);
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Could not save'), findsNothing);
  }, variant: linux);
}
