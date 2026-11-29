# S10 — Reading the game's own menus aloud

**Question.** Can the text of a focused or hovered base-game menu element be read from Lua?

**Pass condition.** Shop, contracts and help text readable on request.

**Status: PROVISIONAL — not run in the game. Nothing is built on it.**

## Answer so far

- The game's focus manager can be asked for the focused menu element
  (`FocusManager:getFocusedElement()`), and a text element gives its text (`getText()`). Both
  are in the game's own Lua, and one reference mod calls the first.
- Not known: whether pointing at an element with the mouse focuses it, or only the keyboard
  and gamepad do; how to get from a focused button or list row to the words shown on it (the
  words are usually child elements); and whether a Taca input can fire at all while the
  game's menu is open, because the game switches to its menu input context.
- Because of the last point "Read this" covers Taca's own screens only (SPK-2). In the
  game's menus Taca takes no input at all.

Evidence: community LUADOC `script/GUI/FocusManager.md` (getFocusedElement, with code) and
`script/GUI/TextElement.md` (getText, with code).

## In-game check

1. Open the shop and run in the console:
   `print(FocusManager:getFocusedElement())` while pointing at an item with the mouse, then
   after moving the selection with the arrow keys. Note whether the element changes with the
   mouse.
2. For the element returned, print `element.name`, `element.typeName`, and for each entry of
   `element.elements` its `typeName` and, where it has one, `getText()`.
3. Repeat on a contract in the contracts list and on a help page.
4. Bind "Read this" to a key and press it with the shop open: note whether `log.txt` gains a
   `[Taca]` line (set Taca's log level to debug first).

## If it fails

PRD fallback: the companion reads the screen region near the pointer instead (screen text
recognition). That is a companion feature with its own design and is not built.

## Result

Not run yet.
