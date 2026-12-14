import 'dart:convert';

import '../data/reader_cast.dart';

/// Cài đặt "Chế độ giọng nhân vật": Phần 1 (Nam/Nữ) và Phần 2 (7 nhân vật).
class ReaderCast {
  const ReaderCast({
    this.enabled = false,
    this.genderVoicesOn = true,
    this.characterVoicesOn = true,
    this.vieneuMale = 'Thiện Minh',
    this.vieneuFemale = 'Trúc Ly',
    this.systemMale = 'Nam 1',
    this.systemFemale = 'Nữ 1',
    this.characters = const [],
  });

  final bool enabled;
  final bool genderVoicesOn;
  final bool characterVoicesOn;
  final String vieneuMale;
  final String vieneuFemale;
  final String systemMale;
  final String systemFemale;
  final List<CastCharacter> characters;

  ReaderCast copyWith({
    bool? enabled,
    bool? genderVoicesOn,
    bool? characterVoicesOn,
    String? vieneuMale,
    String? vieneuFemale,
    String? systemMale,
    String? systemFemale,
    List<CastCharacter>? characters,
  }) =>
      ReaderCast(
        enabled: enabled ?? this.enabled,
        genderVoicesOn: genderVoicesOn ?? this.genderVoicesOn,
        characterVoicesOn: characterVoicesOn ?? this.characterVoicesOn,
        vieneuMale: vieneuMale ?? this.vieneuMale,
        vieneuFemale: vieneuFemale ?? this.vieneuFemale,
        systemMale: systemMale ?? this.systemMale,
        systemFemale: systemFemale ?? this.systemFemale,
        characters: characters ?? this.characters,
      );

  Map<String, Object?> globalJson() => {
        'enabled': enabled,
        'gender': genderVoicesOn,
        'character': characterVoicesOn,
        'vm': vieneuMale,
        'vf': vieneuFemale,
        'sm': systemMale,
        'sf': systemFemale,
      };

  static ReaderCast fromPrefs(String? global, String? book) {
    final j = global == null
        ? const <String, dynamic>{}
        : jsonDecode(global) as Map<String, dynamic>;
    const d = ReaderCast();
    return ReaderCast(
      enabled: j['enabled'] as bool? ?? false,
      genderVoicesOn: j['gender'] as bool? ?? true,
      characterVoicesOn: j['character'] as bool? ?? true,
      vieneuMale: j['vm'] as String? ?? d.vieneuMale,
      vieneuFemale: j['vf'] as String? ?? d.vieneuFemale,
      systemMale: j['sm'] as String? ?? d.systemMale,
      systemFemale: j['sf'] as String? ?? d.systemFemale,
      characters: book == null
          ? const []
          : [
              for (final c in jsonDecode(book) as List<dynamic>)
                CastCharacter.fromJson(c as Map<String, dynamic>)
            ],
    );
  }
}
