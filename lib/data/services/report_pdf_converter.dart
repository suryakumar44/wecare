import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Result of in-app PDF normalization for uploaded medical reports.
class ConvertedReportPdf {
  const ConvertedReportPdf({
    required this.pdfBytes,
    required this.pdfFileName,
    required this.originalFileName,
    required this.wasConverted,
  });

  final Uint8List pdfBytes;
  final String pdfFileName;
  final String originalFileName;
  final bool wasConverted;
}

/// Pure-Dart + Flutter-engine converter that turns camera captures, gallery
/// photos (JPEG/PNG/WebP/GIF/BMP/HEIC), text files, or any uploaded file into
/// a valid A4 PDF (`%PDF-1.4`) inside the app without external PDF/image packages.
class ReportPdfConverter {
  const ReportPdfConverter._();

  static bool _looksLikePdf(Uint8List bytes, String fileName) {
    if (fileName.toLowerCase().endsWith('.pdf')) return true;
    return bytes.length >= 5 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46 &&
        bytes[4] == 0x2D;
  }

  static bool _isJpeg(Uint8List bytes) =>
      bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF;

  static bool _looksLikeImage(Uint8List bytes, String fileName) {
    if (_isJpeg(bytes)) return true;
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }
    final lower = fileName.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif') ||
        lower.endsWith('.bmp') ||
        lower.endsWith('.heic') ||
        lower.endsWith('.heif');
  }

  static String _toPdfName(String originalName) {
    final trimmed = originalName.trim();
    if (trimmed.isEmpty) return 'medical_report.pdf';
    final dot = trimmed.lastIndexOf('.');
    final base = dot > 0 ? trimmed.substring(0, dot) : trimmed;
    return '$base.pdf';
  }

  static Future<ConvertedReportPdf> ensurePdf({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final safeName =
        fileName.trim().isEmpty ? 'medical_report' : fileName.trim();
    if (_looksLikePdf(bytes, safeName)) {
      return ConvertedReportPdf(
        pdfBytes: bytes,
        pdfFileName: _toPdfName(safeName),
        originalFileName: safeName,
        wasConverted: false,
      );
    }

    final pdfFileName = _toPdfName(safeName);

    if (_looksLikeImage(bytes, safeName)) {
      final imagePdf = await _tryBuildImagePdf(bytes, safeName);
      if (imagePdf != null) {
        return ConvertedReportPdf(
          pdfBytes: imagePdf,
          pdfFileName: pdfFileName,
          originalFileName: safeName,
          wasConverted: true,
        );
      }
    }

    final extracted = _extractReadableText(bytes, safeName);
    final textPdf = _buildTextPdf(
      title: 'WeCare Medical Report Document',
      subtitle: 'Converted from: $safeName (${bytes.length} bytes)',
      bodyText: extracted,
    );
    return ConvertedReportPdf(
      pdfBytes: textPdf,
      pdfFileName: pdfFileName,
      originalFileName: safeName,
      wasConverted: true,
    );
  }

  static Future<Uint8List?> _tryBuildImagePdf(
    Uint8List bytes,
    String sourceName,
  ) async {
    try {
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 1200,
      );
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final width = image.width;
      final height = image.height;
      final rgbaData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      codec.dispose();

      if (rgbaData == null || width <= 0 || height <= 0) return null;

      if (_isJpeg(bytes)) {
        return _assembleSingleImagePdf(
          imageWidth: width,
          imageHeight: height,
          imageStreamBytes: bytes,
          isJpegDct: true,
          sourceName: sourceName,
        );
      }

      // Convert RGBA -> RGB composited over white background for clean PDF /Image stream.
      final rgba = rgbaData.buffer.asUint8List();
      final pixelCount = width * height;
      final rgb = Uint8List(pixelCount * 3);
      for (var i = 0; i < pixelCount; i++) {
        final s = i * 4;
        final d = i * 3;
        final a = rgba[s + 3];
        if (a == 255) {
          rgb[d] = rgba[s];
          rgb[d + 1] = rgba[s + 1];
          rgb[d + 2] = rgba[s + 2];
        } else {
          final alpha = a / 255.0;
          final inv = 1.0 - alpha;
          rgb[d] = (rgba[s] * alpha + 255 * inv).round().clamp(0, 255);
          rgb[d + 1] = (rgba[s + 1] * alpha + 255 * inv).round().clamp(0, 255);
          rgb[d + 2] = (rgba[s + 2] * alpha + 255 * inv).round().clamp(0, 255);
        }
      }

      return _assembleSingleImagePdf(
        imageWidth: width,
        imageHeight: height,
        imageStreamBytes: rgb,
        isJpegDct: false,
        sourceName: sourceName,
      );
    } catch (_) {
      return null;
    }
  }

  static Uint8List _assembleSingleImagePdf({
    required int imageWidth,
    required int imageHeight,
    required Uint8List imageStreamBytes,
    required bool isJpegDct,
    required String sourceName,
  }) {
    // A4 dimensions in PDF points: 595 x 842
    const pageW = 595.0;
    const pageH = 842.0;
    const margin = 36.0;
    const topHeaderH = 44.0;
    final maxW = pageW - margin * 2;
    final maxH = pageH - margin * 2 - topHeaderH;

    final scaleW = maxW / imageWidth;
    final scaleH = maxH / imageHeight;
    final scale = scaleW < scaleH ? scaleW : scaleH;
    final drawW = imageWidth * scale;
    final drawH = imageHeight * scale;
    final drawX = (pageW - drawW) / 2;
    final drawY = pageH - margin - topHeaderH - drawH;

    final safeSource = _escapePdfText(sourceName);
    final content = StringBuffer()
      ..writeln('BT')
      ..writeln('/F2 14 Tf')
      ..writeln('1 0 0 1 36 ${(pageH - margin - 14).toStringAsFixed(1)} Tm')
      ..writeln('(WeCare Medical Report Scan) Tj')
      ..writeln('/F1 10 Tf')
      ..writeln('1 0 0 1 36 ${(pageH - margin - 30).toStringAsFixed(1)} Tm')
      ..writeln('(Source: $safeSource) Tj')
      ..writeln('ET')
      ..writeln('q')
      ..writeln(
        '${drawW.toStringAsFixed(2)} 0 0 ${drawH.toStringAsFixed(2)} '
        '${drawX.toStringAsFixed(2)} ${drawY.toStringAsFixed(2)} cm',
      )
      ..writeln('/Im1 Do')
      ..writeln('Q');
    final contentBytes = latin1.encode(content.toString());

    final filterLine = isJpegDct ? '/Filter /DCTDecode ' : '';
    final imageHeader = latin1.encode(
      '<< /Type /XObject /Subtype /Image '
      '/Width $imageWidth /Height $imageHeight '
      '/ColorSpace /DeviceRGB /BitsPerComponent 8 '
      '$filterLine/Length ${imageStreamBytes.length} >>\nstream\n',
    );
    final imageFooter = latin1.encode('\nendstream');

    final objects = <Uint8List>[
      latin1.encode('<< /Type /Catalog /Pages 2 0 R >>'),
      latin1.encode('<< /Type /Pages /Kids [3 0 R] /Count 1 >>'),
      latin1.encode(
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
        '/Resources << /Font << /F1 4 0 R /F2 5 0 R >> /XObject << /Im1 6 0 R >> >> '
        '/Contents 7 0 R >>',
      ),
      latin1.encode(
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
      ),
      latin1.encode(
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>',
      ),
      Uint8List.fromList([...imageHeader, ...imageStreamBytes, ...imageFooter]),
      Uint8List.fromList([
        ...latin1.encode('<< /Length ${contentBytes.length} >>\nstream\n'),
        ...contentBytes,
        ...latin1.encode('\nendstream'),
      ]),
    ];

    return _encodePdfDocument(objects);
  }

  static Uint8List _buildTextPdf({
    required String title,
    required String subtitle,
    required String bodyText,
  }) {
    final wrappedLines = _wrapLines(bodyText, maxChars: 84);
    const linesPerPage = 44;
    final pageChunks = <List<String>>[];
    for (var i = 0; i < wrappedLines.length; i += linesPerPage) {
      final end = (i + linesPerPage < wrappedLines.length)
          ? i + linesPerPage
          : wrappedLines.length;
      pageChunks.add(wrappedLines.sublist(i, end));
    }
    if (pageChunks.isEmpty) {
      pageChunks.add(const ['Medical report document converted in WeCare.']);
    }

    // Object numbering:
    // 1: Catalog, 2: Pages, 3: Helvetica, 4: Helvetica-Bold,
    // then pairs (Page obj, Content obj) starting at 5.
    final pageCount = pageChunks.length;
    final kidRefs = List<String>.generate(
      pageCount,
      (i) => '${5 + i * 2} 0 R',
    ).join(' ');

    final objects = <Uint8List>[
      latin1.encode('<< /Type /Catalog /Pages 2 0 R >>'),
      latin1.encode('<< /Type /Pages /Kids [$kidRefs] /Count $pageCount >>'),
      latin1.encode(
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
      ),
      latin1.encode(
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>',
      ),
    ];

    for (var p = 0; p < pageCount; p++) {
      final pageObjNum = 5 + p * 2;
      final contentObjNum = pageObjNum + 1;

      objects.add(
        latin1.encode(
          '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
          '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> '
          '/Contents $contentObjNum 0 R >>',
        ),
      );

      final sb = StringBuffer()..writeln('BT');
      var y = 792;
      if (p == 0) {
        sb
          ..writeln('/F2 15 Tf')
          ..writeln('1 0 0 1 48 $y Tm')
          ..writeln('(${_escapePdfText(title)}) Tj');
        y -= 20;
        sb
          ..writeln('/F1 10 Tf')
          ..writeln('1 0 0 1 48 $y Tm')
          ..writeln('(${_escapePdfText(subtitle)}) Tj');
        y -= 24;
      }
      sb.writeln('/F1 11 Tf');
      for (final line in pageChunks[p]) {
        if (y < 48) break;
        sb
          ..writeln('1 0 0 1 48 $y Tm')
          ..writeln('(${_escapePdfText(line)}) Tj');
        y -= 15;
      }
      sb.writeln('ET');

      final contentBytes = latin1.encode(sb.toString());
      objects.add(
        Uint8List.fromList([
          ...latin1.encode('<< /Length ${contentBytes.length} >>\nstream\n'),
          ...contentBytes,
          ...latin1.encode('\nendstream'),
        ]),
      );
    }

    return _encodePdfDocument(objects);
  }

  static Uint8List _encodePdfDocument(List<Uint8List> objectBodies) {
    final out = BytesBuilder();
    out.add(latin1.encode('%PDF-1.4\n'));
    final offsets = <int>[0];

    for (var i = 0; i < objectBodies.length; i++) {
      offsets.add(out.length);
      out.add(latin1.encode('${i + 1} 0 obj\n'));
      out.add(objectBodies[i]);
      out.add(latin1.encode('\nendobj\n'));
    }

    final xrefOffset = out.length;
    out.add(latin1.encode('xref\n0 ${objectBodies.length + 1}\n'));
    out.add(latin1.encode('0000000000 65535 f \n'));
    for (var i = 1; i < offsets.length; i++) {
      out.add(
        latin1.encode('${offsets[i].toString().padLeft(10, '0')} 00000 n \n'),
      );
    }

    out.add(
      latin1.encode(
        'trailer\n<< /Size ${objectBodies.length + 1} /Root 1 0 R >>\n'
        'startxref\n$xrefOffset\n%%EOF\n',
      ),
    );
    return out.toBytes();
  }

  static String _escapePdfText(String input) {
    final ascii = input.replaceAll(RegExp(r'[^\x20-\x7E]'), ' ');
    return ascii
        .replaceAll('\\', '\\\\')
        .replaceAll('(', '\\(')
        .replaceAll(')', '\\)');
  }

  static List<String> _wrapLines(String text, {required int maxChars}) {
    final result = <String>[];
    for (final rawLine in text.split(RegExp(r'\r?\n'))) {
      var remaining = rawLine.trim();
      if (remaining.isEmpty) continue;
      while (remaining.length > maxChars) {
        var splitAt = remaining.lastIndexOf(' ', maxChars);
        if (splitAt <= 0) splitAt = maxChars;
        result.add(remaining.substring(0, splitAt).trim());
        remaining = remaining.substring(splitAt).trim();
      }
      if (remaining.isNotEmpty) {
        result.add(remaining);
      }
    }
    return result;
  }

  static String _extractReadableText(Uint8List bytes, String fileName) {
    final decoded = utf8.decode(bytes, allowMalformed: true);
    final printableCount = decoded.runes
        .where((r) => r == 10 || r == 13 || r == 9 || (r >= 32 && r <= 126))
        .length;
    if (decoded.isNotEmpty && printableCount / decoded.length >= 0.7) {
      return decoded.replaceAll(RegExp(r'[^\x09\x0A\x0D\x20-\x7E]'), ' ');
    }
    final fragments = RegExp(r'[A-Za-z0-9][A-Za-z0-9\s.,:/%+\-()]{4,}')
        .allMatches(decoded)
        .map((m) => m.group(0)!.trim())
        .take(200)
        .join('\n');
    if (fragments.trim().isNotEmpty) {
      return fragments;
    }
    return 'Attached file "$fileName" (${bytes.length} bytes) converted for clinical review.';
  }
}
