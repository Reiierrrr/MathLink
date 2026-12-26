# MathLink Prototype 9 — review and worksheet update

Open MathInk.swiftpm in Swift Playgrounds. Back up notebooks before installing. P9 retains P8 model weights and automatic recognition; no new training or accuracy claim. In Check handwriting, choose a single line for symbol alternatives, or All steps and Worksheet variables for ordered assignments. Confirm the reading before saving. Worksheet mode is manual and displays recalculated results as text, not automatic ink. Example: x=5, y=2x+3, z=x+y, z= on separate lines. Edit x to recalculate. Use normal Check for equation solving. Single-character correction suggestions are based on equal-length candidate disagreement, not calibrated confidence. Native iPad build remains unverified.

## P8 baseline documentation (historical)

# MathLink Prototype 8

Version 0.10.0, build 21 · Swift Playgrounds for iPad · Offline recognition

## Open the app

1. Keep Prototype 7 and a backup of your notebooks. In Files, tap the ZIP to extract it. Open the extracted folder and tap **MathInk.swiftpm** in Swift Playgrounds. Tap **Run**. The internal package name and app identifiers are unchanged.
2. Open a notebook and choose **… → Run recognition check**. With the default models on, look for **P8 equations · pass**, **P7 CNN · pass**, **RowNet 102M v5 · pass**, 4/4 calculator checks, 6/6 stroke checks and 4/4 page layout checks. The checks use synthetic examples. They do not measure your handwriting.
3. Start on a blank page. Use a pen, finish a question with two short horizontal strokes for the equals sign and pause briefly. A blue answer stays separate from your pencil strokes. If MathLink asks for review, tap **Edit** or **Check**. Select or edit the reading, then check the answer before inserting it.

The source and portable Swift tests were exercised on Linux. An Apple SDK build and tests with PencilKit, Vision and Apple Pencil are still needed.

## What changed

The new reader was trained on 6,019 complete handwritten rows. It reads a pen stroke together with nearby strokes, deciding whether it starts a new symbol or belongs to the previous one. It also looks for raised and lowered writing. It runs offline. The project already contains the weights.

A review prompt can have the right transcription. Check the first line before editing. A line with a missing operand or unsupported notation can stay as a draft. The app should ask for confirmation when strong sources disagree. It still makes mistakes, particularly on overlapping strokes, small numbers and long strings.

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

Turn on **… → Full equations (P8)**. This enables the supporting CNN and stroke layout readers. Turning off P8 alone keeps the P7 glyph reader. The toggle clears prior scan results. For a version-to-version comparison use the original P7 ZIP, since review behavior has also changed.

If the 102M model is unavailable, use **… → Load RowNet from folder** and select the extracted folder containing the playground. Keep about 104 MB free for the copy. The small models are embedded and can run without that external resource. Check the P8 toggle if you previously disabled compact recognition.

See [REPORT.md](REPORT.md) for measured results and limitations, [TESTS.md](TESTS.md) for reproducible commands, and [ML/README.md](ML/README.md) for datasets, credits and training. This is a noncommercial prototype using UCI PenDigits and Google MathWriting. Keep the included attribution and license information.
