import 'dart:io';
import 'dart:convert';

class ExperienceRecord {
  const ExperienceRecord({
    required this.stateKey,
    required this.actionId,
    required this.reward,
    required this.nextStateKey,
    required this.terminal,
    required this.reasons,
    required this.timestamp,
  });

  final String stateKey;
  final String actionId;
  final double reward;
  final String nextStateKey;
  final bool terminal;
  final List<String> reasons;
  final String timestamp;

  Map<String, Object?> toJson() => {
        'stateKey': stateKey,
        'actionId': actionId,
        'reward': reward,
        'nextStateKey': nextStateKey,
        'terminal': terminal,
        'reasons': reasons,
        'timestamp': timestamp,
      };

  factory ExperienceRecord.fromJson(Map<String, Object?> json) {
    final rawReasons = json['reasons'] as List? ?? const [];
    return ExperienceRecord(
      stateKey: json['stateKey'] as String? ?? '',
      actionId: json['actionId'] as String? ?? '',
      reward: (json['reward'] as num?)?.toDouble() ?? 0,
      nextStateKey: json['nextStateKey'] as String? ?? '',
      terminal: json['terminal'] as bool? ?? false,
      reasons: rawReasons.whereType<String>().toList(),
      timestamp: json['timestamp'] as String? ?? '',
    );
  }
}

class ExperienceMemory {
  ExperienceMemory({this.maxRecords = 3000});

  final int maxRecords;
  final List<ExperienceRecord> records = <ExperienceRecord>[];
  int totalTransitions = 0;
  int victories = 0;
  int defeats = 0;

  void add(ExperienceRecord record, {bool victory = false, bool defeat = false}) {
    records.add(record);
    totalTransitions++;
    if (victory) victories++;
    if (defeat) defeats++;

    while (records.length > maxRecords) {
      records.removeAt(0);
    }
  }

  Map<String, Object?> toJson() => {
        'schemaVersion': 1,
        'totalTransitions': totalTransitions,
        'victories': victories,
        'defeats': defeats,
        'maxRecords': maxRecords,
        'records': records.map((record) => record.toJson()).toList(),
      };

  factory ExperienceMemory.fromJson(Map<String, Object?> json) {
    final memory = ExperienceMemory(
      maxRecords: (json['maxRecords'] as num?)?.toInt() ?? 3000,
    );
    memory.totalTransitions =
        (json['totalTransitions'] as num?)?.toInt() ?? 0;
    memory.victories = (json['victories'] as num?)?.toInt() ?? 0;
    memory.defeats = (json['defeats'] as num?)?.toInt() ?? 0;

    final rawRecords = json['records'] as List? ?? const [];
    memory.records.addAll(
      rawRecords
          .whereType<Map>()
          .map((item) => ExperienceRecord.fromJson(
                Map<String, Object?>.from(item),
              )),
    );
    if (memory.records.length > memory.maxRecords) {
      memory.records.removeRange(0, memory.records.length - memory.maxRecords);
    }
    return memory;
  }
}

class JsonFileStore {
  Future<void> saveJson(File file, Map<String, Object?> data) async {
    await file.parent.create(recursive: true);
    final temporary = File(file.path + '.tmp');
    await temporary.writeAsString(
      const JsonEncoder.withIndent('  ').convert(data),
      flush: true,
    );
    await temporary.rename(file.path);
  }

  Future<Map<String, Object?>> loadJson(File file) async {
    if (!await file.exists()) return <String, Object?>{};
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map) {
      throw const FormatException('Expected a JSON object in saved file.');
    }
    return Map<String, Object?>.from(decoded);
  }
}
