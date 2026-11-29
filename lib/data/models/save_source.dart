/// What is being saved: shared words, a shared picture, or a save to reopen.
/// What the person shared: a link/text, or a screenshot.
class SaveSource {
  final String? text;
  final String? imagePath;
  final String? imageMime;
  // Reopen a save that already exists (from the Saves list) instead of reading a new one.
  final String? existingId;
  const SaveSource({this.text, this.imagePath, this.imageMime, this.existingId});
}
