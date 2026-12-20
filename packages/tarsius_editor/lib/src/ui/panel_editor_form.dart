import 'package:tarsius_core/tarsius_core.dart';
import 'package:flutter/material.dart';

import 'panel_draft.dart';
import 'panel_editor_fields.dart';
import 'panel_type_info.dart';

final _windows = <Duration, String>{
  const Duration(minutes: 5): '5 minutes',
  const Duration(minutes: 15): '15 minutes',
  const Duration(minutes: 30): '30 minutes',
  const Duration(hours: 1): '1 hour',
  const Duration(hours: 6): '6 hours',
  const Duration(hours: 24): '24 hours',
};
final _steps = <Duration, String>{
  const Duration(seconds: 15): '15 s',
  const Duration(seconds: 30): '30 s',
  const Duration(minutes: 1): '1 min',
  const Duration(minutes: 5): '5 min',
};

/// Form fields bound to a [PanelDraft]. [onChanged] asks the parent to rebuild.
class PanelEditorForm extends StatelessWidget {
  const PanelEditorForm({
    super.key,
    required this.draft,
    required this.providerOptions,
    required this.onChanged,
  });

  final PanelDraft draft;
  final Map<String, String> providerOptions;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final d = draft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: d.title,
          decoration: const InputDecoration(
            labelText: 'Title',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            DropdownRow<PanelType>(
              label: 'Panel type',
              value: d.type,
              items: {for (final t in PanelType.values) t: t.label},
              onChanged: (t) {
                d.changeType(t);
                onChanged();
              },
            ),
            if (d.hasProvider)
              DropdownRow<String>(
                label: 'Provider',
                value: d.target,
                width: 300,
                items: providerOptions,
                onChanged: (v) {
                  d.target = v;
                  onChanged();
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: d.expression,
          minLines: 2,
          maxLines: 5,
          style: const TextStyle(fontFamily: 'monospace'),
          decoration: InputDecoration(
            labelText: d.type.expressionLabel,
            helperText:
                'Variables: {{application}}  {{environment}}  {{organization}}',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            DropdownRow<Duration>(
              label: 'Time window',
              value: d.window,
              width: 160,
              items: {
                ..._windows,
                if (!_windows.containsKey(d.window))
                  d.window: '${d.window.inMinutes} min',
              },
              onChanged: (v) {
                d.window = v;
                onChanged();
              },
            ),
            if (d.hasStep)
              DropdownRow<Duration>(
                label: 'Resolution',
                value: d.step,
                width: 140,
                items: {
                  ..._steps,
                  if (!_steps.containsKey(d.step))
                    d.step: '${d.step.inSeconds} s',
                },
                onChanged: (v) {
                  d.step = v;
                  onChanged();
                },
              ),
            if (d.hasLimit) NumberField(controller: d.limit, label: 'Max rows'),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            if (d.hasUnit)
              SizedBox(
                width: 160,
                child: TextField(
                  controller: d.unit,
                  decoration: const InputDecoration(
                    labelText: 'Unit',
                    helperText: 'percentunit = 0..1 as %',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            if (d.hasMin) NumberField(controller: d.min, label: 'Min'),
            if (d.hasMax)
              NumberField(
                controller: d.max,
                label: d.type == PanelType.gauge ? 'Max' : 'Max (optional)',
              ),
            if (d.hasThresholds)
              NumberField(controller: d.warn, label: 'Warn at'),
            if (d.hasThresholds)
              NumberField(controller: d.error, label: 'Error at'),
          ],
        ),
        const SizedBox(height: 16),
        Text('Layout', style: Theme.of(context).textTheme.labelLarge),
        Row(
          children: [
            Expanded(
              child: Slider(
                value: d.colSpan.toDouble(),
                min: 1,
                max: 12,
                divisions: 11,
                label: '${d.colSpan} / 12',
                onChanged: (v) {
                  d.colSpan = v.round();
                  onChanged();
                },
              ),
            ),
            SizedBox(width: 70, child: Text('${d.colSpan} / 12 wide')),
            const SizedBox(width: 12),
            NumberField(controller: d.height, label: 'Height px', width: 100),
          ],
        ),
      ],
    );
  }
}
