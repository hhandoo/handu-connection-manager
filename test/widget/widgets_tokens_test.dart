import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:handu_link/app/theme/app_theme.dart';
import 'package:handu_link/core/platform/platform_info.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/features/connections/ui/profile_fields.dart';
import 'package:handu_link/features/connections/ui/quick_connect.dart';
import 'package:handu_link/shared/widgets/common.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

/// The feature code on the shared pieces: rows that link, field errors in
/// their own slot, and the quick connect checkbox's target.
void main() {
  setUpAll(loadAppFonts);

  final linux = TargetPlatformVariant.only(TargetPlatform.linux);

  Widget app(Widget child, {Brightness brightness = Brightness.dark}) => ShadcnApp(
    theme: AppTheme.build(const AppSettings(), brightness),
    home: AppComponentThemes(child: Center(child: child)),
  );

  testWidgets('a row that goes to a page is read as a link and opens with Enter', (tester) async {
    final semantics = tester.ensureSemantics();
    var opened = 0;
    await tester.pumpWidget(
      app(
        PressableRow(
          link: true,
          label: '3 connections',
          onPressed: () => opened++,
          builder: (context, s) => const Text('3 connections'),
        ),
      ),
    );
    final node = tester.getSemantics(find.byType(PressableRow));
    expect(node.label, '3 connections');
    expect(node.flagsCollection.isLink, isTrue);
    expect(node.flagsCollection.isButton, isFalse);

    Focus.of(tester.element(find.text('3 connections'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(opened, 1);
    semantics.dispose();
  }, variant: linux);

  testWidgets('a profile field writes its error under it in the error shade, keeps its help and says it', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final controller = TextEditingController(text: '70000');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      app(
        SizedBox(
          width: 320,
          child: ProfileTextField(
            label: 'Port',
            controller: controller,
            error: 'Port must be 1–65535.',
            help: 'Usually 22.',
          ),
        ),
        brightness: Brightness.light,
      ),
    );
    expect(find.byType(FieldError), findsOneWidget);
    final text = tester.widget<Text>(find.text('Port must be 1–65535.'));
    expect(text.style?.color, StatusColors.text(StatusColors.error, Brightness.light));
    expect(find.text('Usually 22.'), findsOneWidget, reason: 'the help stays');
    // Read out as it appears, and with the field when it takes focus.
    final announced = tester.getSemantics(find.byType(FieldError));
    expect(announced.label, 'Error: Port must be 1–65535.');
    expect(announced.flagsCollection.isLiveRegion, isTrue);
    final hint = tester.getSemantics(find.byType(TextField)).hint;
    expect(hint, startsWith('Error: Port must be 1–65535.'));
    expect(hint, contains('Usually 22.'));
    semantics.dispose();
  }, variant: linux);

  testWidgets('an inheritable row passes its error to the error slot', (tester) async {
    await tester.pumpWidget(
      app(
        const SizedBox(
          width: 320,
          child: InheritableRow<Object?>(label: 'Port', error: 'Port must be 1–65535.', child: TextField()),
        ),
      ),
    );
    expect(find.widgetWithText(FieldError, 'Port must be 1–65535.'), findsOneWidget);
  }, variant: linux);

  group('quick connect', () {
    setUp(() => PlatformInfo.debugIsMacOS = false);
    tearDown(() => PlatformInfo.debugIsMacOS = null);

    testWidgets('"Save as connection" is at least 24 px high and its whole row toggles it', (tester) async {
      final env = await pumpApp(tester, location: '/terminal');
      await tester.tap(find.text('Quick connect').last);
      await settle(tester);
      expect(find.byType(QuickConnectForm), findsOneWidget);

      final label = find.text('Save as connection');
      final row = find
          .ancestor(of: label, matching: find.byWidgetPredicate((w) => w is GestureDetector && w.excludeFromSemantics))
          .first;
      expect(tester.getSize(row).height, greaterThanOrEqualTo(Targets.minDesktop));

      CheckboxState state() => tester.widget<Checkbox>(find.ancestor(of: label, matching: find.byType(Checkbox))).state;
      final before = state();
      // Beside the label, inside the row but outside the checkbox itself.
      await tester.tapAt(tester.getTopRight(row) + const Offset(-4, 2));
      await tester.pump();
      expect(state(), isNot(before));
      await finish(tester, env);
    }, variant: linux);
  });
}
