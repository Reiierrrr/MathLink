# MathLink P18.1 · 0.20.1 (34)

Download the repository using Code → Download ZIP. In Files on iPadOS 17 or later, unzip the download. Open MathInk.swiftpm in Swift Playgrounds and tap Run. Keep a backup of your existing notebooks and P17 project before replacing anything. The bundle identifier is unchanged. This is source and trained weights, not a signed IPA.

Open Math Lab → Pro, choose Factor and tap Use example, then Calculate. The input x^3-4x has factors x, x−2 and x+2. Insert result adds a note. For handwriting, use Check, confirm or correct the transcript, then More → Advanced maths. Compare any Sequence18 draft carefully. It can miss symbols and exponents.

The page menu offers Check Auto digits with Visual17. It starts off. Turning it on can send a questionable reading for review. Always check Auto answers. All inference runs locally. See REPORT.md for limitations and TESTS.md for reproduction.

## Development

See [the test guide](TESTS.md) for reproduction and [the evaluation report](REPORT.md) for handwriting results. The P18.1 patch updates calibration, graph coordinates and Accelerate calls. Native iPad validation is pending. MathWriting-derived assets carry CC BY-NC-SA 4.0 restrictions. See [model credits](ML/README.md).

The GitHub edition stores RowNet and Layout15 in numbered parts inside their .bin folders. Both are loaded automatically. Keep the folders intact.

## P19 GPU training

[Open P19 in Colab](https://colab.research.google.com/github/Reiierrrr/MathLink/blob/main/ML/MathLink_P19.ipynb) · [Notebook source](ML/MathLink_P19.ipynb)

If Colab cannot open this private repo, download the notebook from GitHub and upload it in Colab using File → Upload notebook. The notebook is self-contained. Select a GPU under Runtime → Change runtime type, choose Run all, and authorize your Drive. Resume with the same settings after a disconnect. Outputs go to My Drive / MathLink-P19 / transformer-v1. Keep the best.pt checkpoint, vocab.json and metrics.json. The PyTorch checkpoint still needs conversion and integration before iPad use.

The target is 576 exact transcriptions across the frozen 720 examples. This notebook leaves the shipped P18.1 models unchanged. See the notebook for MathWriting attribution and noncommercial license terms.
