CREATE TABLE IF NOT EXISTS users(id serial PRIMARY KEY, email text UNIQUE, name text, salt text, hash text);
CREATE TABLE IF NOT EXISTS refresh_tokens(token_hash text PRIMARY KEY, user_id int REFERENCES users, expires_at timestamptz);
CREATE TABLE IF NOT EXISTS leads(id int PRIMARY KEY, name text, company text, stage text NOT NULL DEFAULT 'new',
  priority text NOT NULL DEFAULT 'medium', version int NOT NULL DEFAULT 1, updated_at timestamptz NOT NULL DEFAULT now());
CREATE TABLE IF NOT EXISTS notes(id uuid PRIMARY KEY, lead_id int REFERENCES leads, user_id int REFERENCES users,
  content text NOT NULL, created_at timestamptz NOT NULL DEFAULT now());
CREATE TABLE IF NOT EXISTS visits(id uuid PRIMARY KEY, lead_id int REFERENCES leads, user_id int REFERENCES users,
  latitude float8, longitude float8, note text, created_at timestamptz NOT NULL DEFAULT now());
CREATE TABLE IF NOT EXISTS operations(op_id uuid PRIMARY KEY, user_id int, status int, result jsonb);
