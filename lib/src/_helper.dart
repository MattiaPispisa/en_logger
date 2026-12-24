part of 'en_logger.dart';

/// Returns an unmodifiable map, whose lists are unmodifiable too.
Map<String, Object?> _sanitizeTags(Map<String, Object?> rawData) {
  final cleanMap = <String, Object?>{};

  for (final entry in rawData.entries) {
    final value = entry.value;

    if (_isValidTagValue(value)) {
      cleanMap[entry.key] = value;
    } else if (value is Iterable) {
      cleanMap[entry.key] = List<Object?>.unmodifiable(
        value.map<Object?>((e) => _isValidTagValue(e) ? e : e.toString()),
      );
    } else {
      cleanMap[entry.key] = value.toString();
    }
  }

  return Map<String, Object?>.unmodifiable(cleanMap);
}

bool _isValidTagValue(Object? value) {
  return value == null || value is num || value is String || value is bool;
}

final _symbolRegex = RegExp(r'Symbol\("(.+)"\)');

extension _SymbolHelper on Symbol {
  String get name {
    final match = _symbolRegex.firstMatch(toString());
    return match?.group(1) ?? toString();
  }
}

String? _callerInfo() {
  final traceString = StackTrace.current.toString();

  final regex = RegExp(r'^#\d+\s+(.+)$', multiLine: true);

  for (final match in regex.allMatches(traceString)) {
    final fullFrame = match.group(0)!;

    if (fullFrame.contains('package:en_logger') ||
        fullFrame.contains('(dart:') ||
        fullFrame.contains(' dart:') ||
        fullFrame.contains('<asynchronous suspension>')) {
      continue;
    }

    return match.group(1)!.trim();
  }

  return null;
}
