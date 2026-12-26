# MathLink Prototype 7

Version 0.9.9, build 20 · Swift Playgrounds for iPad · Offline recognition

## Open the app

1. Keep Prototype 6 and a backup of your notebooks. In Files, tap the ZIP to extract it. Open the extracted folder and tap **MathInk.swiftpm** in Swift Playgrounds. Tap **Run**. The internal package name and app identifiers are unchanged.
2. Open a notebook and choose **… → Run recognition check**. With the default models on, look for **P7 CNN · pass**, **RowNet 102M v5 · pass**, 4/4 calculator checks, 6/6 stroke checks and 4/4 page layout checks. The checks use synthetic examples. They do not measure your handwriting.
3. Start on a blank page. Use a pen, finish a question with two short horizontal strokes for the equals sign and pause briefly. A blue answer stays separate from your pencil strokes. If MathLink asks for review, tap **Edit** or **Check**. Select or edit the reading, then check the answer before inserting it.

The source and portable Swift tests were exercised on Linux. An Apple SDK build and tests with PencilKit, Vision and Apple Pencil are still needed.

## Test your writing

| Write | Look for |
|---|---|
| 5 + 5 = and 6 + 6 = on different lines | 10 and 12 |
| 5³ = and 5⁴ = with smaller raised digits | 125 and 625 |
| 5y + 5 = 0 and then y = directly below | y = −1 |
| y = 3x³ + 5x and then stacked dy/dx = below | 9x² + 5 |
| ∫ 3x² + x + 5 dx = | x³ + x²/2 + 5x + C |
| 5 above a bar, 2 below, and = to the right | 2.5 |
| 1/2 + 3/4 = with two separate fraction bars | 1.25 |

Try separate columns, two-stroke 4s, crossed 7s and editing a number after the answer appears. Try 5 over 5 too, but check the transcript as well as the value. A different equal pair could also give 1.

## If a line is wrong

**Check → Recognition details** shows the first reading, alternatives, reasons for review, timings, and which input strokes formed each symbol. A high score describes one glyph. It cannot guarantee the whole expression. The blue answer can be undone. A source equation above a short request must itself be readable before the app can use it.

For a private test sample, select just one line in **Check**, correct or confirm the text and choose **More → Export labeled row…**. Save with a unique name. The JSON holds the label and stroke coordinates. It is never uploaded automatically. Keep different writing sessions separate. Avoid names or other personal information in exported rows.

## Models and recovery

Leave **Handwriting CNN (P7)** and **Stroke layout and compact model** enabled. Turning off the CNN keeps the older classifier and the updated layout code. The original P6 ZIP is the baseline for an exact comparison.

If the 102M model is unavailable, use **… → Load RowNet from folder** and select the extracted folder containing the playground. Keep about 104 MB free for the copy. Both small models are embedded and can run without that external resource. Check the CNN toggle if you previously disabled compact recognition.

See [REPORT.md](REPORT.md) for measured results and limitations, [TESTS.md](TESTS.md) for reproducible commands, and [ML/README.md](ML/README.md) for datasets, credits and training. This is a noncommercial prototype using UCI PenDigits and Google MathWriting. Keep the included attribution and license information.
