#!/bin/bash
set -eu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ln -sf "$PWD/MathInk.swiftpm/Sources/Resources/RowNet.bin" "$work/RowNet.bin"
for resource in Sequence18 Sequence17 Visual17 Layout15; do ln -s "$PWD/MathInk.swiftpm/Sources/Resources/$resource.bin" "$work/$resource.bin"; done
swiftc -frontend -parse MathInk.swiftpm/Sources/*/*.swift
swiftc -O -whole-module-optimization -enable-testing -module-name MathCore -emit-library -static -emit-module -emit-module-path "$work/MathCore.swiftmodule" MathInk.swiftpm/Sources/Math/*.swift -o "$work/libMathCore.a"
for name in main GraphTests Engine15 Adapt15 Pro15Tests RecognitionTests HandwritingTests ModelTests Glyph7Tests Equation8Tests Equation12Tests DraftTests Consensus13Tests CompactBench AutoReplay; do
  test -f "Tests/$name.swift" || continue
  (echo '@testable import MathCore'; cat "Tests/$name.swift") > "$work/$name.swift"
  flags=()
  if [ "$name" != main ]; then flags+=(-parse-as-library); fi
  swiftc -O "${flags[@]}" -I "$work" -L "$work" -lMathCore "$work/$name.swift" -o "$work/$name"
  echo "Running $name"
  if [ "$name" = AutoReplay ]; then
    if [ -n "${1:-}" ]; then
      EXPORT14=1 "$work/$name" "$1/p6_replay.json" "$1/stress7.json" >"$work/answers"
      python3 Tests/check_values14.py "$work/answers"
      grep TOTAL "$work/answers"
      "$work/$name" "$1/extra14.json"
      echo 'Visual verifier enabled'
      VERIFY17=1 EXPORT14=1 "$work/$name" "$1/p6_replay.json" "$1/stress7.json" >"$work/checked"
      python3 Tests/check_values14.py "$work/checked"
      grep TOTAL "$work/checked"
      VERIFY17=1 "$work/$name" "$1/extra14.json"
    fi
  elif [ "$name" = Adapt15 ] && [ -n "${1:-}" ]; then "$work/$name" "$1/writers.json"
  else "$work/$name"; fi
done
swiftc MathInk.swiftpm/Sources/Models/Notebook.swift MathInk.swiftpm/Sources/Services/NotebookStore.swift Tests/StorageTests.swift -o "$work/storage"
"$work/storage"
swiftc MathInk.swiftpm/Sources/Models/Gesture15.swift Tests/GestureTests.swift -o "$work/gestures"
"$work/gestures"

for pair in MathExport15:ExportTests Worked15:WorkedTests; do
  file=${pair%:*}
  testname=${pair#*:}
  (echo '@testable import MathCore'; cat "MathInk.swiftpm/Sources/Models/$file.swift") > "$work/$file.swift"
  swiftc -I "$work" -L "$work" -lMathCore "$work/$file.swift" "Tests/$testname.swift" -o "$work/$testname"
  "$work/$testname"
done
if [ -n "${1:-}" ] && [ -e "$1/unseen.json" ]; then
  (echo '@testable import MathCore'; cat Tests/ExpressionReplay.swift) > "$work/real.swift"
  swiftc -O -parse-as-library -I "$work" -L "$work" -lMathCore "$work/real.swift" -o "$work/real"
  "$work/real" "$1/unseen.json"
fi
(echo '@testable import MathCore'; cat MathInk.swiftpm/Sources/Models/PlotBridge16.swift) > "$work/bridge.swift"
(echo "@testable import MathCore"; cat Tests/LinkTests.swift) >"$work/LinkTests.swift"
swiftc -I "$work" -L "$work" -lMathCore MathInk.swiftpm/Sources/Models/Notebook.swift "$work/bridge.swift" "$work/LinkTests.swift" -o "$work/links"
"$work/links"

for file in Calculus17 Engine17; do
  (echo '@testable import MathCore'; cat MathInk.swiftpm/Sources/Models/$file.swift) >"$work/$file.swift"
done
(echo '@testable import MathCore'; cat Tests/EngineTests17.swift) >"$work/EngineTests17.swift"
swiftc -I "$work" -L "$work" -lMathCore "$work/Calculus17.swift" "$work/Engine17.swift" "$work/EngineTests17.swift" -o "$work/advanced"
"$work/advanced"
for name in VisualTests17 SequenceTests17 SequenceTests18; do
  (echo '@testable import MathCore'; cat Tests/$name.swift) >"$work/$name.swift"
  swiftc -parse-as-library -O -I "$work" -L "$work" -lMathCore "$work/$name.swift" -o "$work/$name"
done
if [ -n "${1:-}" ]; then
  "$work/VisualTests17" "$1/writers.json"
  "$work/SequenceTests17" "$1/test17.json" "$1/unseen.json"
  "$work/SequenceTests18" "$1/test17.json" "$1/unseen.json"
else
  "$work/SequenceTests17"
  "$work/SequenceTests18"
fi
