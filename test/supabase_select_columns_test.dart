import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/core/config/app_config_service.dart';
import 'package:sinavist/features/current_affairs/data/current_affairs_repository.dart';
import 'package:sinavist/features/quiz/data/question_repository.dart';
import 'package:sinavist/features/stats/data/cloud_sync_repository.dart';
import 'package:sinavist/features/topic_lessons/data/topic_lesson_repository.dart';

/// TASK-182 güvenlik ağı: Repository'lerdeki `.select('a, b, c')` kolon
/// listelerinin her birinin şemada (`docs/supabase_schema.sql` +
/// `docs/supabase_migrations/*.sql`) gerçekten var olduğunu doğrular.
///
/// Neden: PostgREST, olmayan tek bir kolon yüzünden tüm sorguyu `42703`
/// hatasıyla reddeder; repository bu hatayı yakalayıp boş liste döndürdüğü
/// için sorun ekranda "veri yok" olarak, yani sessizce görünür.
/// Web/Angular karşılığı: API sözleşmesini şemaya karşı doğrulayan bir
/// "contract test".
void main() {
  final sql = _loadSchemaSql();

  final cases = <String, String>{
    'questions (multiple_choice)': QuestionRepository.questionColumns,
    'questions (true_false)': QuestionRepository.trueFalseColumns,
    'questions (matching)': QuestionRepository.matchingColumns,
    'profiles': CloudSyncRepository.profileColumns,
    'quiz_sessions': CloudSyncRepository.sessionColumns,
    'study_tasks': CloudSyncRepository.studyTaskColumns,
    'user_topic_mastery': CloudSyncRepository.topicMasteryColumns,
    'app_config': AppConfigService.selectColumns,
    'current_affairs_bulletins': CurrentAffairsRepository.selectColumns,
    'topic_lesson_units': TopicLessonRepository.selectColumns,
  };

  for (final entry in cases.entries) {
    final table = entry.key.split(' ').first;
    test('$table seçilen kolonların hepsi şemada var (${entry.key})', () {
      final known = _columnsOf(sql, table);
      expect(known, isNotEmpty, reason: '$table tablosu şemada bulunamadı');
      final selected = entry.value
          .split(',')
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty);
      final missing = selected.where((c) => !known.contains(c)).toList();
      expect(missing, isEmpty, reason: '$table tablosunda olmayan kolonlar');
    });
  }
}

String _loadSchemaSql() {
  final files = <File>[
    File('docs/supabase_schema.sql'),
    ...Directory('docs/supabase_migrations')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.sql')),
  ];
  return files.map((f) => f.readAsStringSync()).join('\n;\n');
}

/// `create table ... public.<table> (...)` gövdesindeki kolon adlarını ve
/// `alter table ... public.<table> add column [if not exists] <kolon>`
/// ifadelerindeki kolonları toplar.
Set<String> _columnsOf(String sql, String table) {
  final columns = <String>{};
  final withoutComments = sql.replaceAll(RegExp(r'--[^\n]*'), '');

  final create = RegExp(
    'create table (?:if not exists )?public\\.$table\\s*\\(',
    caseSensitive: false,
  );
  for (final match in create.allMatches(withoutComments)) {
    // Parantez dengesiyle tablo gövdesini çıkar.
    var depth = 1;
    var i = match.end;
    final start = i;
    while (i < withoutComments.length && depth > 0) {
      final ch = withoutComments[i];
      if (ch == '(') depth++;
      if (ch == ')') depth--;
      i++;
    }
    final body = withoutComments.substring(start, i - 1);
    var lineDepth = 0;
    final buffer = StringBuffer();
    final topLevelParts = <String>[];
    for (final ch in body.split('')) {
      if (ch == '(') lineDepth++;
      if (ch == ')') lineDepth--;
      if (ch == ',' && lineDepth == 0) {
        topLevelParts.add(buffer.toString());
        buffer.clear();
      } else {
        buffer.write(ch);
      }
    }
    topLevelParts.add(buffer.toString());
    for (final part in topLevelParts) {
      final name = RegExp(r'^\s*([a-z_][a-z0-9_]*)\s').firstMatch(part);
      if (name != null && name.group(1) != 'constraint') {
        columns.add(name.group(1)!);
      }
    }
  }

  final alter = RegExp(
    'alter table (?:if exists )?public\\.$table\\b([^;]*);',
    caseSensitive: false,
  );
  for (final match in alter.allMatches(withoutComments)) {
    final addColumn = RegExp(
      r'add column (?:if not exists )?([a-z_][a-z0-9_]*)',
      caseSensitive: false,
    );
    for (final add in addColumn.allMatches(match.group(1)!)) {
      columns.add(add.group(1)!);
    }
  }
  return columns;
}
