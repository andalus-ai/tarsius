import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'panel_draft.dart';
import 'panel_editor_form.dart';
import 'panel_type_info.dart';

/// Returns the edited panel, or null when cancelled.
Future<PanelDefinition?> showPanelEditor(
  BuildContext context, {
  required PanelDefinition initial,
  bool isNew = false,
}) => showDialog<PanelDefinition>(
  context: context,
  barrierDismissible: false,
  builder: (_) => PanelEditorDialog(initial: initial, isNew: isNew),
);

class PanelEditorDialog extends ConsumerStatefulWidget {
  const PanelEditorDialog({
    super.key,
    required this.initial,
    this.isNew = false,
  });
  final PanelDefinition initial;
  final bool isNew;

  @override
  ConsumerState<PanelEditorDialog> createState() => _PanelEditorDialogState();
}

class _PanelEditorDialogState extends ConsumerState<PanelEditorDialog> {
  late final PanelDraft _draft = PanelDraft(widget.initial);
  late PanelDefinition _preview = widget.initial;
  List<String> _errors = const [];

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  void _updatePreview() {
    final errors = <String>[];
    final p = _draft.build(errors);
    setState(() {
      _errors = errors;
      if (p != null) _preview = p;
    });
  }

  void _save() {
    final errors = <String>[];
    final p = _draft.build(errors);
    if (p == null) {
      setState(() => _errors = errors);
      return;
    }
    Navigator.pop(context, p);
  }

  Map<String, String> _providerOptions() {
    final kind = kindFor(_draft.type);
    final cap = switch (kind) {
      SignalKind.logs => ProviderCapability.logs,
      SignalKind.traces => ProviderCapability.traces,
      _ => ProviderCapability.metrics,
    };
    return {
      '@${kind.name}': 'Auto (primary ${kind.name} provider)',
      for (final p in ref.read(providerRegistryProvider).all)
        if (p.capabilities.contains(cap))
          p.config.id: '${p.config.name} (${p.config.id})',
      // Keep a provider that was removed since the panel was saved, rather than silently dropping it.
      if (!_draft.target.startsWith('@')) _draft.target: _draft.target,
    };
  }

  Widget _previewPane() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Text('Live preview', style: Theme.of(context).textTheme.labelLarge),
          const Spacer(),
          TextButton.icon(
            onPressed: _updatePreview,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Update preview'),
          ),
        ],
      ),
      Consumer(
        builder: (context, ref, _) {
          final builder = ref.watch(panelBuildersProvider)[_preview.type];
          return SizedBox(
            height: _preview.height.clamp(140.0, 380.0).toDouble(),
            child:
                builder?.call(context, _preview) ??
                const EmptyView(message: 'No renderer for this type'),
          );
        },
      ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          'Preview runs the real query in the current scope.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 860;
    final form = PanelEditorForm(
      draft: _draft,
      providerOptions: _providerOptions(),
      onChanged: _refresh,
    );
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1040, maxHeight: 720),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
              child: Row(
                children: [
                  Icon(_draft.type.icon),
                  const SizedBox(width: 12),
                  Text(
                    widget.isNew
                        ? 'New ${_draft.type.label.toLowerCase()} panel'
                        : 'Edit panel',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            child: form,
                          ),
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(
                          flex: 4,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: _previewPane(),
                          ),
                        ),
                      ],
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          form,
                          const Divider(height: 32),
                          _previewPane(),
                        ],
                      ),
                    ),
            ),
            if (_errors.isNotEmpty)
              Container(
                width: double.infinity,
                color: scheme.errorContainer,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
                child: Text(
                  _errors.join('  •  '),
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _save,
                    child: Text(widget.isNew ? 'Add panel' : 'Save'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
