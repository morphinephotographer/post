# Engine and toolchain decision — 2026-12-02

- Product: local native `post.` 0.1.0, ARM64, deployment target macOS 14.
  Intel and execution on macOS 14 are not verified.
- Installed compiler: Apple Swift 6.4.2, CLT SDK 27.2; host macOS 27.2.1
  (26B131). SDK 26.5 is selected explicitly: SDK 27's SwiftUI `State` macro
  is unavailable in this CLT installation. SwiftPM's native build system is
  selected because swiftbuild did not locate the supplied Testing plugin.
  These are recorded environment workarounds, not application dependencies.
- Baseline codec: unmodified libjpeg-turbo 3.2.1, official source archive,
  SHA-256 `c27ad72a68da151177929aa969ae773a2da5ac2af9ce946079314fdac8cece7f`.
  The archive is vendored. API/config headers are copied without modifications.
  Static libjpeg only; ARM Neon enabled; TurboJPEG/tools/tests disabled.
  JPEG options: baseline sequential, integer ISLOW DCT, optimized Huffman
  tables, all component sampling factors 1×1, fixed JFIF header, sRGB APP2 ICC.
  No date, original EXIF, GPS or input metadata is copied. Q99 is a candidate.
- License review: archive LICENSE.md, README.ijg and SIMD notices inspected.
  IJG license applies to libjpeg, zlib-style notice to SIMD, BSD-3-Clause to
  the build system. No libspng/TurboJPEG/other third-party runtime is linked.
  The app bundles original notices and the required IJG acknowledgement.
- JPEGli: inspected `google/jpegli` at
  `c7d342c25d3587ac0110c915989ad94f414b6c8d` (LICENSE, CMakeLists).
  BSD-3-Clause candidate; source references separate Highway/color-management
  dependencies that still need a complete pinned audit and comparison.
  JPEGli is not included. No JPEGli quality/performance advantage was measured.
  No ig-prep/ZenJPEG source was copied.

## Native pixels

ImageIO decodes the original at native precision. Embedded ICC is parsed and
validated; supported HEIF CICP is mapped to the matching native colour space.
Missing profiles use the explicit saved policy (sRGB with a warning or reject).
CGContext converts source colour meaning to extended linear sRGB in a
32-bit float, premultiplied RGBA bitmap, relative-colorimetric intent.
Orientation is applied exactly once by an explicit integer coordinate map.

The initial Core Image software-renderer spike produced all-zero RGBAf pixels
in the restricted environment despite no error from the void render API.
It was discarded. There is no silent backend fallback in the application.
The chosen Quartz/ColorSync path must pass colour and low-order precision tests.

The C resampler is separable Lanczos3: sinc(x) × sinc(x/3), widened for
minification, normalized weights, clamp-to-edge boundary. Working buffers
remain Float32. Encoded-light research mode applies sRGB transfer before
resampling. Crop uses a saved top-left normalized anchor. Pad fits without
stretching. Premultiplied colour is resampled with alpha, then flattened over
an explicit background; alpha ringing is clipped with consistent colour scale.

Optional output sharpening is Gaussian unsharp on Rec.709 luminance, in the
selected resampling domain. Radius is output-pixel sigma (0.5–2), amount 0–1,
threshold 0–0.1; additive luminance correction is bounded to ±0.03. These
parameters have not been genre-calibrated. Final SDR excursions are clipped,
not perceptually gamut-mapped. Optional seeded triangular dither is ±0.5 code
value immediately before final rounding to RGB8. There are no intermediate
JPEGs in production export. Preview simulation is a separate Q75 encode of a
bounded preview and cannot enter job requests.

## Safety and limits

Initial release candidate limit: 32 million source pixels, 32000 per source
axis; final result ≤32 million pixels, 16384 per axis. Admission estimates
source/working/output allocations and rejects >2.6 GB estimated demand.
These are explicit conservative prototype limits, not a passed 102 MP gate.
Source security access is unsandboxed for this ad-hoc local build; destination
security-scoped bookmarks are persisted. App Store sandbox/notarization is
not implemented or claimed. Runtime has no network code or downloads.

Temporary files use O_EXCL/O_NOFOLLOW on the destination volume, writes are
checked and fsynced; the on-volume temporary is read back and compared with
the already validated encoded bytes; Darwin RENAME_EXCL publishes without replacing a file or
symlink. Unsupported atomic publication fails visibly. Cancellation/error
cleanup removes only the exact UUID temporary owned by that job. Abrupt
process death may leave an owned temporary; crash recovery is not implemented.
A successful publish is retained even if cancellation arrives afterwards.

All UI jobs are serial. Queue holds URLs and snapshots; thumbnail cache is
40 images at 180 px, with at most four thumbnail tasks. Comparison is serialized
and bounded to 1200 px, up to three images, and cancelled stale requests are
ignored. The display is explicitly labelled as preview zoom, not native output
pixel inspection. Full 100/200/400% synchronized output-pixel view and per-item
crop overrides are still open requirements.
