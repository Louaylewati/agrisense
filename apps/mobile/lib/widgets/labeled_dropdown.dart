import 'package:flutter/material.dart';

import '../core/theme.dart';

/// A dropdown styled like the app's text fields that takes part in its
/// [Form]: [validator] runs with the other fields and its message appears
/// under the dropdown.
class LabeledDropdown<T> extends FormField<T> {
  LabeledDropdown({
    super.key,
    required String label,
    required T? value,
    required List<T> items,
    required String Function(T item) itemLabel,
    required ValueChanged<T?>? onChanged,
    IconData? icon,
    String? hint,
    super.validator,
  }) : super(
          initialValue: value,
          enabled: onChanged != null,
          builder: (FormFieldState<T> state) {
            final AppPalette p = state.context.palette;
            return InputDecorator(
              decoration: InputDecoration(
                labelText: label,
                // The dropdown draws its own hint; a label resting on top of
                // it would overlap, so the label always sits above the field.
                floatingLabelBehavior: FloatingLabelBehavior.always,
                prefixIcon: icon == null ? null : Icon(icon, size: 20),
                errorText: state.errorText,
                enabled: onChanged != null,
              ),
              isEmpty: state.value == null,
              child: DropdownButtonHideUnderline(
                child: DropdownButton<T>(
                  value: state.value,
                  isDense: true,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(12),
                  dropdownColor: p.surface,
                  style: TextStyle(fontFamily: Theme.of(state.context).textTheme.bodyMedium?.fontFamily, fontSize: 14.5, color: p.ink, fontWeight: FontWeight.w500),
                  hint: Text(hint ?? label, style: TextStyle(color: p.muted, fontSize: 14.5)),
                  items: items
                      .map(
                        (T item) => DropdownMenuItem<T>(
                          value: item,
                          child: Text(itemLabel(item), overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: onChanged == null
                      ? null
                      : (T? selected) {
                          state.didChange(selected);
                          onChanged(selected);
                        },
                ),
              ),
            );
          },
        );
}
