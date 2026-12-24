# StemLab

Packages the public StemLab source at
`a30f6f8ff85e5142c6374496efd0624443976ada`, providing the Qt GUI and
`stem-separate` CLI with audio-separator 0.47.0, PySide6 and FFmpeg. Supported
platforms are Apple Silicon macOS and x86_64 Linux. The package does not run
upstream's installer or create a pip environment.

StemLab is exposed through `cacheOnlyPackages`: its `diffq` dependency uses
CC-BY-NC-4.0, so it must not enter the public artifact workflows.

```sh
nix build .#cacheOnlyPackages.x86_64-linux.stemlab
./result/bin/stemlab
./result/bin/stem-separate balanced /path/to/input.wav /path/to/new-output
```

An external Home Manager configuration can import `module.nix`, enable
`programs.stemlab` and provide its package. macOS includes `StemLab.app`; Linux
includes a desktop application entry.

The Python scope uses released ONNX instead of `onnx-weekly` and nixpkgs versions
of beartype, rotary-embedding-torch and samplerate. On Linux separation runs on
the CPU unless the ROCm build below is selected; macOS retains upstream's
automatic Apple MPS selection. Build checks import the backend, including Demucs,
and run offline wrapper and Qt queue tests. Queue tests mock separation and do not
establish model quality, preview behavior or DAW drag-and-drop support. One fixture
is skipped on case-insensitive filesystems because it requires six distinct names.

## AMD GPU

```nix
stemlab.override {
  rocmSupport = true;
  # Optional: take Python and torch from a nixpkgs whose ROCm torch is cached.
  backendPython3 = (import nixpkgs-rocm {
    system = "x86_64-linux";
    config.allowUnfree = true; # diffq
  }).python3;
}
```

This uses nixpkgs' own `torchWithRocm`, so torch and ROCm come from
cache.nixos.org when Hydra has finished that build for the chosen nixpkgs
revision. Hydra does not always finish it, and compiling it takes hours; check with
`nix build --no-link --max-jobs 0 <nixpkgs>#python3Packages.torchWithRocm`. The
build fails if the backend's torch has no ROCm support, and `stemlab.torch` is
exposed for further checks.

Only kernels for `gpuTargets` are kept, by default `["gfx1102"]` (RX 7600 and
7700S). Set it for any other GPU. Building needs the full torch and ROCm, about
17 GiB, in the store; the result does not refer to them, so garbage collection
removes them.

Measured on 2026-12-23 with an RX 7700S (8 GB, gfx1102, no
`HSA_OVERRIDE_GFX_VERSION`), a 90 s stereo file and other programs using the
machine: Balanced took 58 s on the GPU and 123 s on the CPU, with 1.2 GiB of VRAM.
With the same random shifts, the GPU and CPU stems differ by less than -90 dB.
Fast took about as long on the GPU as on the CPU for a 20 s file (21 to 23 s
against 22 s) and used 1.8 GiB.

The wrapper sets `MIOPEN_FIND_MODE=FAST` unless it is already set. With MIOpen's
default mode the same 20 s file took 175 to 265 s.

There is no fallback when VRAM runs out: the job exits with status 1 and
`CUDA out of memory`, and writes no stems. Fast ran out on the 90 s file with
about 3.3 GiB free. Free some VRAM, or start StemLab with
`HIP_VISIBLE_DEVICES=-1` to use the CPU.

## Size

| | Closure | Before |
| --- | --- | --- |
| CPU, x86_64-linux | 3.1 GiB | 5.0 GiB |
| ROCm, x86_64-linux | 5.3 GiB | 19.1 GiB |
| aarch64-darwin | 3.6 GiB | 4.3 GiB |

`torch-runtime.nix` and `pyside-runtime.nix` repackage nixpkgs' finished builds
without what StemLab never uses, so nothing large is compiled:

- **torch:** Triton with its own LLVM, NetworkX, the C++ headers and CMake files, and
  the references to GCC (on macOS, to the SDK). `torch.compile` and building torch
  extensions do not work with this torch. audio-separator only compiles models when
  given `--use_torch_compile`, which StemLab does not do.
- **PySide6:** every module except QtCore, QtGui, QtMultimedia, QtNetwork and
  QtWidgets, and with them Qt WebEngine and Qt 3D.
- **ROCm:** kernels and tuning databases for other GPUs, rocFFT's kernel cache (it has
  nothing for gfx1102), static libraries, and the compiler. MIOpen and rocFFT still
  compile kernels on first use, in-process, so the C and C++ headers stay.

`disallowedReferences` fails the build if any of these come back.

## Models and presets

Models download on first use into
`${XDG_CACHE_HOME:-$HOME/.cache}/808sgn-stem-lab/models`; `STEM_LAB_MODELS` selects
another cache. Weights and generated audio remain outside the Nix store.
`STEM_LAB_VENV` does not select the packaged backend. Use a new output directory
for CLI jobs: the GUI checks occupied destinations, while the CLI retains
upstream's output behavior.

Balanced and Fast are the upstream producer alpha's supported four-stem presets;
other presets remain experimental. Code is MIT, the `diffq` dependency is
CC-BY-NC-4.0, and model weights retain their own terms.
