import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../../app/database_provider.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/app_localizations.dart';

/// Streams all personal notes attached to [patentId] from SQLite.
final patentNotesStreamProvider =
    StreamProvider.autoDispose.family<List<PatentNote>, String>((ref, patentId) {
  return ref.watch(notesRepositoryProvider).watchForPatent(patentId);
});

/// Personal notes section displayed inside `PatentDetailScreen`.
class PatentNotesSection extends ConsumerStatefulWidget {
  const PatentNotesSection({
    required this.patentId,
    super.key,
  });

  final String patentId;

  @override
  ConsumerState<PatentNotesSection> createState() => _PatentNotesSectionState();
}

class _PatentNotesSectionState extends ConsumerState<PatentNotesSection> {
  final TextEditingController _addController = TextEditingController();
  final TextEditingController _editController = TextEditingController();
  String? _editingNoteId;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _addController.dispose();
    _editController.dispose();
    super.dispose();
  }

  Future<void> _addNote() async {
    final content = _addController.text.trim();
    if (content.isEmpty || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    try {
      await ref.read(notesRepositoryProvider).addNote(
            patentId: widget.patentId,
            content: content,
          );
      if (mounted) {
        _addController.clear();
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _startEditing(PatentNote note) {
    setState(() {
      _editingNoteId = note.id;
      _editController.text = note.content;
    });
  }

  void _cancelEditing() {
    setState(() {
      _editingNoteId = null;
      _editController.clear();
    });
  }

  Future<void> _saveEdit(String noteId) async {
    final content = _editController.text.trim();
    if (content.isEmpty || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    try {
      await ref
          .read(notesRepositoryProvider)
          .updateContent(noteId, content);
      if (mounted) {
        _editingNoteId = null;
        _editController.clear();
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _deleteNote(String noteId) async {
    if (_editingNoteId == noteId) {
      _cancelEditing();
    }
    await ref.read(notesRepositoryProvider).delete(noteId);
  }

  static String _formatDate(DateTime date) {
    final utc = date.toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    final hh = utc.hour.toString().padLeft(2, '0');
    final mm = utc.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;
    final notesAsync = ref.watch(patentNotesStreamProvider(widget.patentId));

    return Container(
      key: const Key('patent_section_notes'),
      padding: EdgeInsets.all(spacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radii.lg),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.note_alt_outlined,
                size: 18,
                color: colors.accent,
              ),
              SizedBox(width: spacing.sm),
              Text(
                l10n.patentDetailSectionNotes,
                style: textTheme.titleMedium,
              ),
            ],
          ),
          SizedBox(height: spacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: TextField(
                  key: const Key('patent_note_add_input'),
                  controller: _addController,
                  minLines: 1,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: l10n.patentDetailNoteAddHint,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              SizedBox(width: spacing.sm),
              AppButton(
                key: const Key('patent_note_add_button'),
                label: l10n.patentDetailNoteAddButton,
                size: AppButtonSize.sm,
                icon: Icons.add_rounded,
                isLoading: _isSubmitting,
                onPressed: _addNote,
              ),
            ],
          ),
          SizedBox(height: spacing.md),
          notesAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (error, _) => Text(
              error.toString(),
              style: textTheme.bodySmall?.copyWith(color: colors.statusRevoked),
            ),
            data: (notes) {
              if (notes.isEmpty) {
                return Text(
                  l10n.patentDetailNoNotes,
                  style: textTheme.bodySmall?.copyWith(color: colors.textMuted),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (var i = 0; i < notes.length; i++) ...<Widget>[
                    _buildNoteCard(
                      context: context,
                      l10n: l10n,
                      colors: colors,
                      spacing: spacing,
                      radii: radii,
                      textTheme: textTheme,
                      note: notes[i],
                    ),
                    if (i < notes.length - 1) SizedBox(height: spacing.sm),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildNoteCard({
    required BuildContext context,
    required AppLocalizations l10n,
    required AppColorTokens colors,
    required AppSpacingTokens spacing,
    required AppRadiiTokens radii,
    required TextTheme textTheme,
    required PatentNote note,
  }) {
    final isEditing = _editingNoteId == note.id;

    return Container(
      key: Key('patent_note_card_${note.id}'),
      padding: EdgeInsets.all(spacing.md),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(radii.md),
        border: Border.all(color: colors.border),
      ),
      child: isEditing
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TextField(
                  key: Key('patent_note_edit_input_${note.id}'),
                  controller: _editController,
                  minLines: 2,
                  maxLines: 5,
                  autofocus: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                SizedBox(height: spacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    AppButton(
                      key: Key('patent_note_cancel_${note.id}'),
                      label: l10n.patentDetailNoteCancelButton,
                      variant: AppButtonVariant.secondary,
                      size: AppButtonSize.sm,
                      onPressed: _cancelEditing,
                    ),
                    SizedBox(width: spacing.sm),
                    AppButton(
                      key: Key('patent_note_save_${note.id}'),
                      label: l10n.patentDetailNoteSaveButton,
                      size: AppButtonSize.sm,
                      isLoading: _isSubmitting,
                      onPressed: () => _saveEdit(note.id),
                    ),
                  ],
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        note.content,
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.textPrimary,
                          height: 1.45,
                        ),
                      ),
                    ),
                    SizedBox(width: spacing.sm),
                    AppTooltip(
                      message: l10n.patentDetailNoteEditTooltip,
                      child: IconButton(
                        key: Key('patent_note_edit_${note.id}'),
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 18,
                          color: colors.textSecondary,
                        ),
                        tooltip: l10n.patentDetailNoteEditTooltip,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _startEditing(note),
                      ),
                    ),
                    AppTooltip(
                      message: l10n.patentDetailNoteDeleteTooltip,
                      child: IconButton(
                        key: Key('patent_note_delete_${note.id}'),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: colors.statusRevoked,
                        ),
                        tooltip: l10n.patentDetailNoteDeleteTooltip,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _deleteNote(note.id),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: spacing.xs),
                Text(
                  l10n.patentDetailNoteUpdated(_formatDate(note.updatedAt)),
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
    );
  }
}
