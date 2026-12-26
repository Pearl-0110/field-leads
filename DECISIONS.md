# Field Leads: Decisions

## Contradictions in the requirements

### 1. "Offline stage changes must never be lost" vs "the server's stage wins"
- **Options:** (a) force the rep's stage onto the server; (b) silently drop it; (c) server wins, but keep and show what the rep chose.
- **Choice:** (c). The rejected stage is saved in `leads.conflict` and shown on the lead.
- **Why:** "Never lost" means the rep never loses knowledge of their work. It cannot mean it always overwrites the server.
- **Current limit:** tapping "Got it" clears that record. There is no permanent conflict history.
- **Would change if:** the business needs an audit trail. I would add a `conflicts` table.

### 2. "Queued changes survive" vs "logout removes all customer data"
- **Options:** (a) block logout until synced; (b) keep the queue after logout; (c) warn with the unsent count, then delete everything if the rep confirms.
- **Choice:** (c).
- **Why:** blocking traps an offline rep, and keeping the queue leaves customer data on the phone. Losing work is then an explicit choice, not a silent one.
- **Would change if:** losing a change is never acceptable. I would block logout until the queue is empty.

## The three questions

### Logging out with changes still waiting
The rep sees how many changes will be lost and can cancel. On confirm, sync stops first, then leads, notes, queue and tokens are deleted.

An expired session is different: it is not a logout, so data is kept. If a different rep then logs in, the data is wiped first.

### Showing an overruled stage change
The lead gets a red border, an "Overruled" badge and a message with both the server stage and the rep's stage. An "Overruled" filter and a count on the sync card make it easy to find.

### Phone clock wrong by several hours
Conflicts are decided by the server's version number, never by device time. Token expiry is checked by the server. Device time is used only to order notes on the phone, so that order could be wrong.

## Technical decisions

### Server: Node, Express, PostgreSQL
- **Options:** Dart Shelf; Node with Express; in-memory or file storage.
- **Choice:** Node with PostgreSQL.
- **Why:** transactions and row locks make duplicate and version checks reliable.
- **Would change if:** one language across app and server is required (Dart Shelf).

### Local database: sqflite
- **Options:** sqflite, Drift, Isar.
- **Choice:** sqflite.
- **Why:** plain SQL, real transactions, simple to explain and migrate.
- **Would change if:** queries or migrations grow enough to need Drift's type safety.

### State management: Bloc
- **Options:** setState, Provider, Bloc.
- **Choice:** Bloc, with events handled one at a time.
- **Why:** local writes and reloads cannot overtake each other.

### Persistent queue (outbox)
- **Choice:** the lead update and its queue row are written in one transaction.
- **Why:** an app kill cannot leave one without the other.

### No change applied twice
- **Options:** compare contents on the server; client-generated operation ID.
- **Choice:** a UUID per operation, reused on every retry. The server stores it in the same transaction as the change and returns the stored result for a repeat.
- **Why:** it covers a response lost after the server committed.
- **Would change if:** the `operations` table grows too large. I would expire old rows.

### Several stage changes on one lead
They are sent in order. After one succeeds, later ones are moved to the new version, so a rep does not conflict with their own edit.

### Notes
Notes are append-only with no version check, so notes from two reps are both kept on the server. **Limit:** the app does not yet download other reps' notes.

### Retry
Network errors and 5xx wait 2, 4, 8 up to 60 seconds and keep queue order. A 409 applies the server's lead. Other 4xx mark the operation failed and keep it. **Limit:** failed operations cannot yet be retried from the app.

### Tokens
Stored with `flutter_secure_storage`. Only one refresh runs at a time, because refresh tokens are single use. **Limit:** if a refresh response is lost, the rep must log in again. Queued changes are kept.

### Seeding 5,000 leads
- **Options:** generate on the phone; ship a database file; download from the server.
- **Choice:** the server seeds them and the app downloads pages of 500.
- **Why:** phone and server share the same IDs and versions.
- **Cost:** the first login needs a network. After that, leads load from the phone.

### Database version 2
Version 1 has no `priority`. Version 2 adds it with `ALTER TABLE`, so nothing is dropped. `test/db_upgrade_test.dart` creates a version 1 database with an unsent change, upgrades it and checks the change is still there.

## Not finished
- Background sync while the app is closed (sync runs only while the app is running)
- GPS visit screen in the app (the server accepts visits)
- Lead photos
- Notifications and opening a lead from them
- Crash reporting
- Largest-font layout testing
- Sync queue tests, end-to-end test and CI
