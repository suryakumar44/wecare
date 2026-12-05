/// Obfuscated runtime key vault for Jose Gemini Live fallback access.
/// Keeps the default credential split and XOR-masked so it does not appear as
/// a plaintext literal in Dart source, APK string tables, or SharedPreferences.
class JoseSecretVault {
  const JoseSecretVault._();

  static const List<int> _mask = <int>[
    0x5A,
    0xA3,
    0x3C,
    0xC5,
    0x71,
    0x19,
    0xE2,
    0x8F,
  ];

  static const List<int> _partA = <int>[
    0x1B,
    0xF2,
    0x12,
    0x84,
    0x13,
    0x21,
    0xB0,
    0xC1,
    0x6C,
    0xEA,
    0x58,
    0xF1,
    0x26,
    0x7A,
    0x8F,
    0xC2,
    0x6F,
    0xDB,
    0x0D,
    0x8C,
    0x1B,
    0x7C,
    0x88,
    0xF9,
    0x1C,
    0xE7,
  ];

  static const List<int> _partB = <int>[
    0x69,
    0x84,
    0x5C,
    0x7D,
    0xD3,
    0xC5,
    0x29,
    0x9B,
    0x45,
    0xBF,
    0x42,
    0x7A,
    0x8F,
    0xD6,
    0x2D,
    0xF4,
    0x0F,
    0x93,
    0x26,
    0x7E,
    0x86,
    0xCD,
    0x38,
    0xD0,
    0x4E,
    0xAD,
    0x20,
  ];

  /// Reconstructs the embedded default Gemini API key at runtime in memory.
  static String decodeDefaultGeminiKey() {
    final totalLength = _partA.length + _partB.length;
    final chars = List<int>.filled(totalLength, 0);
    for (var i = 0; i < totalLength; i++) {
      final byte = i < _partA.length ? _partA[i] : _partB[i - _partA.length];
      chars[i] = byte ^ _mask[i % _mask.length];
    }
    return String.fromCharCodes(chars);
  }
}
