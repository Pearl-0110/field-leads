import 'dart:async';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'db.dart';
import 'lead.dart';
import 'sync_service.dart';

part 'leads_event.dart';
part 'leads_state.dart';

class LeadsBloc extends Bloc<LeadsEvent, LeadsState> {
  LeadsBloc(this._db, this._sync) : super(const LeadsState()) {
    // sequential: events never overtake each other.
    on<LeadsEvent>(_onEvent, transformer: sequential());
    _subscription = _sync.status.listen((s) => add(SyncUpdated(s)));
    _sync.start();
  }
  final LeadsDb _db;
  final SyncService _sync;
  late final StreamSubscription<SyncStatus> _subscription;

  Future<List<Map<String, Object?>>> notes(int leadId) => _db.notes(leadId);
  Future<List<Map<String, Object?>>> operations() => _db.operations();

  Future<void> _onEvent(LeadsEvent event, Emitter<LeadsState> emit) async {
    var query = state.query;
    var limit = state.limit;
    var filter = state.filter;
    var sync = state.sync;
    try {
      switch (event) {
        case LeadsStarted():
          break;
        case SearchChanged():
          query = event.query;
          limit = 50;
        case FilterChanged():
          filter = event.filter;
          limit = 50;
        case MoreRequested():
          if (event.loaded != state.leads.length || event.loaded < limit) return;
          limit += 50;
        case StageChanged():
          await _db.changeStage(event.lead, event.stage);
          _sync.sync(); // not awaited: the screen updates from local data first
        case NoteAdded():
          await _db.addNote(event.leadId, event.content);
          _sync.sync();
        case ConflictDismissed():
          await _db.dismissConflict(event.leadId);
        case RefreshRequested():
          _sync.sync(pull: true);
        case SyncUpdated():
          sync = event.status;
      }
      emit(LeadsState(
        leads: await _db.leads(query, limit, filter),
        query: query,
        filter: filter,
        limit: limit,
        counts: await _db.counts(),
        sync: sync,
        loading: false,
      ));
    } catch (e) {
      emit(LeadsState(
        leads: state.leads,
        query: query,
        filter: filter,
        limit: limit,
        counts: state.counts,
        sync: sync,
        loading: false,
        error: 'Could not read or save leads: $e',
      ));
    }
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
