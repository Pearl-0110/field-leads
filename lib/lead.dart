/// `wire` is the exact value the server and the local database use.
enum Stage {
  fresh('new', 'New'),
  contacted('contacted', 'Contacted'),
  interested('interested', 'Interested'),
  qualified('qualified', 'Qualified'),
  converted('converted', 'Converted'),
  lost('lost', 'Lost');

  const Stage(this.wire, this.label);
  final String wire, label;

  static Stage fromWire(String value) => values.firstWhere((s) => s.wire == value);
}

class Lead {
  const Lead(this.id, this.name, this.company, this.stage, this.version, this.pending,
      this.priority, this.overruled);

  factory Lead.fromMap(Map<String, Object?> m) => Lead(
        m['id'] as int,
        m['name'] as String,
        m['company'] as String,
        Stage.fromWire(m['stage'] as String),
        m['version'] as int,
        m['pending'] == 1,
        m['priority'] as String,
        m['conflict'] == null ? null : Stage.fromWire(m['conflict'] as String),
      );

  final int id, version;
  final String name, company, priority;
  final Stage stage;
  final bool pending;

  /// The stage the rep chose offline, if the server rejected it.
  final Stage? overruled;
}
