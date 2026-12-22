import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:handu_link/app/theme/app_theme.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:handu_link/shared/widgets/common.dart';

import '../support/fonts.dart';

/// The shared layer's accessibility promises: contrast of the accent, focus
/// rings and field outlines for every accent in both modes, named fields,
/// target sizes, a reachable toast dismiss button and reduced motion.
void main() {
  setUpAll(loadAppFonts);

  final linux = TargetPlatformVariant.only(TargetPlatform.linux);

  Widget app(Widget child, {Brightness brightness = Brightness.dark, bool reduceMotion = false}) => ShadcnApp(
    theme: AppTheme.build(const AppSettings(), brightness),
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: AppComponentThemes(child: Center(child: child)),
      ),
    ),
  );

  group('colour', () {
    for (final brightness in Brightness.values) {
      for (final accent in AccentColor.values) {
        test('${accent.name} reaches its contrast targets (${brightness.name})', () {
          final scheme = AppTheme.build(AppSettings(accent: accent), brightness).colorScheme;
          final accentText = AccentShades.of(accent)?.on(brightness) ?? scheme.primary;
          final surfaces = {
            'page': scheme.background,
            'card': scheme.card,
            'popover': scheme.popover,
            'muted': scheme.muted,
            'hover': scheme.accent,
          };
          for (final MapEntry(key: name, value: surface) in surfaces.entries) {
            // Focus rings and field outlines are non-text: 3:1, both as the
            // app draws a ring (opaque) and as shadcn does (half opacity).
            expect(AppTheme.contrast(scheme.ring, surface), greaterThanOrEqualTo(3), reason: 'ring on $name');
            final halfRing = Color.alphaBlend(scheme.ring.withValues(alpha: 0.5), surface);
            expect(AppTheme.contrast(halfRing, surface), greaterThanOrEqualTo(3), reason: 'half-opacity ring on $name');
            // The rest are promised on the page, a card, a popover and a muted
            // row; the hover surface is checked for rings only.
            if (name == 'hover') continue;
            // The accent as text, and destructive text: 4.5:1.
            expect(AppTheme.contrast(accentText, surface), greaterThanOrEqualTo(4.5), reason: 'accent text on $name');
            final destructive = StatusColors.text(StatusColors.error, brightness);
            expect(AppTheme.contrast(destructive, surface), greaterThanOrEqualTo(4.5), reason: 'error text on $name');
            if (name != 'muted') {
              expect(
                AppTheme.contrast(AppTheme.fieldBorder(brightness), surface),
                greaterThanOrEqualTo(3),
                reason: 'field outline on $name',
              );
            }
          }
          // The label on a primary button.
          expect(AppTheme.contrast(scheme.primaryForeground, scheme.primary), greaterThanOrEqualTo(4.5));
          expect(scheme.ring.a, 1.0, reason: 'the ring is opaque');
        });
      }
    }

    test('the gold keeps the crest shades', () {
      final light = AppTheme.build(const AppSettings(), Brightness.light).colorScheme;
      final dark = AppTheme.build(const AppSettings(), Brightness.dark).colorScheme;
      expect(light.primary, Crest.gold);
      expect(light.primaryForeground, Crest.ink);
      // The focus ring is a deeper gold than the text, so that shadcn's
      // half-opacity outline still reaches 3:1.
      expect(light.ring, const Color(0xFF291D05));
      expect(dark.ring, const Color(0xFFE2B85E));
    });

    testWidgets('accent text and destructive text follow the mode', (tester) async {
      late Color accent, destructive;
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) {
              accent = AppTheme.accentText(context);
              destructive = AppTheme.destructiveText(context);
              return const SizedBox();
            },
          ),
          brightness: Brightness.light,
        ),
      );
      expect(accent, Crest.goldOnLight);
      expect(destructive, StatusColors.text(StatusColors.error, Brightness.light));
    }, variant: linux);

    for (final brightness in Brightness.values) {
      testWidgets('accent text is the accent\'s text shade, not the ring (${brightness.name})', (tester) async {
        for (final accent in AccentColor.values) {
          final theme = AppTheme.build(AppSettings(accent: accent), brightness);
          late Color text;
          await tester.pumpWidget(
            ShadcnApp(
              // A new app per accent: one app would animate between themes.
              key: ValueKey(accent),
              theme: theme,
              home: Builder(
                builder: (context) {
                  text = AppTheme.accentText(context);
                  return const SizedBox();
                },
              ),
            ),
          );
          expect(text, AccentShades.of(accent)?.on(brightness) ?? theme.colorScheme.primary, reason: accent.name);
        }
      }, variant: linux);
    }
  });

  testWidgets('focus outlines are opaque and 2 px in the ring colour', (tester) async {
    late FocusOutlineTheme? outline;
    late Color ring;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) {
            outline = ComponentTheme.maybeOf<FocusOutlineTheme>(context);
            ring = Theme.of(context).colorScheme.ring;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(outline?.border?.top.color, ring);
    expect(outline?.border?.top.width, Targets.focusRingWidth);
  }, variant: linux);

  // shadcn's buttons and text fields draw their own focus outline, `ring` at
  // half opacity, whatever the component theme says. What is drawn must
  // still reach 3:1 on every surface.
  for (final brightness in Brightness.values) {
    testWidgets('the rendered focus outline reaches 3:1 for every accent (${brightness.name})', (tester) async {
      Color outline(Finder of) {
        final boxes = tester.widgetList<DecoratedBox>(
          find.descendant(of: of, matching: find.byWidgetPredicate((w) => w is DecoratedBox)),
        );
        final sides = [
          for (final b in boxes)
            if (b.decoration case ShapeDecoration(shape: OutlinedBorder(:final side)) when side.width > 0) side,
        ];
        expect(sides, hasLength(1), reason: 'one focus outline');
        expect(sides.single.width, greaterThanOrEqualTo(Targets.focusRingWidth));
        return sides.single.color;
      }

      for (final accent in AccentColor.values) {
        final theme = AppTheme.build(AppSettings(accent: accent), brightness);
        final cs = theme.colorScheme;
        await tester.pumpWidget(
          ShadcnApp(
            key: ValueKey('$accent'),
            theme: theme,
            home: AppComponentThemes(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PrimaryButton(onPressed: () {}, child: const Text('Save')),
                    const SizedBox(width: 200, child: TextField()),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        final button = outline(find.byType(PrimaryButton));
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(find.descendant(of: find.byType(PrimaryButton), matching: find.byType(FocusOutline)), findsOneWidget);
        final field = outline(find.byType(TextField));
        for (final (name, surface) in [
          ('page', cs.background),
          ('card', cs.card),
          ('popover', cs.popover),
          ('muted', cs.muted),
          ('hover', cs.accent),
        ]) {
          for (final (what, colour) in [('button', button), ('text field', field)]) {
            final drawn = Color.alphaBlend(colour, surface);
            expect(
              AppTheme.contrast(drawn, surface),
              greaterThanOrEqualTo(3),
              reason: '${accent.name} ${brightness.name}: $what ring on $name',
            );
          }
        }
      }
    }, variant: linux);
  }

  testWidgets('a text field is outlined at 3:1', (tester) async {
    await tester.pumpWidget(app(const SizedBox(width: 200, child: TextField())));
    late TextFieldTheme? field;
    final context = tester.element(find.byType(TextField));
    field = ComponentTheme.maybeOf<TextFieldTheme>(context);
    expect(field?.border?.top.color, AppTheme.fieldBorder(Brightness.dark));
  }, variant: linux);

  group('LabeledField', () {
    testWidgets('names its field with the visible label', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        app(
          const SizedBox(
            width: 300,
            child: LabeledField(label: 'Host', help: 'A name or an address.', child: TextField()),
          ),
        ),
      );
      final node = tester.getSemantics(find.byType(TextField));
      expect(node.label, startsWith('Host'));
      expect(node.hint, 'A name or an address.');
      expect(node.flagsCollection.isTextField, isTrue);
      semantics.dispose();
    }, variant: linux);

    testWidgets('shows an error in red text with an icon, and says it', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        app(
          const SizedBox(
            width: 300,
            child: LabeledField(label: 'Port', error: 'Enter a number from 1 to 65535.', child: TextField()),
          ),
          brightness: Brightness.light,
        ),
      );
      final text = tester.widget<Text>(find.text('Enter a number from 1 to 65535.'));
      expect(text.style?.color, StatusColors.text(StatusColors.error, Brightness.light));
      expect(find.byIcon(LucideIcons.circleAlert), findsOneWidget);
      expect(tester.getSemantics(find.byType(TextField)).hint, 'Error: Enter a number from 1 to 65535.');
      semantics.dispose();
    }, variant: linux);
  });

  testWidgets('an icon action is at least 24 px square on a desktop', (tester) async {
    await tester.pumpWidget(
      app(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconAction(icon: LucideIcons.copy, tooltip: 'Copy', onPressed: () {}),
            IconAction(icon: LucideIcons.trash2, tooltip: 'Delete', onPressed: () {}),
          ],
        ),
      ),
    );
    for (final size in tester.widgetList(find.byType(IconAction)).map((w) => tester.getSize(find.byWidget(w)))) {
      expect(size.width, greaterThanOrEqualTo(Targets.minDesktop));
      expect(size.height, greaterThanOrEqualTo(Targets.minDesktop));
    }
  }, variant: linux);

  testWidgets('a toast has a real Dismiss button', (tester) async {
    final semantics = tester.ensureSemantics();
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
    showError(ctx, StateError('Disk full'), title: 'Could not save');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final dismiss = find.widgetWithIcon(IconAction, LucideIcons.x);
    expect(dismiss, findsOneWidget);
    expect(tester.getSize(dismiss).width, greaterThanOrEqualTo(Targets.minDesktop));
    // A named, focusable button that Enter presses once it has focus.
    expect(
      tester.getSemantics(find.bySemanticsLabel('Dismiss')),
      isSemantics(label: 'Dismiss', isButton: true, isFocusable: true, hasTapAction: true),
    );
    Focus.of(tester.element(find.descendant(of: dismiss, matching: find.byIcon(LucideIcons.x)))).requestFocus();
    await tester.pump();
    expect(_focusedWithin(tester, dismiss), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Could not save'), findsNothing);
    await tester.pump(ToastDurations.error);
    semantics.dispose();
  }, variant: linux);

  group('reduced motion', () {
    testWidgets('a connecting dot pulses only when motion is allowed', (tester) async {
      await tester.pumpWidget(app(const StatusDot(color: StatusColors.connecting, pulse: true)));
      expect(find.descendant(of: find.byType(StatusDot), matching: find.byType(FadeTransition)), findsOneWidget);
      await tester.pumpWidget(app(const StatusDot(color: StatusColors.connecting, pulse: true), reduceMotion: true));
      expect(find.descendant(of: find.byType(StatusDot), matching: find.byType(FadeTransition)), findsNothing);
    }, variant: linux);

    testWidgets('a toast appears at once', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox();
            },
          ),
          reduceMotion: true,
        ),
      );
      showInfo(ctx, 'Copied');
      await tester.pump();
      await tester.pump();
      expect(find.text('Copied'), findsOneWidget);
      await tester.pump(ToastDurations.message + const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Copied'), findsNothing);
    }, variant: linux);

    testWidgets('durations drop to zero', (tester) async {
      late Duration d;
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) {
              d = Motion.duration(context, const Duration(milliseconds: 300));
              return const SizedBox();
            },
          ),
          reduceMotion: true,
        ),
      );
      expect(d, Duration.zero);
    }, variant: linux);
  });

  group('PressableRow', () {
    testWidgets('is a named button that Enter, Space and a tap press, with a focus ring', (tester) async {
      final semantics = tester.ensureSemantics();
      var presses = 0;
      await tester.pumpWidget(
        app(
          PressableRow(
            label: 'Open web-1',
            onPressed: () => presses++,
            builder: (context, state) =>
                SizedBox(width: 200, height: 32, child: Text(state.focused ? 'focused' : 'idle')),
          ),
        ),
      );
      expect(
        tester.getSemantics(find.byType(PressableRow)),
        isSemantics(label: 'Open web-1', isButton: true, hasTapAction: true, isFocusable: true),
      );
      await tester.tap(find.byType(PressableRow));
      expect(presses, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(find.text('focused'), findsOneWidget);
      final ring = tester.widget<DecoratedBox>(
        find.descendant(of: find.byType(PressableRow), matching: find.byType(DecoratedBox)).first,
      );
      expect((ring.decoration as BoxDecoration).border?.top.width, Targets.focusRingWidth);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
      expect(presses, 4);
      semantics.dispose();
    }, variant: linux);
  });
}

bool _focusedWithin(WidgetTester tester, Finder finder) {
  final focus = FocusManager.instance.primaryFocus?.context;
  if (focus == null) return false;
  final target = tester.element(finder);
  var found = identical(focus, target);
  if (!found) {
    focus.visitAncestorElements((e) {
      found = identical(e, target);
      return !found;
    });
  }
  return found;
}
