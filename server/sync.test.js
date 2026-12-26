import test from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
process.env.CHAOS = 'off';
const { app, setup, pool } = await import('./app.js');

test('duplicates, conflicts and notes', async () => {
  await setup();
  const server = app.listen(0);
  const base = `http://localhost:${server.address().port}`;
  const post = async (path, body, token) => {
    const r = await fetch(base + path, { method: 'POST', body: JSON.stringify(body),
      headers: { 'content-type': 'application/json', authorization: `Bearer ${token}` } });
    return { status: r.status, body: await r.json() };
  };
  const { body: { accessToken } } = await post('/auth/login', { email: 'rep1@field.test', password: 'password123' });
  const { rows: [lead] } = await pool.query('SELECT * FROM leads WHERE id=1');
  const op = { opId: randomUUID(), type: 'stage', leadId: 1, baseVersion: lead.version, data: { stage: 'contacted' } };

  const [a, b] = await Promise.all([post('/sync', op, accessToken), post('/sync', op, accessToken)]);
  assert.deepEqual([a.status, b.status], [200, 200]);
  assert.equal(a.body.lead.version, lead.version + 1);
  assert.equal(b.body.lead.version, lead.version + 1);

  const stale = await post('/sync', { ...op, opId: randomUUID() }, accessToken);
  assert.equal(stale.status, 409);

  const note = { opId: randomUUID(), type: 'note', leadId: 1, data: { content: 'Call Monday' } };
  await post('/sync', note, accessToken);
  await post('/sync', note, accessToken);
  const { rows } = await pool.query('SELECT * FROM notes WHERE id=$1', [note.opId]);
  assert.equal(rows.length, 1);
  server.close();
  await pool.end();
});
