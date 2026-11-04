import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Dropdown styled to match the app's text fields, without relying on
/// `DropdownButtonFormField` (whose API changed across Flutter releases).
class LabeledDropdown extends StatelessWidget {
  const LabeledDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.icon,
  });

  final String label;
  final String? value;
  final List<String> items;
  final ValueChanged<String?> onChanged;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: icon == null ? null : Icon(icon, size: 20),
      ),
      isEmpty: value == null || value!.isEmpty,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          isExpanded: true,
          borderRadius: BorderRadius.circular(12),
          style: const TextStyle(
            fontSize: 14.5,
            color: AppColors.ink,
            fontWeight: FontWeight.w500,
          ),
          hint: Text(
            'Select $label',
            style: const TextStyle(color: AppColors.muted, fontSize: 14.5),
          ),
          items: items
              .map(
                (String item) => DropdownMenuItem<String>(
                  value: item,
                  child: Text(item, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}
