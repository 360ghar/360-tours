/// Live progress for one upload queue step.
class UploadProgress {
  const UploadProgress({
    required this.assetId,
    required this.step,
    required this.attempt,
    this.bytesFraction,
    this.framesUploaded,
    this.framesTotal,
  });

  final String assetId;
  final String step;
  final int attempt;
  final double? bytesFraction;
  final int? framesUploaded;
  final int? framesTotal;
}
