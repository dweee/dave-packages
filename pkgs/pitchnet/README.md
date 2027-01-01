# PitchNet for a few AMD GPUs

`cacheOnlyPackages.x86_64-linux.pitchnet-rocm` is PitchNet's own recipe with ROCm
kernels for every GPU. `pitchnet-rocm-gfx1102-gfx1103` is the same finished program
with the ROCm runtime cut down to two: gfx1102 (RX 7600, 7700S) and gfx1103 (Radeon
780M). For other GPUs:

```nix
pitchnet-rocm-gfx1102-gfx1103.override { gpuTargets = [ "gfx1100" ]; }
```

or, with the NixOS or Home Manager module:

```nix
programs.pitchnet = {
  enable = true;
  rocmSupport = true;
  gpuTargets = [ "gfx1102" "gfx1103" ];
};
```

The names are in `gfx_target_version` under `/sys/class/kfd/kfd/topology/nodes`
(110002 is gfx1102). The build fails for a GPU that ROCm has no kernels for.

`rocm-scoped.nix` and `rocm-runtime.nix` repackage the finished PitchNet, ONNX Runtime,
MIGraphX and ROCm builds, so nothing large is compiled. Building needs the full ROCm in
the store; the result does not refer to it, which `disallowedReferences` checks.

## Size

| | Closure |
| --- | --- |
| `pitchnet-rocm` | 8.3 GiB |
| `pitchnet-rocm-gfx1102-gfx1103` | 2.0 GiB |

Left out:

- **MIOpen:** the precompiled kernels (2.3 GiB) and tuning databases (0.8 GiB) of other
  GPUs. There are none for gfx1102 and gfx1103.
- **hipBLASLt and rocBLAS:** the kernels of other GPUs (1.7 and 0.7 GiB). hipBLASLt has
  none for gfx1102 and gfx1103; rocBLAS has.
- **The ROCm compiler,** with Python, LLD and rocRAND, and ONNX Runtime's OpenVINO
  provider. Kernels are still compiled at run time, in-process.

Two things stay although nothing lists them as needed. MIOpen opens the gfx908 tuning
model on gfx1102, so all `*.model` files are kept. hiprtc opens `libamdhip64.so` by
that name; without it MIOpen cannot compile its kernels.

What is left is mostly `libMIOpen.so` (0.9 GiB), whose embedded code for other GPUs
cannot be taken out without building it again.

## Checked on real GPUs

On 2027-01-01, with an RX 7700S (gfx1102) and a Radeon 780M (gfx1103), the vocoder
(`pc_nsf_hifigan.onnx`, 128 frames) ran through the MIGraphX provider of both packages.
Its output differs from the CPU provider's by at most 4.2e-6. Without a visible GPU both
use the CPU.

| | First run | Later runs |
| --- | --- | --- |
| RX 7700S, every GPU | 152 s | 19 to 40 ms |
| RX 7700S, two GPUs | 155 s | 19 to 47 ms |
| 780M, every GPU | 293 s | 116 ms |
| 780M, two GPUs | 260 s | 123 ms |
| CPU | | 210 to 250 ms |

The machine was busy, so the times are rough. The first run in every process compiles
the model, again for each length. With two GPUs, 512 frames and FP16 also ran on the
RX 7700S.
MIGraphX 7.2.4 cannot run the GAME encoder, segmenter and estimator with either package,
and leaves the fourth GAME model to the CPU.

**PitchNet 1.1.0 itself does not get this far.** It passes its options in
`OrtMIGraphXProviderOptions`, which ONNX Runtime 1.32 turns into a model cache directory
named `""`, and the first run fails because that does not exist. The check above used
`AppendExecutionProvider("MIGraphX", {...})`, which avoids it, and PitchNet has to do the
same. Do not set `ORT_MIGRAPHX_MODEL_CACHE_PATH` instead: the name of the cache file
leaves out the length of the input, so a later session can load a program for another
length and return the wrong amount of audio without an error.
