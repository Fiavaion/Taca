---
paths:
  - "FS25_Taca/src/ui/**"
  - "FS25_Taca/src/control/**"
  - "FS25_Taca/l10n/**"
---
# Accessibility — binding for any UI or input change

Taca exists for a player who can rely on one hand at a time, has limited fine motor control and
reads slowly. A UI or input change that fails these is not done, however good it looks. The
requirement ids point at `docs/PRD.md`, which holds the full wording. Where a WCAG 2.2 AA
criterion applies to an in-game overlay (contrast, target size, not colour alone), it applies
here too.

## Non-negotiables

- **One hand, one simple action.** No hold, chord, double-click, timed press or drag in any
  default interaction (D4). Every continuous action has a latch form. Default bindings are
  single mouse buttons and single keys, all rebindable (CTL-10).
- **Mouse alone reaches everything** (G3). No typing anywhere: names and tags come from
  pick-lists (BRD-6, FLT-1).
- **Large, forgiving targets.** Primary buttons are at least 96 px tall at 1080p (BRD-5).
  Action Wheel selection is by pointer direction inside a sector, never by hitting a small
  target (ACT-2). Nothing interactive is smaller than 24×24 px at 1080p.
- **Icon, short label, `speak` string** on every element (D12). Labels are at most 3 words on
  the wheel and 6 words on a card. All text comes from the string table, never a literal.
- **Never colour alone.** State differs by shape, icon or word as well as colour (D12). The
  mode indicator must be readable in greyscale (CTL-6).
- **Contrast:** text at least 4.5:1 against what is behind it (3:1 for large text); icons and
  control outlines at least 3:1. Overlays draw on a moving 3D scene, so give text its own
  backing panel instead of relying on the scene.
- **Stable layout.** A command keeps its slice; cards do not reorder on their own; unavailable
  items are dimmed and marked with a reason, not removed (D11, ACT-3).
- **Low load.** At most 8 slices per ring and 5 cards per column, then "More" (ACT-1, BRD-5).
- **State is always visible.** The current mouse mode shows at all times (CTL-6). Anything that
  changes without the player acting raises a toast with an icon, short text and a sound cue
  (BRD-8).
- **Clicks go to one place.** While an overlay is open it marks mouse events as used, so the
  game does not also receive them, and steering angle and speed setpoint hold (ACT-6).
- **Scale.** Layouts survive UI scale 160% at 1080p with every control on screen (CFG-3).
- **Stop is always one action away** (CTL-3). No UI state may block it.

## How to verify (do this, don't assert it)

1. Unit-test what can be tested outside the game: sector hit-testing, card limits, fixed slice
   positions, every string id having a `speak` variant.
2. Check contrast on the actual colours in the theme file, against both a bright and a dark
   scene.
3. You cannot see the game. List what a person must check in-game for this change: one-handed
   reach, greyscale readability, target size, click leakage.
4. State in the change summary which of these you checked and how.
