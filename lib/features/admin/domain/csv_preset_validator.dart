// File: lib/features/admin/domain/csv_preset_validator.dart
// Purpose: Validates CSV preset imports for Diagnosis, Procedures, and Medicines,
// blocking empty cells, duplicate codes, duplicate names, and negative/invalid fees.
// Used by: admin_presets_page.dart and unit tests.
// Security note: Pure client-side validation; server re-validates on publish.

import 'admin_models.dart';

class CsvValidationResult {
  const CsvValidationResult({required this.items, required this.errors});

  final List<PresetItem> items;
  final List<String> errors;

  bool get isValid => errors.isEmpty && items.isNotEmpty;
}

/// Parses and validates CSV lines for [category] ('Diagnosis', 'Procedures', 'Medicines').
class CsvPresetValidator {
  const CsvPresetValidator._();

  /// Parses CSV text (`code,name[,feeRupeesOrForm]`) and returns items + 1-based row errors.
  static CsvValidationResult validateCsv(String csvText, String category) {
    final lines = csvText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      return const CsvValidationResult(
        items: [],
        errors: ['CSV is empty. Provide at least one row.'],
      );
    }

    final items = <PresetItem>[];
    final errors = <String>[];
    final seenCodes = <String>{};
    final seenNames = <String>{};

    for (var i = 0; i < lines.length; i++) {
      final rowNum = i + 1;
      final cols = lines[i].split(',').map((c) => c.trim()).toList();
      // Skip optional header row.
      if (i == 0 && cols.isNotEmpty && cols[0].toLowerCase() == 'code') {
        continue;
      }
      if (cols.length < 2 || cols[0].isEmpty || cols[1].isEmpty) {
        errors.add('Row $rowNum: Code and name are required.');
        continue;
      }
      final code = cols[0].toUpperCase();
      final name = cols[1];

      if (!seenCodes.add(code)) {
        errors.add('Row $rowNum: Duplicate code "$code".');
      }
      if (!seenNames.add(name.toLowerCase())) {
        errors.add('Row $rowNum: Duplicate name "$name".');
      }

      var feePaise = 0;
      var formOrStrength = '';
      if (category == 'Procedures') {
        if (cols.length < 3 || cols[2].isEmpty) {
          errors.add('Row $rowNum: Procedures require a default fee (₹).');
        } else {
          final parsed = int.tryParse(cols[2]);
          if (parsed == null || parsed < 0) {
            errors.add('Row $rowNum: Fee must be a non-negative whole rupee.');
          } else {
            feePaise = parsed * 100;
          }
        }
      } else if (category == 'Medicines') {
        formOrStrength = cols.length >= 3 ? cols[2] : '';
      }

      items.add(
        PresetItem(
          category: category,
          code: code,
          name: name,
          defaultFeePaise: feePaise,
          formOrStrength: formOrStrength,
        ),
      );
    }

    if (items.isEmpty && errors.isEmpty) {
      errors.add('No preset rows found.');
    }
    return CsvValidationResult(items: items, errors: errors);
  }
}
