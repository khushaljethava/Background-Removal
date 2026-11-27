/// Interstitial only after a completed save, at most every 3rd save, never
/// for Pro users and never in the user's first session.
bool shouldShowInterstitial({
  required int saveCount,
  required bool isFirstSession,
  required bool isPro,
}) =>
    !isPro && !isFirstSession && saveCount > 0 && saveCount % 3 == 0;
