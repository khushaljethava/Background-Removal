import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

/// Images shared into the app ("Share → this app"). Queued here at startup
/// and opened by the shell once onboarding is done, so none get lost.
class IncomingShare {
  IncomingShare._();
  static final IncomingShare instance = IncomingShare._();

  final ValueNotifier<List<File>> pending = ValueNotifier(const []);
  StreamSubscription<List<SharedMediaFile>>? _sub;

  /// Android only; iOS would need a Share Extension target.
  void start() {
    if (kIsWeb || !Platform.isAndroid || _sub != null) return;
    final intent = ReceiveSharingIntent.instance;
    intent.getInitialMedia().then((files) {
      _add(files);
      intent.reset();
    }, onError: (Object e) => debugPrint('Share intent failed: $e'));
    _sub = intent.getMediaStream().listen(_add,
        onError: (Object e) => debugPrint('Share stream failed: $e'));
  }

  void _add(List<SharedMediaFile> shared) {
    final files = [
      for (final f in shared)
        if (f.type == SharedMediaType.image) File(f.path)
    ];
    if (files.isNotEmpty) pending.value = [...pending.value, ...files];
  }

  /// Returns and clears the queue.
  List<File> take() {
    final files = pending.value;
    pending.value = const [];
    return files;
  }
}
