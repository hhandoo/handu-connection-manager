# Interface design

handuLINK is a private SSH and SFTP console for people who look after
servers. Its main job is to get you to the right server quickly and to make
sure you always know which kind of server you are typing into. The design
follows from that.

The tokens live in `lib/app/theme/app_theme.dart`; the shared pieces in
`lib/shared/widgets/common.dart`.

## Colour

| Name | Dark | Light | Use |
| --- | --- | --- | --- |
| Page | `#121214` | `#F7F7F8` | Window background |
| Card | `#17171A` | `#FFFFFF` | Raised surfaces, lists, dialogs |
| Muted | `#212126` | `#EFEFF1` | Hover, selected rows, inputs at rest |
| Line | `#2C2C32` | `#DEDEE2` | Borders and dividers |
| Text | `#ECECEE` | `#18181B` | Body text |
| Quiet text | `#9A9AA3` | `#5F5F68` | Secondary text (6.4:1 and 5.9:1) |
| Crest gold | `#C9962B` | `#C9962B` | The accent: primary buttons, selection, focus |
| Gold as text | `#E0B354` | `#8A6412` | Gold on a surface (`AppTheme.accentText`) |

The gold comes from the app's crest. It is the only accent: use it for the
one primary action in a region, the current selection and keyboard focus,
and nowhere else. Text on a gold fill is near-black (`Crest.ink`), not white.
Users can pick another accent in Settings; code asks the theme for
`colorScheme.primary` and `AppTheme.accentText`, never for the gold itself.

### Environments are the loudest colour

| Environment | Colour |
| --- | --- |
| Production | `#E5484D` red |
| Staging | `#F07D2E` orange (never amber, which would read as the accent) |
| Development | `#3E9BFF` blue |
| Testing | `#9B7BFF` violet |

The one bold element of the design is the **environment rail**
(`EnvironmentRail`): a 3 px bar in the environment's colour along the
leading edge of everything that belongs to that server: its row in a list,
its terminal tab and its terminal pane. A production terminal is framed in
red and names its environment in its header. Nothing else in the interface
competes with it, so keep everything around it quiet.

Status colours (online, connecting, offline, error) are for state only and
always come with words or an icon. For status or environment colours used as
text, go through `StatusColors.text`, which returns shades that pass WCAG AA.

## Type

- **IBM Plex Sans** for the interface; **IBM Plex Mono** (`monoFont`) for
  anything a person might type or copy: host names, user@host, paths, ports,
  fingerprints, commands. The terminal uses the font chosen in Settings.
- Scale: 12 (captions, section labels), 14 (body, rows), 16 (emphasis),
  18 (page titles), 24 (rare display numbers). Weights 400, 500, 600.
  Chips (pills, key hints) are the one exception, at 11.
- Section headings: `SectionLabel` (12, quiet) over a group of rows, as in
  the sidebar; `PageSection` (14, a hairline below) for a part of a page.
- Sentence case everywhere. No spaced-out capitals for labels.
- Don't join facts with middle dots. Lay them out, or drop the one that
  repeats something already shown (an environment pill and the same word in
  the meta line).

## Layout

- 4-point spacing (`Space`). Tight inside a group, open between groups.
- Rows, not cards, for lists. A card is for a discrete object you act on;
  a section of a page is set off by spacing and a line, not a box.
- One primary button per region. Others are outline or ghost.
- Name buttons by what they do: "New connection", not "New"; "Disconnect",
  and its toast says "Disconnected".

## Motion

Only in answer to something the person did (opening, expanding, a transfer
finishing). No entrance animations. Respect the platform's reduced-motion
setting.
