import express from 'express';
import jwt from 'jsonwebtoken';
import pg from 'pg';
import { randomBytes, randomUUID, scryptSync, createHash, timingSafeEqual } from 'node:crypto';
import { readFileSync } from 'node:fs';

export const pool = new pg.Pool({ connectionString: process.env.DATABASE_URL });
const SECRET = process.env.JWT_SECRET ?? randomBytes(32).toString('hex');
const STAGES = ['new', 'contacted', 'interested', 'qualified', 'converted', 'lost'];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const sha = (t) => createHash('sha256').update(t).digest('hex');
const hashPassword = (p, salt) => scryptSync(p, salt, 32).toString('hex');

export async function setup() {
  await pool.query(readFileSync(new URL('./schema.sql', import.meta.url), 'utf8'));
  for (const email of ['rep1@field.test', 'rep2@field.test']) {
    const salt = randomUUID();
    await pool.query('INSERT INTO users(email,name,salt,hash) VALUES($1,$2,$3,$4) ON CONFLICT DO NOTHING',
      [email, email.split('@')[0], salt, hashPassword('password123', salt)]);
  }
  await pool.query(`INSERT INTO leads(id,name,company) SELECT i,'Lead '||i,'Company '||i
    FROM generate_series(1,5000) i ON CONFLICT DO NOTHING`);
}

async function issueTokens(userId) {
  const refresh = randomBytes(32).toString('hex');
  await pool.query("INSERT INTO refresh_tokens VALUES($1,$2,now()+interval '30 days')", [sha(refresh), userId]);
  return { accessToken: jwt.sign({ sub: String(userId) }, SECRET, { expiresIn: '15m' }), refreshToken: refresh };
}

// Fails about 1 in 5 requests. Half of write failures happen AFTER the commit.
function chaos(req, res, next) {
  if (process.env.CHAOS === 'off') return next();
  setTimeout(() => {
    const roll = Math.random();
    const isSync = req.path === '/sync';
    if (roll < (isSync ? 0.1 : 0.2)) return res.status(503).json({ error: 'random_failure' });
    if (isSync && roll < 0.2) res.json = () => res.destroy();
    next();
  }, 300 + Math.random() * 1700);
}

function auth(req, res, next) {
  try {
    req.userId = Number(jwt.verify(req.headers.authorization?.slice(7), SECRET).sub);
    next();
  } catch {
    res.status(401).json({ error: 'unauthorized' });
  }
}

async function apply(db, userId, { opId, type, leadId, baseVersion, data = {} }) {
  const { rows: [lead] } = await db.query('SELECT * FROM leads WHERE id=$1 FOR UPDATE', [leadId]);
  if (!lead) return [404, { error: 'lead_not_found' }];
  if (type === 'stage') {
    if (!STAGES.includes(data.stage)) return [400, { error: 'bad_stage' }];
    if (lead.version !== baseVersion) return [409, { error: 'conflict', lead }];
    const { rows: [updated] } = await db.query(
      'UPDATE leads SET stage=$2, version=version+1, updated_at=now() WHERE id=$1 RETURNING *', [leadId, data.stage]);
    return [200, { lead: updated }];
  }
  // Notes and visits are append-only, so there is no version check.
  if (type === 'note' && data.content?.trim()) {
    await db.query('INSERT INTO notes(id,lead_id,user_id,content) VALUES($1,$2,$3,$4)',
      [opId, leadId, userId, data.content]);
    return [200, { id: opId }];
  }
  if (type === 'visit') {
    await db.query('INSERT INTO visits(id,lead_id,user_id,latitude,longitude,note) VALUES($1,$2,$3,$4,$5,$6)',
      [opId, leadId, userId, data.latitude ?? null, data.longitude ?? null, data.note ?? null]);
    return [200, { id: opId }];
  }
  return [400, { error: 'bad_operation' }];
}

export const app = express();
app.use(express.json(), chaos);

app.post('/auth/login', async (req, res) => {
  const { email, password = '' } = req.body ?? {};
  const { rows: [u] } = await pool.query('SELECT * FROM users WHERE email=$1', [email]);
  if (!u || !timingSafeEqual(Buffer.from(u.hash, 'hex'), Buffer.from(hashPassword(String(password), u.salt), 'hex')))
    return res.status(401).json({ error: 'bad_credentials' });
  res.json(await issueTokens(u.id));
});

// Refresh is single use: the old token is deleted and a new pair is issued.
app.post('/auth/refresh', async (req, res) => {
  const { rows: [t] } = await pool.query(
    'DELETE FROM refresh_tokens WHERE token_hash=$1 AND expires_at>now() RETURNING user_id',
    [sha(String(req.body?.refreshToken))]);
  if (!t) return res.status(401).json({ error: 'bad_refresh' });
  res.json(await issueTokens(t.user_id));
});

app.post('/auth/logout', async (req, res) => {
  await pool.query('DELETE FROM refresh_tokens WHERE token_hash=$1', [sha(String(req.body?.refreshToken))]);
  res.json({ ok: true });
});

app.get('/leads', auth, async (req, res) => {
  const after = Number(req.query.after) || 0;
  const limit = Math.min(Math.max(Number(req.query.limit) || 100, 1), 500);
  const { rows } = await pool.query('SELECT * FROM leads WHERE id>$1 ORDER BY id LIMIT $2', [after, limit]);
  res.json({ leads: rows, next: rows.length === limit ? rows.at(-1).id : null });
});

app.post('/sync', auth, async (req, res) => {
  const op = req.body ?? {};
  if (!UUID.test(op.opId) || !Number.isInteger(op.leadId)) return res.status(400).json({ error: 'bad_request' });
  const db = await pool.connect();
  try {
    await db.query('BEGIN');
    // Claim the op id first: a concurrent duplicate waits here until we commit.
    const claim = await db.query('INSERT INTO operations(op_id,user_id) VALUES($1,$2) ON CONFLICT DO NOTHING',
      [op.opId, req.userId]);
    let status, result;
    if (claim.rowCount === 0) {
      const { rows: [old] } = await db.query('SELECT * FROM operations WHERE op_id=$1 AND user_id=$2',
        [op.opId, req.userId]);
      [status, result] = old ? [old.status, old.result] : [403, { error: 'foreign_operation' }];
    } else {
      [status, result] = await apply(db, req.userId, op);
      await db.query('UPDATE operations SET status=$2, result=$3 WHERE op_id=$1', [op.opId, status, result]);
    }
    await db.query('COMMIT');
    res.status(status).json(result);
  } catch (e) {
    await db.query('ROLLBACK');
    console.error(e);
    res.status(500).json({ error: 'server_error' });
  } finally {
    db.release();
  }
});
