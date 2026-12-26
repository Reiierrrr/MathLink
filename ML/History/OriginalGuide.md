# MathInk 0.9.1

A SwiftUI and PencilKit maths notebook for iPad and iPhone. This source release targets iOS and iPadOS 17 or later. It runs locally and needs no API key. Keep your original project and notes.

## Differentiation and integration

- Write a function such as **y = 3x² + 2x + 5**. On the next line in the same column write **dy/dx =** using a horizontal fraction bar or a slash. Expect **6x + 2**. You can also write **d/dx** followed by the polynomial and an equals sign.
- Write **∫(6x² + 4) dx =** on one line. Expect **2x³ + 4x + C**. Leave a little space between the expression and dx. Use two short horizontal strokes for the final equals. For a nearby function, **∫y dx =** uses that function. Write each request immediately below its own definition.
- If a handwritten operator is missed, open **Check**, select the line with the polynomial itself, correct any misread symbols and choose **Differentiate** or **Integrate**. Confirm uncertain text with **Use this reading**. These actions save a labelled maths note so that the result cannot be mistaken for another value of the original expression.
- **Lab → Calc** has the same two tools. Enter just the expression, such as **3x^2 + 2x + 5**. In Auto you can also type **diff(x^3)** or **int(2x)**. The calculator supports polynomials in x, first derivatives and indefinite integrals. Definite integrals, trigonometric calculus and variable denominators remain unsupported.

The path reader checks the sign and differential independently of the integrand. Simple fractional coefficients can be written as x³/3. Ink and answer layers are separate. The app does not change your handwriting. Letter shapes, overlapping symbols and tightly spaced lines can still cause errors.

Write x = 2 on one line, then 2x + 5 = just below it in the same column. The result should be 9. The value applies only to a nearby expression. There is no global variable memory. Plain signed decimal values of x are supported.

## Run on iPad

Choose one route.

- **Import the app.** Unzip MathInk-0.9.1-iPad.zip in Files. Open MathInk091.swiftpm in Swift Playground and tap Run. The app already has an entry point.
- **Use a working two-file app.** Make a copy first. Replace everything in ContentView.swift with MathInk-091-ContentView.txt, leave MyApp.swift alone and tap Run. MathInk-091-Copy.md contains the same code in one Swift block. Copy only the code inside the fence. Do not add the combined code to the modular project.

Open Algebra practice and add a blank page. Old answers are saved snapshots. To retry old ink, remove the old answer under Show maths notes, erase the last equals sign and draw it again with two separate horizontal strokes.

## Writing space and controls

New landscape sheets use the available width in drawing points when wider than 900 points. The first ink edit saves the sheet dimensions. Older sheets keep their 900 × 1250 coordinate system and fit the width, even on a wide iPad. The grid and answer paths share the canvas zoom. Pinch to zoom and use two fingers to pan when finger drawing is enabled. Choose **… → Fit page width** to return to the fitted view.

The notebook editor hides the navigation bar. The back arrow returns to the library. Use **… → Focus on paper** to hide the top controls and collapse the dock. The button at the bottom restores them. Pages opens over the canvas on a wide screen. Lab gets its own panel if there is room. Swift Playground can display its own My App or run controls outside MathInk.

The floating control groups, pen tray, page panel and library controls use SwiftUI Liquid Glass with a Swift 6.2 or newer compiler, the iOS 26 SDK or newer and a compatible OS. Older environments use a material fallback. Device appearance, contrast settings and Reduce Transparency affect the rendering. Reduce Motion disables the custom spring and answer drawing animations.

