/// Route paths.
abstract final class RouteNames {
  static const String onboarding = '/onboarding';
  // Bottom-bar tabs.
  static const String home = '/home';
  static const String projects = '/projects';
  static const String settings = '/settings';
  // Full-screen flows.
  static const String processing = '/process';
  static const String editor = '/editor'; // /editor/:projectId
  static const String batch = '/batch';
  static const String eraser = '/eraser';

  static String editorFor(String projectId) => '$editor/$projectId';
}
