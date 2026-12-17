/// Blur all artwork (for store screenshots). Compile-time switch: run with
/// `--dart-define=PLEBEIAN_BLUR_ARTWORK=true`; const-folded out of normal builds.
const kBlurArtwork = bool.fromEnvironment('PLEBEIAN_BLUR_ARTWORK');
