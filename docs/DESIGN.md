# Interface design

handuLINK is a private SSH and SFTP console for people who look after
servers. Its main job is to get you to the right server quickly and to make
sure you always know which kind of server you are typing into. The design
follows from that.

The tokens live in `lib/app/theme/app_theme.dart`; the shared pieces in
`lib/shared/widgets/common.dart`.

## Color

| Name | Dark | Light | Use |
| --- | --- | --- | --- |
| Page | `#121214` | `#F7F7F8` | Window background |
| Card | `#17171A` | `#FFFFFF` | Raised surfaces, lists, dialogs |
| Muted | `#212126` | `#EFEFF1` | Hover, selected rows, inputs at rest |
| Line | `#2C2C32` | `#DEDEE2` | Dividers and card borders (decorative) |
| Field outline | `#6B6B74` | `#85858D` | Text fields and selects, 3:1 (`AppTheme.fieldBorder`) |
| Text | `#ECECEE` | `#18181B` | Body text |
| Quiet text | `#9A9AA3` | `#5F5F68` | Secondary text (6.4:1 and 5.9:1) |
| Crest gold | `#C9962B` | `#C9962B` | The accent fill: primary buttons, selection markers |
| Gold as text | `#E0B354` | `#8A6412` | Gold on a surface (`AppTheme.accentText`) |
| Focus ring | `#E2B85E` | `#291D05` | `colorScheme.ring`: keyboard focus (see below) |
| Destructive | `#D92D20` | `#D92D20` | Destructive buttons, error borders and fills |
| Destructive as text | `#FF6369` | `#B42318` | Error text and icons (`AppTheme.destructiveText`) |

The gold comes from the app's crest. It is the only accent: use it for the
one primary action in a region, the current selection and keyboard focus,
and nowhere else. Text on a gold fill is near-black (`Crest.ink`), not white.
Users can pick another accent in Settings; code asks the theme for
`colorScheme.primary` and `AppTheme.accentText`, never for the gold itself.

Every accent has the same five shades (`AccentShades`): a fill, a shade
for text on light surfaces and one for dark surfaces, and a focus-ring
shade for each mode. The text shades reach 4.5:1 on the page, a card, a
popover and a muted row; the label on a fill is near-black or white,
whichever has the higher contrast (at least 4.5:1). The stored accent never
changes: violet is drawn as `#7C3AED` so that its white label passes.
Neutral uses the zinc theme's own primary for text and ring.

The ring shades are deeper than the text shades on purpose. shadcn's
buttons, text fields, switches and selects draw their own focus outline,
`colorScheme.ring` at half opacity and 3 px wide, and do not read the
app's component theme. Each ring shade keeps its accent's hue and reaches
3:1 even at half opacity over the page, a card, a popover, a muted row and
the hover surface (3.08 at worst; neutral 3.2 in light and 4.7 in dark);
drawn opaque, as the app's own rows do, it reaches 7.9:1 or more. In light
mode that makes the ring a very deep shade of the accent.

| Accent | Fill | Text on light | Text on dark | Ring on light | Ring on dark |
| --- | --- | --- | --- | --- | --- |
| Gold | `#C9962B` | `#8A6412` | `#E0B354` | `#291D05` | `#E2B85E` |
| Blue | `#3B82F6` | `#0B5EE7` | `#4C8DF7` | `#042050` | `#9ABFFA` |
| Violet | `#7C3AED` | `#763FF4` | `#9E77F7` | `#320892` | `#C8B1FA` |
| Emerald | `#10B981` | `#0A7753` | `#10B981` | `#03261B` | `#13DB99` |
| Amber | `#F59E0B` | `#8F5C06` | `#F59E0B` | `#2C1C02` | `#F7B13A` |
| Rose | `#F43F5E` | `#D00C2E` | `#F55570` | `#630616` | `#FAA7B5` |

Use `colorScheme.destructive` for fills and borders, and
`AppTheme.destructiveText` for words and for icons drawn on a surface.

### Environments are the loudest color

| Environment | Color |
| --- | --- |
| Production | `#E5484D` red |
| Staging | `#F07D2E` orange (never amber, which would read as the accent) |
| Development | `#3E9BFF` blue |
| Testing | `#9B7BFF` violet |

The one bold element of the design is the **environment rail**
(`EnvironmentRail`): a 3 px bar in the environment's color along the
leading edge of everything that belongs to that server: its row in a list,
its terminal tab and its terminal pane. A production terminal is framed in
red and names its environment in its header. Nothing else in the interface
competes with it, so keep everything around it quiet.

Status colors (online, connecting, offline, error) are for state only and
always come with words or an icon. For status or environment colors used as
text, go through `StatusColors.text`, which returns shades that pass WCAG AA
(4.5:1) on the page, a card, a popover, a selected (muted) row and the
hover surface, bare and under a pill's 12% tint. In light mode, staging
text is `#9C3D06` and online text `#146C44`.

