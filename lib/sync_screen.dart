import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'leads_bloc.dart';

class SyncScreen extends StatelessWidget {
  const SyncScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Sync Center')),
        body: BlocBuilder<LeadsBloc, LeadsState>(
          builder: (context, _) => FutureBuilder(
            future: context.read<LeadsBloc>().operations(),
            builder: (context, snap) {
              if (snap.hasError) return const Center(child: Text('Could not read the queue.'));
              final ops = snap.data;
              if (ops == null) return const Center(child: CircularProgressIndicator());
              if (ops.isEmpty) return const Center(child: Text('No changes waiting.'));
              return ListView.builder(
                itemCount: ops.length,
                itemBuilder: (_, i) => ListTile(
                  leading: Icon(ops[i]['type'] == 'note' ? Icons.notes : Icons.flag),
                  title: Text('${ops[i]['company']}'),
                  subtitle: Text(ops[i]['type'] == 'note'
                      ? 'Note saved on this phone, waiting to sync'
                      : 'Stage change saved on this phone, waiting to sync'),
                ),
              );
            },
          ),
        ),
      );
}