- Use the overlapping page icon to switch or add pages, enable the ruler or change finger drawing. Page options include paper, rename, duplicate, PDF export, auto-solve and delete.
- Tap **Write** to open the pen tray. Choose a tool, width, opacity and colour. The highlighter has its own colour. Apple Pencil double-tap and squeeze honour eraser, previous-tool and disabled settings on supported devices. Other delivered palette actions open the tray.
- Tap **Check** to compare the latest line with your ink. Use the arrows or line menu to move around. Choose a reading or edit the text for a live result. Confirm uncertain text with **Use this reading**. Choose **Insert answer** to write the result. **Save** stores the transcript alone. **More** lets you rescan, copy or load saved text. **All steps** is for a single derivation.
- **Open in Lab** carries the displayed text into a tool. Tap **Lab** from the dock for typed step checks, linear solving, calculations or the interactive quadratic graph. It starts from the last approved scan when available. The graph shows real roots, vertex and tangent for coefficients from −1000 to 1000 with up to three decimal places and a nonzero leading term.

## Automatic answers

Write a problem and finish with two horizontal strokes for =. Pause briefly. The app waits 320 ms before looking for the final pair. Reading time depends on the device and number of parts. A new stroke, manual review, a page switch or leaving the active scene cancels pending insertion. Tap Undo on the receipt to remove the generated answer. The toolbar arrows operate on PencilKit ink.

The app reads pen strokes on the device, excluding marker ink, the grid and generated blue answers. It groups nearby strokes by position, identifies raised runs and fraction bars and checks the relevant parts of a line separately. Vision reads the ink. Builds using Swift 6.4 and the iOS 27 SDK can also request on-device PencilKit recognition when English is available. Checking whether text can be calculated no longer boosts a candidate’s rank.

Look for **Edit** if the app cannot resolve a raised digit, a partial expression or conflicting readings. Check → Recognition details shows the selected line, candidates, detected groups, stroke boxes and scan time. The latest automatic scan is reused while the ink is unchanged. Copy details writes the text to your clipboard only if you tap the button. It can include the function above a derivative. Check the contents before sharing.

Inline answers are separate vector paths drawn in a handwriting style. They do not learn the writer’s handwriting. If placement is unavailable, use Show maths notes. Cards can be copied or removed. Editing or moving source ink does not update saved results. Remove obsolete answers and solve again.

## Maths boundaries

- Single numeric sin, cos and tan calls use degrees. Tangent at 90° is undefined.
- Linear equations use x. Finish the equation or supply a value for x. Use × for multiplication. To solve automatically, add a final equals after the complete equation.
- Put y = … or f(x) = … immediately above dy/dx in the same column. A stacked derivative needs evidence from both parts. Use d/dx(expression) as a typed alternative. Simple isolated numeric fractions can be read. Review complex fractions, roots, matrices and diagrams manually.
- Calculus supports first polynomial derivatives and indefinite polynomial integrals with constant divisors and integer powers from 0 through 12. Expanded degree is capped at 24. There is no general symbolic solver. The checker uses rounded floating-point values and supports up to 50 lines, with 250 characters per expression.

## Storage

The Xcode target retains com.mathink.notebook. The packaged playground retains com.mathink.study02. A separate project can show a different local library. The app saves notebooks-v1.json under Application Support/MathInk after edits. Writes are atomic and drawing saves are debounced. A failed load prevents writes over the original. No startup write to Documents is needed. PDF export is a visual copy. Keep the original app and data for editable notes.

## Verification

See [TESTS.md](TESTS.md) for results, cases and iPad checks. From this directory, use Swift and Python 3.9 or newer.

```sh
swiftc MathInk.swiftpm/Sources/Math/*.swift Tests/main.swift -o /tmp/mathink-tests
/tmp/mathink-tests
swiftc MathInk.swiftpm/Sources/Math/*.swift Tests/RecognitionTests.swift -o /tmp/mathink-recognition
/tmp/mathink-recognition
swiftc MathInk.swiftpm/Sources/Models/Notebook.swift MathInk.swiftpm/Sources/Services/NotebookStore.swift Tests/StorageTests.swift -o /tmp/mathink-storage
/tmp/mathink-storage
python3 package.py
python3 Tests/check_release.py
```

Open MathInk.xcodeproj on a Mac, or use the workflow in .github/workflows/ios.yml. A simulator build checks compilation. Launch and test on a device to check the appearance and handwriting.

```sh
xcodebuild -project MathInk.xcodeproj -scheme MathInk -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```
