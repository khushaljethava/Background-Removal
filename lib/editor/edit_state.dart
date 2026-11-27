import 'dart:convert';
import 'dart:math' as math;

enum BackgroundKind { none, color, gradient, blur, photo }

/// Bottom layer of the composition.
class BackgroundLayer {
  final BackgroundKind kind;
  final int color; // ARGB, used when kind == color
  final int gradientIndex; // into kBackgroundGradients
  final String? photoPath; // copied into the project folder

  const BackgroundLayer({
    this.kind = BackgroundKind.none,
    this.color = 0xFFFFFFFF,
    this.gradientIndex = 0,
    this.photoPath,
  });

  Map<String, dynamic> toJson() => {
        'kind': kind.name,
        'color': color,
        'gradientIndex': gradientIndex,
        'photoPath': photoPath,
      };

  factory BackgroundLayer.fromJson(Map<String, dynamic> j) => BackgroundLayer(
        kind:
            BackgroundKind.values.asNameMap()[j['kind']] ?? BackgroundKind.none,
        color: j['color'] as int? ?? 0xFFFFFFFF,
        gradientIndex: j['gradientIndex'] as int? ?? 0,
        photoPath: j['photoPath'] as String?,
      );
}

/// The cut-out subject and its effects. Offsets are fractions of the canvas.
class SubjectLayer {
  final double scale;
  final double dx, dy;
  final bool shadow;
  final bool outline;
  final int? outlineColor; // null → automatic (see outlineColorFor)

  const SubjectLayer({
    this.scale = 1,
    this.dx = 0,
    this.dy = 0,
    this.shadow = false,
    this.outline = false,
    this.outlineColor,
  });

  SubjectLayer copyWith({
    double? scale,
    double? dx,
    double? dy,
    bool? shadow,
    bool? outline,
    int? outlineColor,
  }) =>
      SubjectLayer(
        scale: scale ?? this.scale,
        dx: dx ?? this.dx,
        dy: dy ?? this.dy,
        shadow: shadow ?? this.shadow,
        outline: outline ?? this.outline,
        outlineColor: outlineColor ?? this.outlineColor,
      );

  Map<String, dynamic> toJson() => {
        'scale': scale,
        'dx': dx,
        'dy': dy,
        'shadow': shadow,
        'outline': outline,
        'outlineColor': outlineColor,
      };

  factory SubjectLayer.fromJson(Map<String, dynamic> j) => SubjectLayer(
        scale: (j['scale'] as num?)?.toDouble() ?? 1,
        dx: (j['dx'] as num?)?.toDouble() ?? 0,
        dy: (j['dy'] as num?)?.toDouble() ?? 0,
        shadow: j['shadow'] as bool? ?? false,
        outline: j['outline'] as bool? ?? false,
        outlineColor: j['outlineColor'] as int?,
      );
}

/// Everything the editor can change. Plain data: saved as JSON with the
/// project and snapshotted for undo (no image bytes inside).
class EditState {
  final String cutoutPath;
  final BackgroundLayer background;
  final SubjectLayer subject;

  /// Reserved for text/sticker layers (v2.2); round-tripped untouched.
  final List<Map<String, dynamic>> extraLayers;

  const EditState({
    required this.cutoutPath,
    this.background = const BackgroundLayer(),
    this.subject = const SubjectLayer(),
    this.extraLayers = const [],
  });

  bool get isTransformed =>
      subject.scale != 1 || subject.dx != 0 || subject.dy != 0;

  EditState copyWith({
    String? cutoutPath,
    BackgroundLayer? background,
    SubjectLayer? subject,
    List<Map<String, dynamic>>? extraLayers,
  }) =>
      EditState(
        cutoutPath: cutoutPath ?? this.cutoutPath,
        background: background ?? this.background,
        subject: subject ?? this.subject,
        extraLayers: extraLayers ?? this.extraLayers,
      );

  Map<String, dynamic> toJson() => {
        'cutoutPath': cutoutPath,
        'background': background.toJson(),
        'subject': subject.toJson(),
        'extraLayers': extraLayers,
      };

  factory EditState.fromJson(Map<String, dynamic> j) => EditState(
        cutoutPath: j['cutoutPath'] as String,
        background: BackgroundLayer.fromJson(
            (j['background'] as Map? ?? const {}).cast<String, dynamic>()),
        subject: SubjectLayer.fromJson(
            (j['subject'] as Map? ?? const {}).cast<String, dynamic>()),
        extraLayers: [
          for (final e in j['extraLayers'] as List? ?? const [])
            (e as Map).cast<String, dynamic>()
        ],
      );

  // ponytail: equality via canonical JSON; fine for a handful of fields.
  String get _key => jsonEncode(toJson());

  @override
  bool operator ==(Object other) => other is EditState && other._key == _key;

  @override
  int get hashCode => _key.hashCode;
}

/// Outline colour: the user's choice, else dark on light colour backgrounds,
/// else white.
int outlineColorFor(EditState s) {
  final explicit = s.subject.outlineColor;
  if (explicit != null) return explicit;
  final bg = s.background;
  if (bg.kind == BackgroundKind.color && _luminance(bg.color) > 0.6) {
    return 0xFF222222;
  }
  return 0xFFFFFFFF;
}

double _luminance(int argb) {
  double ch(int shift) {
    final c = ((argb >> shift) & 0xFF) / 255;
    return c <= 0.03928
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * ch(16) + 0.7152 * ch(8) + 0.0722 * ch(0);
}

/// Undo history of [EditState] snapshots.
class EditHistory {
  EditHistory(EditState initial) : _current = initial;

  static const maxSteps = 30;

  final List<EditState> _past = [];
  EditState _current;

  EditState get current => _current;
  bool get canUndo => _past.isNotEmpty;

  /// Records [next] as a new step; no-op when nothing changed.
  void push(EditState next) {
    if (next == _current) return;
    _past.add(_current);
    if (_past.length > maxSteps) _past.removeAt(0);
    _current = next;
  }

  /// Live update (e.g. mid-gesture) that is not an undo step.
  void replaceCurrent(EditState next) => _current = next;

  void undo() {
    if (_past.isNotEmpty) _current = _past.removeLast();
  }
}
