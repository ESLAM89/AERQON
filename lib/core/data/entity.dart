import 'package:material_ui/material_ui.dart';

enum FT { text, multiline, number, date, choice, ref }

class FieldDef {
  const FieldDef(this.key, this.label, this.type,
      {this.required = true, this.options = const [], this.ref, this.initial});
  final String key, label;
  final FT type;
  final bool required;
  final List<(String, String)> options; // (value, label) for FT.choice
  final String? ref; // collection for FT.ref (stored as <key>Id and <key>Name)
  final Object? initial;
}

/// Also record a cash-out in the daily treasury when this entity is created (amount field = 'amount').
class TreasuryHook {
  const TreasuryHook(this.statement, {this.personKey});
  final String statement;
  final String? personKey;
}

class EntityDef {
  const EntityDef({
    required this.collection,
    required this.title,
    required this.singular,
    required this.fields,
    required this.titleOf,
    required this.subtitleOf,
    this.trailingOf,
    this.defaults = const {},
    this.hook,
    this.icon = Icons.folder_outlined,
  });
  final String collection, title, singular;
  final List<FieldDef> fields;
  final String Function(Map<String, dynamic>) titleOf, subtitleOf;
  final String? Function(Map<String, dynamic>)? trailingOf;
  final Map<String, dynamic> defaults;
  final TreasuryHook? hook;
  final IconData icon;
}