## Type

- **IBM Plex Sans** for the interface; **IBM Plex Mono** (`monoFont`) for
  anything a person might type or copy: host names, user@host, paths, ports,
  fingerprints, commands. The terminal uses the font chosen in Settings.
- Scale (`TypeScale`): 12 `caption` (captions, section labels), 14 `body`
  (body, rows), 16 `emphasis`, 18 `title` (page titles), 24 `display`
  (rare display numbers). Weights 400, 500, 600. Chips (pills, key hints)
  are the one exception, at 11 (`TypeScale.chip`). There is no 13 or 15;
  use the tokens rather than `fontSize:` literals.
- Section headings: `SectionLabel` (12, quiet) over a group of rows, as in
  the sidebar; `PageSection` (14, a hairline below) for a part of a page.
- Sentence case everywhere. No spaced-out capitals for labels.
- US English in everything a person reads: color, favorites, license,
  canceled. Identifiers, routes and stored values keep their names.
- Don't join facts with middle dots. Lay them out, or drop the one that
  repeats something already shown (an environment pill and the same word in
  the meta line).

## Layout

- 4-point spacing (`Space`). Tight inside a group, open between groups.
- Rows, not cards, for lists. A card is for a discrete object you act on;
  a section of a page is set off by spacing and a line, not a box.
- One primary button per region. Others are outline or ghost.
- Rows of buttons give way to large text: `PageHeader` moves its actions
  below the title in a pane under 600 px or with text above 1.5 times, and
  `ActionRow` moves its buttons below the text with text above 1.5 times in
  a window under 1100 px. At normal size on a desktop they stay on one
  line.
- Name buttons by what they do: "New connection", not "New"; "Disconnect",
  and its toast says "Disconnected".

### Sizes

| Thing | Size |
| --- | --- |
| Icon in a row, a button or a toolbar | 14–16 (`IconAction` default 15, +3 on touch) |
| Icon beside a page or dialog title | 18 |
| Empty-state icon | 22 in a 48 tile |
| Icon beside a field error | 12 |
| Pointer target on a desktop | at least 24 × 24 (`Targets.minDesktop`) |
| Touch target | at least 44 × 44 (`Targets.minTouch`) |
| Focus ring | 2 px in `colorScheme.ring` (`Targets.focusRingWidth`); shadcn controls draw 3 px at half opacity |
| Top bar, status bar | 44, 26 (`Chrome`) |
| Sidebar | 232, or 56 compact (`Chrome`) |

## Focus and keyboard

- Everything that can be clicked can be reached with Tab and pressed with
  Enter or Space, and shows where focus is.
- The focus ring is drawn in `colorScheme.ring`, the accent's ring shade
  (see Color), so it reaches 3:1 on every surface in both modes. Custom
  rows draw it opaque: `Border.all(color: cs.ring, width:
  Targets.focusRingWidth)`. shadcn's buttons, clickables, text fields and
  switches ignore `AppComponentThemes` and draw `ring` at half opacity,
  3 px wide; the ring shades are chosen so that this passes too. Do not
  set `ring` to a lighter shade, and do not use it for text: use
  `AppTheme.accentText`.
- `DataTableView` outlines the whole table in the ring while it has focus,
  and marks the selected row with a 3 px bar in the accent text shade at
  its leading edge, not only with the muted tint.
- For a row that acts as a button, use `PressableRow`: focus, hover and
  pressed states, the ring, Enter / Numpad Enter / Space, the click cursor
  and one button node for screen readers.
- Show shortcuts with the platform's modifier (⌘ on macOS, Ctrl elsewhere),
  and hide key hints on touch screens (`KeyHint` does).

## Accessibility

- Text 4.5:1, large text and non-text (icons, field outlines, focus rings)
  3:1, in both modes and for every accent. `test/widget/design_system_test.dart`
  checks the tokens.
- Color is never the only signal: status comes with a word or an icon, a
  field error with an icon and text (`LabeledField(error: …)`), not only a
  red border.
- Every field has a name: `LabeledField` gives its visible label to the
  control and reads help and errors as its hint.
- Every icon-only control has a tooltip, which is also its spoken name
  (`IconAction`).
- A failed load (`ErrorPanel`) is read out as it appears ("Error: …", then
  the hint); its Retry stays a button of its own.
- Toasts are read out as they appear and have a real Dismiss button. A
  pointer over a toast keeps it open; errors stay longer than messages and
  are also written to the log (Settings, Diagnostics).

## Motion

Only in answer to something the person did (opening, expanding, a transfer
finishing). No entrance animations. Respect the platform's reduced-motion
setting: pass every duration through `Motion.duration(context, …)`, which
is zero when `MediaQuery.disableAnimationsOf` is true, and draw repeating
motion (the connecting dot's pulse) still when `Motion.reduced(context)`.
