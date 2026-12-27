# Design system: Material 3 components

`modules/common/m3/` is the shell's component library. Each file is one component
from [Material 3](https://m3.material.io/components), named as Material 3 names it and
drawn only from `Appearance` tokens, so it follows the wallpaper palette.

```qml
import qs.modules.common            // Appearance
import qs.modules.common.widgets    // StyledText, MaterialSymbol and the shell widgets
import qs.modules.common.m3 as M3   // always with `as M3`

M3.Button { variant: "tonal"; text: "Retry"; materialIcon: "refresh"; onClicked: YtDlp.retry() }
```

**Always import it as `M3`.** Several names (`Button`, `Switch`, `Slider`, `TextField`,
`RadioButton`) also exist in `QtQuick.Controls`; the qualifier makes it unambiguous
which one a file means. The lint rejects an unqualified import.

To see every component live, with a property panel, run the explorer:

```sh
qs -p design-system.qml                                   # from the repo root
qs -p design-system.qml ipc call designSystem openTab Chip
```

## Rules

1. **Build from the catalog.** Before writing a `Rectangle` + `MouseArea`, a styled
   `RippleButton`, or an inline `component Foo: Rectangle`, find the Material 3
   component for it below. Pick the variant by emphasis, as the M3 guideline for that
   component describes.
2. **A missing component goes here, not inline in a panel.** Read its M3 guideline,
   add `modules/common/m3/<Name>.qml`, add a page to `design-system.qml`, and add a
   row to this table and to `widget-catalog.html`. See the `design-system` skill.
3. **Adjust through properties, not overrides.** If a panel needs a different look,
   add a property or variant to the component. Don't reassign `background`,
   `contentItem` or colours from a panel.
4. **Tokens only.** Colours, sizes, radii, spacing and animation come from
   `Appearance` (`colors`, `m3colors`, `sizes.m3*`, `rounding`, `spacing`,
   `stateLayer`, `animation`). Interactive colours come from
   `ColorUtils.stateLayer(container, content, Appearance.stateLayer.hover)`.

## Shared conventions

| Property | Meaning |
| --- | --- |
| `variant` | The M3 variant as a lowercase string: `"filled"`, `"tonal"`, `"outlined"`, … |
| `text` | The label (headline for `ListItem`) |
| `materialIcon` | A Material Symbols name (`"refresh"`). `icon` is taken by `AbstractButton` |
| `selected` | M3's selected state (toggle buttons, filter chips). **Controlled**: bind it to your state and change that state in `onClicked` |
| `toggleable` | The control is a toggle, so its unselected state wears the neutral surface roles rather than the variant's own |
| `enabled: false` | M3 disabled colours (38% content, 12% container). Don't fade with `opacity` |

## Catalog

Status: **native** is implemented in this directory. **wraps** re-exports a widget from
`modules/common/widgets`. Use the M3 name in new code. The implementation can then move into
this directory later without changing any callers. Old widget names whose implementation has
moved here (`StyledSwitch`, `StyledSlider`, `FloatingActionButton`, …) are thin wrappers
around the M3 file, kept until their callers are migrated.

| M3 component | Use | Status | API |
| --- | --- | --- | --- |
| [Buttons](https://m3.material.io/components/buttons) | `M3.Button` | native | `variant`: filled · tonal · outlined · text · elevated · indicator (workspace dot, `occupied`, transparent state layer); `shape`: round · square · rectangular; `text`, `materialIcon`, `trailingText` + `trailingMonospace`, `emphasized` (title-weight label), `toggleable`, `selected`, `selectedVariant`: filled · tonal, `content` (slot), `externalHover`, `error`; quick setting tile: `tileLayout`, `supportingText`, `leadingAction`, `leadingSelected`, `trailingIcon`; `labelSize` |
| [Button groups](https://m3.material.io/components/button-groups) | `M3.ButtonGroup` | native | `variant`: connected · segmented; connected children use `M3.Button` or `M3.IconButton`; segmented `options`, `currentValue`, `selected(value)`, optional `configKey`, `readOnly`, `equalWidth`, `surface`, `compact`, `segmentStyle`: outlined · filled (separate filled segments for packed rows) |
| [Icon buttons](https://m3.material.io/components/icon-buttons) | `M3.IconButton` | native | `variant`: standard · filled · tonal · outlined; `size`: small · medium · xsmall · compact · xlarge; `shape`: round · square; `materialIcon`, `iconSource`, `iconFilled` for filled action glyphs, `tooltip`, `toggleable`, `selected`, `selectedVariant`: tonal · filled, `iconSize`, `iconRotation`, `error`, `dotColor` for a colour swatch |
| [FAB](https://m3.material.io/components/floating-action-button) | `M3.Fab` | native | `variant`: primary · secondary · tertiary; `size`: regular · toolbar; `iconText`, `buttonText`, `expanded` (extended FAB), `elevated`, `tooltip`, `baseSize` |
| [Chips](https://m3.material.io/components/chips) | `M3.Chip` | native | `variant`: assist · filter · input · suggestion; `text`, `materialIcon`, `selected`, `readOnly` for a locked but legible choice, `compact` (28px), `trailingText` (a size after the label), `removable`, `removeClicked()` |
| [Cards](https://m3.material.io/components/cards) | `M3.Card` | native | `variant`: filled · elevated · outlined; children stack in a column; `shape`: square · large · round; `tone`: highest · high (a card that holds cards); `padding`, `spacing`, `interactive`, `clicked()`, controlled `selected`, `selectedVariant`: tonal · filled, `error` for warning content |
| [Dialogs](https://m3.material.io/components/dialogs) | `M3.Dialog`, `M3.DialogOverlay` + `M3.DialogCard` | wraps `WindowDialog`, `OverlayDialog` + `OverlayDialogCard` | Basic in-panel dialog: `show`, `dismiss()`, `backgroundWidth`, `backgroundHeight`; overlay: `open()`, `close()`, `dismissed()`, `closeFinished()`; card: `outlinedSurface`; content uses `M3.DialogTitle`, `M3.DialogParagraph` (`error`), `M3.DialogSectionHeader`, `M3.DialogButtonRow` |
| [Lists](https://m3.material.io/components/lists) | `M3.ListItem` | native | `text`, `overline`, `supportingText`, `leadingIcon` / `leadingIconSource` / `leadingText`, `trailingIcon`, `trailingText`, `selected`, `textFormat`, `monospace`, `interactive`, `compact`, `dense` (48px rows with body-sized text), `emphasized` (a row that heads a section), `expandable` + controlled `expanded` (a chevron, with hover and focus on the whole row while closed and on the chevron while open), `disclosure` (a slim pill that shows or hides the rows after it), `leadingIconColor`, `density` (0 to -3); children go to the trailing slot, `leadingData` for a custom leading element, `headlineLeadingData` before the headline, `supportingData` under it |
| [Menus](https://m3.material.io/components/menus) | `M3.Menu` | native | Filled menu surface for `M3.MenuItem` rows and `M3.Divider` groups |
| [Menus](https://m3.material.io/components/menus) | `M3.MenuItem` | native | `text`, `leadingIcon`, `leadingIconSource`, `trailingIcon`, `trailingText`, `selectionControl`: none · checkbox · radio + `checkState`, `density` (0 to -3), `reserveLeadingIcon`, `reserveSelectionControl` |
| [Menus](https://m3.material.io/components/menus) | `M3.ExposedDropdownMenu` | wraps `StyledComboBox` | `model`, `currentIndex`, `activated(index)`, `buttonIcon` |
| [Menus](https://m3.material.io/components/menus) | `M3.FilterableExposedDropdownMenu` | wraps `FilterableComboBox` | `sourceModel`, `selectedValue`, `valueActivated(value)`, `filterPlaceholderText`, `noResultsText`, `popupMaxHeight` |
| [Divider](https://m3.material.io/components/divider) | `M3.Divider` | native | `vertical`, `insetStart`, `insetEnd` |
| [Badges](https://m3.material.io/components/badges) | `M3.Badge` | native | `text` (empty draws the small dot; four characters at most) |
| [Checkbox](https://m3.material.io/components/checkbox) | `M3.Checkbox` | native | `text`, `checked`, `tristate`/`checkState`, `error` |
| [Radio button](https://m3.material.io/components/radio-button) | `M3.RadioButton` | native | `description`, `checked` |
| [Switch](https://m3.material.io/components/switch) | `M3.Switch` | native | `checked`, `toggled()` |
| [Sliders](https://m3.material.io/components/sliders) | `M3.Slider` | native | `value`, `from`, `to`, `configuration: M3.Slider.Configuration.S` (XS · S · M · L · XL · Wavy); `materialIcon`, `secondaryMaterialIcon` (horizontal, non-mirrored), `secondaryIconPosition` (normalized position, default 0.3), `stopIndicatorValues`, `dividerValues`, `muted` (greyed but still interactive) |
| [Text fields](https://m3.material.io/components/text-fields) | `M3.TextField` | native | Outlined Material control with floating label, explicitly selected even under the shell's Basic style; `text`, `placeholderText`, `readOnly` |
| [Text fields](https://m3.material.io/components/text-fields) | `M3.TextArea` | native | `variant`: filled · outlined; multiline `text`, `placeholderText`, `readOnly`, `wrapMode`, `error`; `surface: false` for embedded editors |
| [Search](https://m3.material.io/components/search) | `M3.SearchBar` | native | the search bar's input: `text`, `placeholderText`, `compact` (40px); leading icon and trailing `M3.IconButton`s go beside it |
| [Progress indicators](https://m3.material.io/components/progress-indicators) | `M3.LinearProgressIndicator` | native | `value`, `wavy`, `indeterminate` |
| [Progress indicators](https://m3.material.io/components/progress-indicators) | `M3.CircularProgressIndicator` | native | `value`, `indeterminate`, `fill`, `implicitSize` |
| [Loading indicator](https://m3.material.io/components/loading-indicator) | `M3.LoadingIndicator` | native | `loading` |
| [Tooltips](https://m3.material.io/components/tooltips) | `M3.Tooltip` | wraps `StyledToolTip` | `text`, `extraVisibleCondition`; `M3.IconButton` has a `tooltip` property already |
| [Snackbar](https://m3.material.io/components/snackbar) | `M3.Snackbar` | native | `variant`: single-line · two-line; `text`, `supportingText`, `leadingIcon`, `actionText`, `actionTooltip`, `progress`, `actionClicked()` |
| [Navigation rail](https://m3.material.io/components/navigation-rail) | `M3.NavigationRail` | native | `model: [{ name, icon }]`, `currentIndex`, `expanded`, `tabSelected(index)` |
| [Tabs](https://m3.material.io/components/tabs) | `M3.Tabs` + `M3.Tab` | native | `variant`: secondary · compact (toolbar pill); `currentIndex`, `incrementCurrentIndex()`, `decrementCurrentIndex()`; tab `text`, `materialIcon`, `variant` |
| [Toolbars](https://m3.material.io/components/toolbars) | `M3.Toolbar` + `M3.ToolbarTextField` | native | `variant`: floating · docked; `elevated`, `padding`, `spacing`; children form the row: `M3.IconButton` (toggles with `selectedVariant: "tonal"`), `M3.ToolbarTextField` (`placeholderText`, `drawsOwnText`); pair a `M3.Fab { size: "toolbar"; variant: "tertiary" }` beside it |

### M3 components not in the catalog yet

These are served by a widget in `modules/common/widgets` until they are added here. Use the
existing widget rather than writing a new one, and consider adding the M3 component instead.

| M3 component | Existing widget |
| --- | --- |
| [Search](https://m3.material.io/components/search) view (the expanded results surface; `M3.SearchBar` is in the catalog) | the launcher's `SearchWidget` |
| [Date pickers](https://m3.material.io/components/date-pickers) | `CalendarWidget` grid, built from `M3.Button` toggles (not shown anywhere since the control panel redesign) |
| [Sheets](https://m3.material.io/components/bottom-sheets), [Time pickers](https://m3.material.io/components/time-pickers), [Carousel](https://m3.material.io/components/carousel) | none yet |

### Shell foundations (not M3 components, keep using them)

`StyledText` (all text), `MaterialSymbol` (all icons), `StyledRectangularShadow` (elevation),
`StyledFlickable` / `StyledListView` / `StyledScrollBar` (scrolling), `Revealer`,
`FadeLoader`, `StatusBadge` (a labelled status pill — not an M3 badge), `NoticeBox`,
`ContentPage` / `ContentSection` / `ConfigRow` / `ConfigSwitch` / `ConfigSpinBox` (settings pages).

## Migrating a widget

Migrate one panel at a time and leave its behaviour alone.

1. Run `.agents/skills/design-system/lint.py --all <panel files>`. It lists legacy widgets with
   their M3 replacements, inline components that reinvent one, and hard-coded colours.
2. Replace them one at a time. `StyledSwitch` → `M3.Switch` and the other wrapped
   components are drop-in. Use `M3.Button { variant: "text" }` for dialog actions,
   `M3.Button { materialIcon: ... }` for labelled icon buttons, `M3.Divider` for
   separators, and `M3.ListItem` for interactive list rows.
3. Styled `RippleButton`s and inline components need a closer look. Name the M3 component the
   design means, then pick the variant. If none fits, add a variant or property here (Rule 3).
4. Preview it (`.agents/skills/preview-widget`) and compare it with the design in `design/`
   if the panel has one.

## Lint enforcement

Run `.agents/skills/design-system/lint.py` before finishing a change. It checks every
tracked and non-ignored untracked QML file, including unchanged files on a clean
branch. A file argument limits the scan to that whole file; `--all` explicitly
selects the same whole-repository or whole-file behaviour.

Legacy widgets with M3 replacements are errors outside `modules/common/widgets/`
and `modules/common/m3/`, where compatibility wrappers and implementations live.
Hex colour literals outside `modules/common/Appearance.qml` and M3 imports without
`as M3` are also errors. Any error makes the command exit with status 1.

Legacy construction is detected in property values and inline component base types,
and legacy enum references are checked too. The replacement table covers retired button
and dialog helpers, multiline text fields, menus, connected/segmented button groups, tabs and toolbar controls.
Comments and string contents do not count as type usage.

Direct panel restyles of `RippleButton`, Qt control `Button`, and `M3.*` components
produce advisory warnings for `background`, `contentItem`, colour roles and radius
properties. Use a shared variant or supported `content` API. Library implementations
and compatibility wrappers are exempt; nested custom drawing elements are not controls.
Changed scans report added styling properties inside existing control blocks.

The lint is a lexical check, not a QML parser. Imported aliases, custom subclasses,
JavaScript code embedded in template strings and external property assignments still
need manual review. Inline components and possible 1px Rectangle dividers remain
warnings for manual review. The remaining findings are a shared tab bar bottom border, a region selection
aim line, the fan curve plot and screen translator bounding boxes. The tab border
is inside a shared widget implementation; the other findings are custom drawing
elements rather than controls with M3 replacements.

For a focused check of added lines, use `lint.py --changed`, optionally with
`--base REF` or file arguments. Use the default scan to check for regressions
across the repository.

The tooltip sweep is complete. Panels, settings and shared shell widgets use
`M3.Tooltip` or a component's `tooltip` property. `StyledToolTip` remains only
as the implementation used inside the M3 component library.

The media player uses the wallpaper palette for its controls, text, visualizer and
background. Album art remains an image, but does not generate a separate control
palette. Its play/pause action uses the medium IconButton size and iconFilled,
with the existing filled/tonal and square/round presentation properties.
