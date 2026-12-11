# Cascadable 3x3 image filter pipeline

[![ci](https://github.com/omar1405/image-filter-pipeline/actions/workflows/ci.yml/badge.svg)](https://github.com/omar1405/image-filter-pipeline/actions/workflows/ci.yml) ![Verilog-2005](https://img.shields.io/badge/Verilog-2005-blue) ![License: MIT](https://img.shields.io/badge/license-MIT-green)

A parameterized chain of streaming 3x3 image filters in Verilog: median, Gaussian and Sobel stages in any order and number, chosen at synthesis time.

![Output after each stage of median, Gaussian and Sobel](docs/img/demo_pipeline_median_gaussian_sobel.png)

*The default chain on the noisy test card: the median stage removes the salt-and-pepper noise, the Gaussian stage smooths, and the Sobel stage finds the edges. Every panel is RTL output that matches the Python model bit for bit.*

## Features

- Any chain of median, Gaussian and Sobel stages, chosen by one parameter.
- One pixel per clock, any image size from 4 x 2 up, set by parameters.
- Three border modes: zero, replicate, and reflect-101.
- Frame signals in and out (`sof`, `eof`), and input gaps of any length.
- Plain Verilog-2005 with no vendor primitives. Tested with Icarus Verilog and lint-clean under Verilator `-Wall`.
- Self-checking regression against a Python model: 62 configurations.
- Post-route results on AMD UltraScale+ and Altera Agilex 3, and ASAP7 synthesis results.

## How it works

![Block diagram](docs/img/architecture.png)

Every filter takes a pixel stream and returns a pixel stream of the same size,
so stages connect output to input with no glue logic. `filter_pipeline` builds the
chain with a `generate` loop. `STAGES` holds a 2-bit code per stage, stage 0 in
the lowest bits:

| Code | Stage |
|---|---|
| 0 | wire (no filter) |
| 1 | [median3x3](https://github.com/omar1405/median-filter-3x3) |
| 2 | [gaussian3x3](https://github.com/omar1405/gaussian-filter-3x3) |
| 3 | [sobel3x3](https://github.com/omar1405/sobel-filter-3x3) |

The default, `NSTAGES = 3` and `STAGES = 6'b11_10_01`, is median, then Gaussian,
then Sobel: the denoise, smooth and detect chain from my 2023 thesis. Repeats are
allowed, for example two Gaussian stages for a wider blur.

## Interface

### Parameters

| Parameter | Default | Description |
|---|---|---|
| `DW` | 8 | Pixel width in bits. |
| `IMG_W` | 256 | Image width in pixels, 4 or more. |
| `IMG_H` | 256 | Image height in pixels, 2 or more. |
| `PAD` | 1 | Border mode: 0 zero, 1 replicate, 2 reflect-101 (see [image-line-buffer](https://github.com/omar1405/image-line-buffer)). |
| `NSTAGES` | 3 | Number of stages. |
| `STAGES` | `6'b11_10_01` | 2 bits per stage, stage 0 in the low bits. |
| `THRESH` | 0 | Threshold for every Sobel stage (0 outputs the magnitude). |

### Ports

| Port | Direction | Width | Description |
|---|---|---|---|
| `clk` | in | 1 | Clock. |
| `rst_n` | in | 1 | Asynchronous reset, active low. |
| `s_valid` | in | 1 | Input pixel is valid. Gaps of any length are allowed. |
| `s_sof` | in | 1 | With `s_valid`: this is the first pixel of a frame. |
| `s_data` | in | `DW` | Pixel, in raster order (left to right, top to bottom). |
| `m_valid` | out | 1 | Output is valid. |
| `m_sof` | out | 1 | First output of the frame, pixel (0, 0). |
| `m_eof` | out | 1 | Last output of the frame. |
| `m_data` | out | `DW` | Output of the last stage. |

### Timing

- **Throughput:** one pixel per clock cycle.
- **Latency:** the stage latencies add up. Each stage takes `IMG_W + 2` cycles
  plus its core latency: 9 for median, 3 for Gaussian, 3 for Sobel, 0 for a wire.
- **Frame gap:** leave at least `IMG_W + 1` idle input cycles between frames, so
  each stage can flush its last row.
- **No back-pressure:** there is no ready signal. The next block must take one
  output per cycle whenever `m_valid` is high.

### Example

```verilog
filter_pipeline #(.DW(8), .IMG_W(640), .IMG_H(480), .PAD(1),
    .NSTAGES(3), .STAGES(6'b11_10_01)) u_filter_pipeline (
    .clk(clk), .rst_n(rst_n),
    .s_valid(pix_valid), .s_sof(pix_sof), .s_data(pix_in),
    .m_valid(out_valid), .m_sof(out_sof), .m_eof(out_eof), .m_data(pix_out)
);
```

## Results

Post-route FPGA and post-synthesis ASIC results for the configurations in
[`ppa/configs.txt`](ppa/configs.txt), produced by the scripts in [`ppa/`](ppa/)
on the CMC Microsystems VCAD cloud. Each row is the full median, Gaussian and Sobel chain for the given image width.

![PPA summary](docs/img/ppa.png)

<!-- PPA-TABLE:BEGIN -->
| Config | Parameters | Vivado LUT | Vivado FF | Vivado Fmax (MHz) | Agilex 3 ALM | Agilex 3 FF | Agilex 3 Fmax (MHz) | ASAP7 area (µm²) | ASAP7 Fmax (MHz) | ASAP7 power (µW) |
|---|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|
| `mgs_w256` | DW=8, IMG_W=256, IMG_H=256, PAD=1, NSTAGES=3, STAGES=6'b111001 | 923 (215 as RAM) | 1,029 | 379 | 653, 3 M20K | 1,429 | 252 | 7,232.8 | 2,941 | 54,198.2 |
| `mgs_w640` | DW=8, IMG_W=640, IMG_H=480, PAD=1, NSTAGES=3, STAGES=6'b111001 | 771 (23 as RAM), 3 BRAM | 1,002 | 369 | 705, 3 M20K | 1,442 | 252 | 18,169.1 | 2,850 | 129,482.3 |
| `mgs_w1920` | DW=8, IMG_W=1920, IMG_H=1080, PAD=1, NSTAGES=3, STAGES=6'b111001 | 805 (23 as RAM), 3 BRAM | 1,020 | 370 | 733, 6 M20K | 1,485 | 238 | 50,462.6 | 2,505 | 380,328.9 |

- **Vivado**: Vivado 2025.2, part `xczu7ev-ffvc1156-2-e`, out-of-context, placed and routed. Fmax = 1 / (clock period − WNS), capped by the clock pulse-width limit.
- **Agilex 3**: Quartus Pro 26.1.0 Build 110, part `A3CU135BB23CE6S`, all ports except the clock as virtual pins, restricted Fmax from the timing analyzer.
- **ASAP7**: Design Compiler `compile_ultra`, ASAP7 7.5T RVT TT 0.7V 25C predictive 7 nm library. Synthesis only (no placement or wires), so the Fmax is optimistic. Power uses the tool's default switching activity, so treat it as a relative figure.
- n/a means the run is missing or failed. Raw reports stay on the VM; the CSV files are in [`ppa/results/`](ppa/results/).
<!-- PPA-TABLE:END -->

## Verification

`scripts/run_tests.py` compiles each configuration with Icarus Verilog and
streams random frames through it. The input has random gaps (25 % of cycles by
default, plus one run with no gaps and one with 40 %). The testbench writes every
output, and the script compares each value and the `sof`/`eof` flags with the
Python model in [`scripts/img_model.py`](scripts/img_model.py).

The regression covers image sizes from 4 x 2 to 64 x 48, all three border modes,
and 8-bit and 10-bit pixels, with four different chains (including a pass-through stage and a thresholded Sobel): **62 configurations, all passing**. CI
runs it on every push, together with a Verilator `-Wall` lint that has no
warnings.

```bash
make test                                    # full regression
python scripts/run_tests.py filter_pipeline --quick   # short subset
```

## Getting started

You need Python 3.10 or later with `numpy`, `pillow` and `matplotlib`,
[Icarus Verilog](https://github.com/steveicarus/iverilog) 12, and
[Verilator](https://www.veripool.org/verilator/) 5 for the lint. The
[OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) has all three tools.

```bash
git clone https://github.com/omar1405/image-filter-pipeline.git
cd image-filter-pipeline
pip install numpy pillow matplotlib
make lint test
```

On Windows, run the scripts directly, for example
`python scripts/run_tests.py filter_pipeline`.

Run the RTL on the synthetic test card and save the picture in `docs/img/`:

```bash
python scripts/demo.py filter_pipeline --stages 1,2,3
```

## Repository layout

```
rtl/        synthesizable Verilog-2005
tb/         self-checking testbench (reads and writes hex files)
scripts/    Python model, regression, demo, PPA report
ppa/        Vivado, Quartus and Design Compiler scripts, parsed results
docs/img/   diagrams and pictures used in this README
```

## Related repositories

| Repository | Role |
|---|---|
| [image-line-buffer](https://github.com/omar1405/image-line-buffer) | 3x3 window generator with border padding (the shared front end) |
| [median-filter-3x3](https://github.com/omar1405/median-filter-3x3) | salt-and-pepper noise removal |
| [gaussian-filter-3x3](https://github.com/omar1405/gaussian-filter-3x3) | smoothing with a configurable symmetric kernel |
| [sobel-filter-3x3](https://github.com/omar1405/sobel-filter-3x3) | gradient magnitude or binary edge map |
| **image-filter-pipeline** (this repo) | any chain of the three filters |
| [stochastic-sobel-edge-detection](https://github.com/omar1405/stochastic-sobel-edge-detection) | my BEng thesis: binary vs stochastic-computing edge detection |

## History

The first version was part of my BEng final-year project at Universiti Teknologi
Malaysia (UTM) in 2023, which compared binary and stochastic-computing image
filters. The thesis code is kept as it was in
[stochastic-sobel-edge-detection](https://github.com/omar1405/stochastic-sobel-edge-detection).

In 2026 I rewrote it as a standalone block with the same streaming interface as its
siblings, so the filters can be used alone or cascaded. In the thesis the three filters were wired into one fixed top level. Here the chain is a parameter. See
[CHANGELOG.md](CHANGELOG.md).

## License

MIT. See [LICENSE](LICENSE).

---

Omar Elsayed · [omarelsayed1.com](https://omarelsayed1.com)
