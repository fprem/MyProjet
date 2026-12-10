class Profile {
  const Profile({required this.id, required this.name});

  final String id;
  final String name;

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

  factory Profile.fromJson(Map<String, dynamic> json) =>
      Profile(id: json['id'] as String, name: json['name'] as String);
}

class Medicine {
  const Medicine({
    required this.id,
    required this.profileId,
    required this.name,
    this.quantity,
    this.unit = '',
    this.strength = '',
    this.hasPhoto = false,
    this.archived = false,
    this.tags = const [],
    this.perDose = 1,
    this.openedOn,
    this.spareBoxes = 0,
  });

  final String id;
  final String profileId;
  final String name;

  /// How many are in the box. Null when unknown: only the name is required.
  final int? quantity;

  /// What the quantity counts, as printed on the box ("compresse", "ml").
  /// Empty when unknown.
  final String unit;

  /// How much drug is in each dose, as printed ("0,5 mg"). Empty when
  /// unknown. The same medicine often comes in several strengths.
  final String strength;

  /// Whether the person kept a photo of the box (stored encrypted, apart
  /// from the archive).
  final bool hasPhoto;

  /// True once the person stopped taking it. Archived medicines are kept,
  /// apart from the current list.
  final bool archived;

  /// When it is taken (the fixed tags in `MedicineTags`) and the
  /// person's own tags, as typed. Empty when it has none.
  final List<String> tags;

  /// How many are taken each time (0.5 for half a tablet).
  final double perDose;

  /// The day the open box was started, or null when not known. Only the
  /// date counts.
  final DateTime? openedOn;

  /// Unopened boxes at home, besides the open one.
  final int spareBoxes;

  /// The count restarted from a box opened on [today], using up a spare.
  Medicine withNewBox(DateTime today) => copyWith(
    openedOn: DateTime(today.year, today.month, today.day),
    spareBoxes: spareBoxes > 0 ? spareBoxes - 1 : 0,
  );

  /// "20 compresse", just "20" when the unit is unknown, or empty when the
  /// quantity is unknown.
  String get quantityLabel {
    if (quantity == null) return '';
    return unit.isEmpty ? '$quantity' : '$quantity $unit';
  }

  /// The same medicine under another id (for imports).
  Medicine withId(String newId) => Medicine(
    id: newId,
    profileId: profileId,
    name: name,
    quantity: quantity,
    unit: unit,
    strength: strength,
    hasPhoto: hasPhoto,
    archived: archived,
    tags: tags,
    perDose: perDose,
    openedOn: openedOn,
    spareBoxes: spareBoxes,
  );

  static const _keep = Object();

  /// Pass `quantity: null` or `openedOn: null` to clear them.
  Medicine copyWith({
    String? name,
    Object? quantity = _keep,
    String? unit,
    String? strength,
    bool? hasPhoto,
    bool? archived,
    List<String>? tags,
    double? perDose,
    Object? openedOn = _keep,
    int? spareBoxes,
  }) => Medicine(
    id: id,
    profileId: profileId,
    name: name ?? this.name,
    quantity: identical(quantity, _keep) ? this.quantity : quantity as int?,
    unit: unit ?? this.unit,
    strength: strength ?? this.strength,
    hasPhoto: hasPhoto ?? this.hasPhoto,
    archived: archived ?? this.archived,
    tags: tags ?? this.tags,
    perDose: perDose ?? this.perDose,
    openedOn: identical(openedOn, _keep) ? this.openedOn : openedOn as DateTime?,
    spareBoxes: spareBoxes ?? this.spareBoxes,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'profileId': profileId,
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'strength': strength,
    'hasPhoto': hasPhoto,
    'archived': archived,
    'tags': tags,
    'perDose': perDose,
    if (openedOn case final d?) 'openedOn': _date(d),
    'spareBoxes': spareBoxes,
  };

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? _parseDate(Object? value) {
    if (value is! String) return null;
    final d = DateTime.tryParse(value);
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }

  factory Medicine.fromJson(Map<String, dynamic> json) => Medicine(
    id: json['id'] as String,
    profileId: json['profileId'] as String,
    name: json['name'] as String,
    quantity: json['quantity'] as int?,
    unit: json['unit'] as String? ?? '',
    strength: json['strength'] as String? ?? '',
    hasPhoto: json['hasPhoto'] as bool? ?? false,
    archived: json['archived'] as bool? ?? false,
    tags: (json['tags'] as List?)?.cast<String>() ?? const [],
    perDose: (json['perDose'] as num?)?.toDouble() ?? 1,
    openedOn: _parseDate(json['openedOn']),
    spareBoxes: json['spareBoxes'] as int? ?? 0,
  );
}
