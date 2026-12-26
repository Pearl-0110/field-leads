import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'lead.dart';
import 'leads_bloc.dart';

class LeadDetailsScreen extends StatelessWidget {
  const LeadDetailsScreen(this.leadId, {super.key});
  final int leadId;

  Future<void> _addNote(BuildContext context) async {
    final bloc = context.read<LeadsBloc>();
    var text = '';
    final note = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Add note'),
        content: TextField(
            autofocus: true, maxLines: 4, maxLength: 500, onChanged: (v) => text = v),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialog, text.trim()),
              child: const Text('Save note')),
        ],
      ),
    );
    if (note != null && note.isNotEmpty) bloc.add(NoteAdded(leadId, note));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocBuilder<LeadsBloc, LeadsState>(builder: (context, state) {
      final lead = state.leads.where((l) => l.id == leadId).firstOrNull;
      if (lead == null) return const Scaffold(body: Center(child: Text('Lead not available.')));
      return Scaffold(
        appBar: AppBar(title: Text(lead.company)),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _addNote(context),
          icon: const Icon(Icons.note_add),
          label: const Text('Add note'),
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
          Text(lead.name, style: theme.textTheme.headlineSmall),
          Text('Server version ${lead.version}'),
          Text(lead.pending ? 'Changes waiting to sync' : 'No changes waiting'),
          const SizedBox(height: 20),
          Text('Stage', style: theme.textTheme.titleMedium),
          Wrap(spacing: 8, children: [
            for (final s in Stage.values)
              ChoiceChip(
                label: Text(s.label),
                selected: s == lead.stage,
                onSelected: (_) {
                  if (s != lead.stage) context.read<LeadsBloc>().add(StageChanged(lead, s));
                },
              ),
          ]),
          const SizedBox(height: 20),
          Text('Notes', style: theme.textTheme.titleMedium),
          FutureBuilder(
            future: context.read<LeadsBloc>().notes(leadId),
            builder: (context, snap) {
              if (snap.hasError) return const Text('Could not read notes.');
              final notes = snap.data ?? [];
              if (notes.isEmpty) return const Text('No notes yet. Add one after your call.');
              return Column(children: [
                for (final n in notes)
                  Card(child: ListTile(title: Text('${n['content']}'))),
              ]);
            },
          ),
        ]),
      );
    });
  }
}
