# EDRAK UI handoff

The approved look of the app: dark only, black and white, call warning 5a (ember glow), footer A.
Every screen is drawn at 390 x 844 logical pixels.

| File or folder | What it is | How to use it |
|---|---|---|
| `screens/` | One picture per approved screen | The target. Compare each built screen with its picture by eye, side by side |
| `html/` | The same screens as plain HTML, with exact sizes, colours and texts. Open in any browser | Read the exact values here. The pages show the final, still state |
| `tokens.json` | Colours, type, spacing, radii, touch size, motion | The only source of values for the app code |
| `wallpaper_tile.svg` | The chat wallpaper pattern | Repeat it, with the colours from `tokens.json` |
| `fonts/` | Readex Pro (variable, weights 160 to 700) and its licence | Bundle both files with the app |
| `source/` | The files the pictures were made from | Read only for the motion (`@keyframes`) and the tap behaviour. Do not open them in a browser: they need a tool that is not here |
| `options/` | Looks that were not chosen | Do not build them |

In `source/`, only the `.p1` colours count. `.p2` and `.p3` are other palettes. Footer B, the wallpapers "dots" and "plain", and the call
looks "glass" and "lines" were not chosen.

Three things in the pictures change in the app, as the plan says: the keypad button in a call, the **+** button in the chat box, and the
button texts listed in the copy table.
