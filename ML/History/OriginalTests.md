# MathInk 0.9.1 verification

## Run on Swift 6.2.3 for Linux

| Check | Result |
| --- | --- |
| Original maths, geometry and graph suite | 81/81 passed |
| Recognition, layout and automatic answer checks | 206/206 passed |
| Persistence and page size checks | Passed |
| Swift syntax, modular and combined distribution | Passed |
| ZIP integrity, source comparison, entry points and copy parity | Passed |

This patch tests handwritten slashes, stacked operators, integral hooks in both directions, conflicting exponents, variable context, manual calculus operations and fractional output. Earlier cases cover multipart digits, reversed strokes, flattened and conflicting powers, a numeric stack, a stray mark across lines, dotted letters and nearby numeric assignments. Check that the Lab transfer carries edits and that switching lines in Check retains draft text.

The fixture suite uses measured dark component rectangles at five scales, synthetic stroke paths and simulated recognition strings. These are regression checks. They do not measure Apple Pencil recognition accuracy. Storage tests use Foundation and omit the Apple-only Combine observation wrappers on Linux. The original handoff manifest and baseline packaging checks also passed.

**Device testing remains open.** No Xcode build, iPadOS launch, Apple Pencil input, live Vision or PencilKit reading, real-device latency measurement, native Liquid Glass inspection or PDF rendering was possible in this environment. The GitHub workflow includes a simulator build and type-checks the combined file on a Mac.

## Retest on a new page

Start with the calculus cases in README.md. In Check, verify that switching between Differentiate and Integrate preserves both the polynomial and the original ink. Test Lab → Calc with 3x² + 2x + 5 and compare the two commands. Continue with 2² and 22 side by side, then sin(30), a two-column derivative and pinch zoom. Finish each automatic request with two horizontal strokes. Confirm the result follows the same grid as the original ink. Choose Fit page width after zooming. Repeat with Lab open and closed, in portrait and landscape. Collapse and restore Focus on paper. Check that the controls and pen tray remain reachable at a narrow split-screen width.

| ID | Input | Expected result checked in Swift |
| --- | --- | --- |
| A | 5 + 5 = | 10 |
| B | 2² with two different offsets, 2³, 5¹⁰ | 4, 4, 8, 9765625. Unresolved raised digits require review. |
| C | 22 = and 2 × 2 = | 22 and 4 |
| D | y = 3x² + x with stacked dy/dx below | 6x + 1 |
| E | y = 5x² + 5 with dy/dx below | 10x |
| F | 6 x 5 = | 30, including a simulated dropped crossed mark |
| G | sin(30), cos(60°), tan(90) | 0.5, 0.5, undefined. A partial reading of 300 from eight strokes is held for review. |
| H | 3x + 5 = | Needs a value or a complete equation |
| I | dy/dx without a nearby function | No answer. A remote column is excluded. |
| J | 2x + 6 = 18 with and without final = | x = 6. Use Check for the version without the final trigger. |
| K | d/dx((x+1)^2) and ∫(6x²+4)dx | 2x + 2 and 2x³ + 4x + C |
| L | x = 2 above 2x + 5 = | 9. The assignment cannot come from a different column. |
| M | 5², stacked 5 over 2 | 25 and 2.5 |
| N | y = 3x² + 2x + 5 above stacked dy/dx | 6x + 2 |
| New photo 1 | y = 5x² + 3x with stacked dy/dx | 10x + 3 |
| New photo 2 | f(x) = 3x³ + 2x² + 5x − 10 with stacked dy/dx | 9x² + 4x + 5 |

On device, verify that an automatic answer appears only once beside the final equals. Try Undo on the result, erase and redraw the equals, and change pages or background the app during recognition. Check that no result lands on a different page. Duplicate the page, make independent edits, reopen it and compare the PDF with the notebook. Check a second column with no nearby definition and an ordinary fraction. Test light and dark surroundings, Reduce Motion, large text, double-tap and squeeze where supported.

For a missed case, open Check → Recognition details before changing the ink. Record the device, build and SDK where known. The diagnostic duration covers recognition after grouping and excludes the automatic pause. Only share details you intend others to see.

| Test ID | Device / SDK | Raw reading | Selected expression | Answer or message | Scan time |
| --- | --- | --- | --- | --- | --- |
| | | | | | |
