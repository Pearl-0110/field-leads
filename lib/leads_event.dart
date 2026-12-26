part of 'leads_bloc.dart';

sealed class LeadsEvent {}

class LeadsStarted extends LeadsEvent {}

class SearchChanged extends LeadsEvent {
  SearchChanged(this.query);
  final String query;
}

class FilterChanged extends LeadsEvent {
  FilterChanged(this.filter);
  final LeadFilter filter;
}

class MoreRequested extends LeadsEvent {
  MoreRequested(this.loaded);
  final int loaded;
}

class StageChanged extends LeadsEvent {
  StageChanged(this.lead, this.stage);
  final Lead lead;
  final Stage stage;
}

class ConflictDismissed extends LeadsEvent {
  ConflictDismissed(this.leadId);
  final int leadId;
}

class RefreshRequested extends LeadsEvent {}

class SyncUpdated extends LeadsEvent {
  SyncUpdated(this.status);
  final SyncStatus status;
}

class NoteAdded extends LeadsEvent {
  NoteAdded(this.leadId, this.content);
  final int leadId;
  final String content;
}