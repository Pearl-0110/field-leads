\# Field Leads



\## Server

Needs Node.js and PostgreSQL with an empty database `fieldleads`.



```powershell

cd server

npm install

$env:DATABASE\_URL="postgres://postgres:YOUR\_PASSWORD@localhost:5432/fieldleads"

npm start

```



\## App on a USB Android phone

```powershell

adb reverse tcp:3000 tcp:3000

flutter run --dart-define=API\_URL=http://127.0.0.1:3000

```



Login: `rep1@field.test` / `password123`



The release APK connects to 127.0.0.1:3000, so it needs the server running

and `adb reverse`. Unfinished items are listed in DECISIONS.md.

