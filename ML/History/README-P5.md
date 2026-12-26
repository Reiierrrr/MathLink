# MathLink Prototype 5

Open **MathInk.swiftpm** in Swift Playgrounds on iPad and tap Run. Keep the package together, including its Sources/Resources folder. The internal package name and identifiers are unchanged to preserve compatibility. Keep your earlier build as a backup. Use a fresh page for the comparison because a saved answer can still be attached to an unchanged row.

## What's new

Prototype 5 includes the 102,144,252-parameter RowNet fine-tuned on 8,126 real handwriting examples plus synthetic replay. It recognizes 21 types of symbol. The app keeps paired bracket curves in the model input and rejects old 4.2 model files. The original notebook format and local processing are unchanged.

On 3,498 isolated UCI pen digits from unseen writers, the exported model went from 59.4% to 95.0% correct. Grouping full expressions remains difficult. The joint reader matched 23 of 97 complete handwritten expressions in a small development diagnostic, compared with 14 before. Check every transcript. These results do not measure accuracy on iPad.

This is a **noncommercial prototype**. Training used UCI PenDigits by E. Alpaydin and F. Alimoglu (CC BY 4.0) and Google LLC's MathWriting (CC BY-NC-SA 4.0). See [training credits, methods and results](ML/README.md). The same source credits are under **… → Training data credits**. No paid credits or personal data were used.

## First check

From a notebook, choose **… → Run recognition check**. The app passes six prepared symbol masks to RowNet, reports the transcription and elapsed time, and checks four calculator cases and six synthetic stroke cases. The expected results are a RowNet pass for `5y+5=0` with **Calculator · 4 of 4 passed** and **Stroke checks · 6 of 6 passed**. The synthetic check supplies a typed function for the derivative and simulates a conflicting OCR reading for the last test. It does not exercise the camera, Vision, PencilKit or page grouping. If it reports the model is unavailable, tap **… → Load RowNet from folder**. In Files, select the extracted **MathLink-Prototype5** folder that contains MathInk.swiftpm. The app validates the model with a test mask, saves an offline copy in its local storage and reruns the check. The fallback requires around 104 MB of additional free space. The original pipeline remains available.

Use **… → RowNet 102M v5** to compare new handwriting with the extra model enabled or disabled. This changes future readings. To revisit a line, select it in **Check** and use **Scan again**. Open **Recognition details** to see the model candidate, minimum token score and other readings. The self-test directly checks the network even when the toggle is off.

## Repeat the iPad test

1. Write `5+5=` twice, then write `6+6=` as a control. Expect 10, 10 and 12. If the digits disagree, check the preview and tap **Edit**. A review is safer than an incorrect automatic answer.
2. Write 5³ and 5⁴, each followed by an equals sign. Expect 125 and 625. Use a separate line for `2×5=` and expect 10.
3. Write `y=3x³+5x` on one line. Directly below it, write dy above a fraction bar and dx below, then add an equals sign on the right. Expect 9x² + 5.
4. Write a stacked 5 over 5 followed by an equals sign. Expect 1.
5. If a row stalls, tap **Edit** or **Check**, select that row and open **Recognition details**. Check what the app read before judging its answer. Compare a new example with RowNet switched off.

## Other examples

| Write | Then write directly below | Expected |
| --- | --- | --- |
| 5y + 5 = 0 | y = | −1 |
| y = 2 | 5y + 5 = | 15 |
| y = 3x² + x + 5 | dy/dx = | 6x + 1 |
| ∫3x² + x + 5 · dx = | | x³ + x²/2 + 5x + C |
| f(x) = x + 1 | f(x)² = | x² + 2x + 1 |

Keep the second line in the same column. With no value for y, `5y+5=` needs a value or a right-hand side. The calculator supports linear equations in a single variable and polynomials in x. It will ask for review when competing readings disagree in certain digits. Always check your transcription.

Try these in **Lab → Calc** or type into **Check** if handwritten notation is unclear. For two-line examples use **Lab → Steps** with the definition first.

- `∫[0,2](3x²+x+5)dx` evaluates to 20. Bounds use the explicit bracket syntax. Recognizing handwritten limits positioned above and below the integral is outside this build.
- For `f(x)=3x²+x+5`, try `f(2)=`, `f'(2)=` and `f''(x)=`. The expected outputs are 19, 13 and 6.
- Powers accept positive integer exponents up to 12 for a defined function, with degree and magnitude checks.

## Retained recognition features

- Stroke direction and lower-loop shape help separate 5 and 6. New contours cover compact 3s, open 4s, 5s, 6s, d and y. A clear open 4 with a matching pen path can invalidate a conflicting neural 1 in a superscript.
- Aligned digit disagreements can trigger review even if several digits differ. Short uncertain readings appear beside the review hint. Matching errors across all readers can still produce incorrect answers.
- Each side of a stack can use pen or OCR evidence. Unresolved sides can also use a separate RowNet pass with local support. A conflicting numeric crop requires review.
- The recording supplied regression targets only. No video frames or notebook data are included.

## Existing features

- RowNet predicts 12 positions together from 16×16 stroke masks. Swift groups strokes and supplies geometry for exponents, integrals and equality. RowNet proposes a reading in Check. It can support a shape reading, recover certain incomplete readings and flag conflicting digits. A model-only guess needs review. Scores have no guarantee of calibration.
- A completed line and nearby context are tracked by position and stroke coordinates. Editing them invalidates matching Prototype 4 automatic answers. Manual notes and earlier answers are preserved. Completed requests are scanned newest first after a pause. Interrupted work remains eligible. A reviewed or undone line is skipped until a relevant change or manual retry.
- An isolated x or y request can bind to a nearby linear equation. A verified differential can have a small centered multiplication dot before it. Inline answers scale with typical stroke height.
- The library and canvas retain the existing design. No hardware-line filtering or external requests were added.

See **TESTS.md** for checks and limitations and **ML/README.md** for training notes. Older documentation in ML/History only describes earlier releases.
