part of 'leads_bloc.dart';

class LeadsState {
  const LeadsState({
    this.leads = const [],
    this.query = '',
    this.filter = LeadFilter.all,
    this.limit = 50,
    this.counts = const Counts(),
    this.sync = const SyncStatus(),
    this.loading = true,
    this.error,
  });
  final List<Lead> leads;
  final String query;
  final LeadFilter filter;
  final int limit;
  final Counts counts;
  final SyncStatus sync;
  final bool loading;
  final String? error;
}
