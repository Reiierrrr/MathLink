# Layout15 model card and reproducibility

The new model and derived fixture use [Google LLC MathWriting 2024](https://github.com/google-research/google-research/tree/master/mathwriting), Philippe Gervais, Anastasiia Fadeeva and Andrii Maksai. Adaptations include feature extraction, presence tagging and trained weights, distributed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). [PenDigits](https://doi.org/10.24432/C5MG6K) by E. Alpaydin and F. Alimoglu, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), supplied the legacy digit replays and writer adaptation experiment. See ML/README.md for legacy assets. No other dataset or private notebook entered training.

Use Python 3.12, NumPy 2.3.5, SciPy and scikit-learn. Place the [full MathWriting archive](https://storage.googleapis.com/mathwriting_data/mathwriting-2024.tgz) in ../data/full.gz and the [UCI archive](https://archive.ics.uci.edu/static/public/81/pen+based+recognition+of+handwritten+digits.zip) in ../data/pen.zip. Use a separate project copy for training because train_layout15.py replaces the layout resource, fixture, manifest and metrics. No downloads are needed on the iPad.

~~~bash
export OPENBLAS_NUM_THREADS=3 OMP_NUM_THREADS=3
python3 ML/replay_p6.py ../data
python3 ML/replay7.py ../data
python3 ML/extra14.py ../data
python3 ML/personal15.py ../data
python3 ML/unseen15.py ../data
python3 ML/layout15.py ../data
python3 ML/train_layout15.py ../data
bash Tests/run.sh ../data
~~~

The first five commands regenerate the evaluation files. The last two Python commands prepare and train the new model. Hardware and BLAS implementations may affect floating-point results. Archive SHA-256 values are checked in layout15.py and replay7.py. The MathWriting input digest is f1977f120b0efa8abf715ac544b0596b213b099133da99b5e64f946730929269. layout15_manifest.json lists the exact record IDs by split.

We retained the first eligible human records with 2–64 strokes, removed known symbol parents and duplicates by normalized prompt and enforced disjoint prompt hashes across train, valid and test. Writer independence could not be established. Features are two 32×32 grids for sampled locations and latest normalized pen order plus endpoints and bounding boxes for the first 32 strokes. Widths are 2,304 → 2,048 → 256 → 8, with ReLU hidden layers and independent logistic outputs. There are 5,247,240 Float32 parameters in 20,988,960 bytes. Each layer stores output-major weights then biases. Swift uses Accelerate on Apple and a scalar fallback on Linux. The iPad path has no Python dependency.

Training used 32,000 rows, stochastic input masking, 512-row batches, momentum and 16 epochs. Epoch 6 minimized validation log loss on 2,500 rows. Validation temperature 1.107655 was folded into the last layer. On 2,500 test rows all eight labels were correct together on 517, versus 95 for always absent. Test binary log loss was 0.35970. See layout15_metrics.json for per-label counts. Rare labels are weak. The target is presence anywhere in normalized LaTeX, including literal opening parentheses. This model cannot identify positions, encode a complete expression tree or independently transcribe a row. Its review-only heuristic favors proposed text with matching high-scoring marks. That ranking heuristic has no measured reliability improvement. The one parity fixture comes from the training split and checks implementation agreement only.

The official MathWriting test subset in unseen15.py filters for digits, simple symbols and baseline or raised digits. These rows were also used in a P9 test. Neither that historical cohort nor the controlled arithmetic sets demonstrate prospective accuracy. Personalization separately uses the first five PenDigits samples per digit for each of 14 test writers and evaluates the remaining 2,798. The prototype stores 192-dimensional unit-length Glyph7 hidden features with normalized trajectories. Model weights do not change. Samples from one writer never enter another writer's local store. The experiment compares suggestion-first ranking with the isolated Glyph7 baseline. Do not treat this as an end-to-end answer score.
