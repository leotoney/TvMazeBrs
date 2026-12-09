---
name: roku-ui-colors
description: The channel's shared color palette (components/utils/Theme.brs) and the focus/unfocused colors every list, row, card and label must use. Use whenever adding or changing a screen, widget, MarkupList, LabelList, RowList, card or label in this project, or when asked about colors, focus styling, theming or changing a color.
---

# UI colors: one palette, one look per element type

## The palette lives in code: `components/utils/Theme.brs`

`Theme()` returns every color the channel uses, as `0xRRGGBBAA` strings. **It is the only place a color value is written.** To change a color across the whole UI, change its value in `Theme.brs` and sideload (`roku-sideload` skill, or F5 in VS Code). This file only says which key to use where, so it never lists values.

| Key | Use |
|---|---|
| `bgScreen` | Scene background (`MainScene.brs`) |
| `bgPanel` | side panels (Home nav panel) |
| `bgPlaceholder` | frame behind a poster or thumbnail while it loads |
| `bgVideo` | full-screen video background |
| `focusAccent` | focus pill of every list |
| `focusFootprint` | focus pill of a list that doesn't have focus |
| `focusNone` | no footprint, for lists whose rows contain images |
| `textPrimary` | focused text, titles, headings, row labels |
| `textSecondary` | unfocused item text, body text, status messages |
| `textTertiary` | subtitles, hints, section headings, unfocused descriptions |
| `textDisabled` | missing data ("No image", "Not rated") |
| `textFocusedBody` | description of a focused list item |
| `accentMeta` | ratings, details/air-date lines, active-genre bar |
| `accentAction` | action entries such as Search in the genre list |

A new color: add a key to `Theme()` with a comment, add a row here, then use it.

## How components use it

- The component XML includes `<script type="text/brightscript" uri="pkg:/components/utils/Theme.brs" />`; components with an inline `<script>` get the tag before it.
- **No color attributes in XML** (`color`, `focusedColor`, `rowLabelColor`, `*BlendColor`): XML can't read `Theme()`. Set them in `init()`.
- Plain labels and rectangles: one call in `init()`:
  ```brightscript
  ApplyThemeColors([
      ["title", "textPrimary"]
      ["hint", "textTertiary"]
  ])
  ```
  Pairs of node id and key; it sets each node's `color`.
- Other fields: `Theme().focusAccent`, etc. In an item component (card, list item) cache it once, `m.theme = Theme()` in `init()`, and use `m.theme.*` in focus handlers, which run on every focus change.
- Don't name a local variable `theme`: it shares a name with the function. Use `colors = Theme()`.

## Rules per element type

### MarkupList and LabelList (genre list, seasons, episodes)
- Focus: `focusBitmapUri = pkg:/images/focus_pill.9.png`, `focusBitmapBlendColor = focusAccent`.
- Footprint: the same pill with `focusFootprintBlendColor = focusFootprint`, or `focusNone` where a footprint would cover images (episode list).
- `drawFocusFeedback = true`.
- Item text: `textSecondary` unfocused, `textPrimary` focused. LabelList: `color` and `focusedColor`. MarkupList item: switch in its `focusPercent` handler.
- Second line (description): `textTertiary` unfocused, `textFocusedBody` focused.
- An icon in an item is a white PNG with `blendColor` = the label's current color.

### RowList (Home genre rows, Search results)
- `drawFocusFeedback = false`: the card draws its own focus ring.
- Row labels: `rowLabelColor = textPrimary`, bold system font.

### Cards (ShowCard and any future RowList item)
- Poster frame `bgPlaceholder`; placeholder image `pkg:/images/placeholder.png` for loading and failed.
- Focus ring `pkg:/images/focus_ring.9.png` (white), on top of the poster, `opacity` = focus amount.
- Title: `textSecondary` unfocused, `textPrimary` focused.
- Rating line: `accentMeta`, or `textDisabled` when there is no value.
- Colors don't depend on the card style: `default` and `large` differ only in size.

### Labels on screens
- Screen title or brand: `textPrimary`, `font:LargeBoldSystemFont`.
- Subtitle, hint or section heading ("Seasons", "Episodes"): `textTertiary`.
- Body text and status messages: `textSecondary`.
- Metadata line (year, network, air date): `accentMeta`.
- Persistent selection marker (bar in the genre list): `accentMeta`.

## Check after a change

No color literal may appear outside `Theme.brs`; this must print nothing:
```powershell
Get-ChildItem components -Recurse -Include *.xml,*.brs | Where-Object Name -ne 'Theme.brs' | Select-String -Pattern '0x[0-9A-Fa-f]{8}'
```
Then sideload (`roku-sideload`): a misspelled key gives `invalid`, which shows up as a type-mismatch error in the console.
