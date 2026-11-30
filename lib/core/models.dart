class School {
  final String name;
  final String code;
  final String? logoUrl;
  final String apiBase;
  final String colorHex;
  final String? motto;
  final bool isTrial;
  final String periodName;
  final bool expired;

  const School({
    required this.name,
    required this.code,
    required this.apiBase,
    this.logoUrl,
    this.colorHex = '#4a6bff',
    this.motto,
    this.isTrial = false,
    this.periodName = 'Term',
    this.expired = false,
  });

  School copyWith({
    String? name,
    String? logoUrl,
    String? colorHex,
    String? motto,
    bool? isTrial,
    String? periodName,
  }) =>
      School(
        name: name ?? this.name,
        code: code,
        apiBase: apiBase,
        logoUrl: logoUrl ?? this.logoUrl,
        colorHex: colorHex ?? this.colorHex,
        motto: motto ?? this.motto,
        isTrial: isTrial ?? this.isTrial,
        periodName: periodName ?? this.periodName,
        expired: expired,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'code': code,
        'logo_url': logoUrl,
        'api_base': apiBase,
        'color': colorHex,
        'motto': motto,
        'is_trial': isTrial,
        'period_name': periodName,
        'expired': expired,
      };

  factory School.fromJson(Map<String, dynamic> j) => School(
        name: (j['name'] ?? '').toString(),
        code: (j['code'] ?? '').toString(),
        apiBase: (j['api_base'] ?? '').toString(),
        logoUrl: j['logo_url']?.toString(),
        colorHex: (j['color'] ?? '#4a6bff').toString(),
        motto: j['motto']?.toString(),
        isTrial: j['is_trial'] == true,
        periodName: (j['period_name'] ?? 'Term').toString(),
        expired: j['expired'] == true,
      );
}

class Profile {
  final Map<String, dynamic> raw;
  const Profile(this.raw);

  String get type => (raw['type'] ?? '').toString();
  String get name => (raw['name'] ?? '').toString();
  String? get email => raw['email']?.toString();
  String? get phone => raw['phone']?.toString();
  String? get regNumber => raw['reg_number']?.toString();
  String? get photoUrl => raw['photo_url']?.toString();

  List<String> get roles =>
      ((raw['roles'] as List?) ?? const []).map((e) => e.toString()).toList();
  Set<String> get capabilities =>
      ((raw['capabilities'] as List?) ?? const []).map((e) => e.toString()).toSet();

  Map<String, dynamic> get period =>
      (raw['period'] is Map) ? Map<String, dynamic>.from(raw['period'] as Map) : {};
  String? get session => period['session']?.toString();
  String? get term => period['term']?.toString();

  bool can(String cap) => capabilities.contains(cap);
  bool get isAdmin => roles.contains('admin');

  String get roleLabel {
    if (roles.isEmpty) return type;
    final r = roles.first.replaceAll('_', ' ');
    return r[0].toUpperCase() + r.substring(1);
  }
}

class SetupStep {
  final String key;
  final String label;
  final String hint;
  final bool done;
  final String webPath;
  const SetupStep(this.key, this.label, this.hint, this.done, this.webPath);

  factory SetupStep.fromJson(Map<String, dynamic> j) => SetupStep(
        (j['key'] ?? '').toString(),
        (j['label'] ?? '').toString(),
        (j['hint'] ?? '').toString(),
        j['done'] == true,
        (j['web_path'] ?? '').toString(),
      );
}

class SetupStatus {
  final bool available;
  final bool complete;
  final bool canFix;
  final List<SetupStep> steps;
  const SetupStatus(this.available, this.complete, this.canFix, this.steps);

  factory SetupStatus.fromJson(Map<String, dynamic> j) => SetupStatus(
        j['available'] == true,
        j['complete'] == true,
        j['can_fix'] == true,
        ((j['steps'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => SetupStep.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}
