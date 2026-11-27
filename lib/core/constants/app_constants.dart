/// App-wide constants that don't belong to the theme.
abstract final class AppConstants {
  /// Longest side of the output; the photo's own size below this.
  static const int maxOutputDimension = 4096;

  /// Mask feather radius in pixels at the model's 1024 input.
  static const int edgeFeatherRadius = 2;
}
