import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'auth_bloc.dart';
import 'colors.dart';
import 'db.dart';
import 'lead.dart';
import 'lead_details_screen.dart';
import 'leads_bloc.dart';
import 'theme.dart';

class LeadsScreen extends StatelessWidget {
  const LeadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<LeadsBloc>();
    return Scaffold(
      body: SafeArea(
        child: BlocConsumer<LeadsBloc, LeadsState>(
          listenWhen: (a, b) => b.error != null && a.error != b.error,
          listener: (context, s) => ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(s.error!))),
          builder: (context, s) => RefreshIndicator(
            onRefresh: () async => bloc.add(RefreshRequested()),
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.extentAfter < 600) bloc.add(MoreRequested(s.leads.length));
                return false;
              },
              child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                      sliver: SliverList.list(children: [
                        _Header(s),
                        const SizedBox(height: 16),
                        _QueueCard(s),
                        const SizedBox(height: 16),
                        TextField(
                          onChanged: (q) => bloc.add(SearchChanged(q)),
                          decoration: const InputDecoration(
                            hintText: 'Search name or company',
                            suffixIcon: Icon(Icons.search),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _Filters(s),
                      ]),
                    ),
                    if (s.loading || (s.counts.total == 0 && s.sync.syncing))
                      const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
                    else if (s.leads.isEmpty)
                      SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                              child: Text(s.counts.total == 0
                                  ? 'No leads downloaded yet. Pull down to retry.'
                                  : 'No leads match. Try another name or filter.')))
                    else
                      SliverList.builder(
                        itemCount: s.leads.length,
                        itemBuilder: (_, i) => _LeadTile(s.leads[i]),
                      ),
                  ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.s);
  final LeadsState s;

  Future<void> _logout(BuildContext context) async {
    final auth = context.read<AuthBloc>();
    final unsent = s.counts.queued + s.counts.failed;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Log out?'),
        content: Text(unsent == 0
            ? 'All customer data on this phone will be deleted.'
            : '$unsent unsent change(s) will be lost. All customer data will be deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Log out')),
        ],
      ),
    );
    if (ok == true) auth.add(LogoutRequested());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final theme = context.watch<ThemeCubit>();
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('FieldLeads',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: c.text)),
          Text('${s.counts.total} LOCAL', style: TextStyle(color: c.textMuted)),
        ]),
      ),
      if (s.sync.offline) _Badge(Icons.cloud_off, 'Offline', c.warningBg, c.warning),
      PopupMenuButton<ThemeMode>(
        tooltip: 'Theme',
        icon: Icon(switch (theme.state) {
          ThemeMode.system => Icons.brightness_auto,
          ThemeMode.light => Icons.light_mode,
          ThemeMode.dark => Icons.dark_mode,
        }),
        initialValue: theme.state,
        onSelected: theme.select,
        itemBuilder: (_) => const [
          PopupMenuItem(value: ThemeMode.system, child: Text('System')),
          PopupMenuItem(value: ThemeMode.light, child: Text('Light')),
          PopupMenuItem(value: ThemeMode.dark, child: Text('Dark')),
        ],
      ),
      IconButton(
          tooltip: 'Log out', icon: const Icon(Icons.logout), onPressed: () => _logout(context)),
    ]);
  }
}

class _QueueCard extends StatelessWidget {
  const _QueueCard(this.s);
  final LeadsState s;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final n = s.counts;
    final note = s.sync.offline
        ? 'Changes stay saved on this phone and upload when signal returns.'
        : s.sync.message ?? (s.sync.syncing ? 'Syncing now...' : 'Changes upload automatically.');
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: c.banner, borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('SYNC QUEUE', style: TextStyle(color: c.onBanner, letterSpacing: 1)),
        const SizedBox(height: 6),
        Text(
            '${n.queued} queued · ${n.overruled} overruled'
            '${n.failed > 0 ? ' · ${n.failed} failed' : ''}',
            style: TextStyle(color: c.onBanner, fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(note, style: TextStyle(color: c.onBanner)),
        if (s.sync.syncing) ...[const SizedBox(height: 12), const LinearProgressIndicator()],
      ]),
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters(this.s);
  final LeadsState s;

  @override
  Widget build(BuildContext context) {
    final labels = {
      LeadFilter.all: 'All (${s.counts.total})',
      LeadFilter.high: 'High priority',
      LeadFilter.queued: 'Queued (${s.counts.queuedLeads})',
      LeadFilter.overruled: 'Overruled (${s.counts.overruled})',
    };
    return Wrap(spacing: 8, children: [
      for (final entry in labels.entries)
        ChoiceChip(
          label: Text(entry.value),
          selected: s.filter == entry.key,
          onSelected: (_) => context.read<LeadsBloc>().add(FilterChanged(entry.key)),
        ),
    ]);
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.icon, this.label, this.background, this.foreground);
  final IconData icon;
  final String label;
  final Color background, foreground;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(4)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: foreground),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: foreground, fontSize: 13)),
        ]),
      );
}

class _LeadTile extends StatelessWidget {
  const _LeadTile(this.lead);
  final Lead lead;

  void _pickStage(BuildContext context) {
    final bloc = context.read<LeadsBloc>();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final stage in Stage.values)
              ListTile(
                title: Text(stage.label),
                trailing: stage == lead.stage ? const Icon(Icons.check) : null,
                onTap: () {
                  if (stage != lead.stage) bloc.add(StageChanged(lead, stage));
                  Navigator.pop(sheet);
                },
              ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final overruled = lead.overruled;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: overruled != null ? c.danger : c.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _pickStage(context),
          onLongPress: () {
            final bloc = context.read<LeadsBloc>();
            Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => BlocProvider.value(
                        value: bloc, child: LeadDetailsScreen(lead.id))));
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(
                  backgroundColor: c.border,
                  foregroundColor: c.text,
                  child: Text(lead.name.isEmpty ? '?' : lead.name[0])),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(lead.company, style: Theme.of(context).textTheme.titleMedium),
                  Text(
                      '${lead.name} · ${lead.priority.toUpperCase()} · v${lead.version}',
                      style: TextStyle(color: c.textMuted, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    Chip(label: Text(lead.stage.label), visualDensity: VisualDensity.compact),
                    if (lead.pending)
                      _Badge(Icons.schedule, 'Queued', c.warningBg, c.warning)
                    else if (overruled != null)
                      _Badge(Icons.warning_amber, 'Overruled', c.dangerBg, c.danger)
                    else
                      _Badge(Icons.cloud_done, 'Synced', c.successBg, c.success),
                  ]),
                  if (overruled != null) ...[
                    const SizedBox(height: 8),
                    Text('Server stage is ${lead.stage.label}. Your change to '
                        '${overruled.label} was overruled.'),
                    TextButton(
                      onPressed: () =>
                          context.read<LeadsBloc>().add(ConflictDismissed(lead.id)),
                      child: const Text('Got it'),
                    ),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
