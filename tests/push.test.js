import { mkdtemp, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { loadServiceAccount } from '../src/services/gateways/push.js';

const account = { type: 'service_account', project_id: 'demo', client_email: 'a@demo.iam.gserviceaccount.com' };

describe('loadServiceAccount', () => {
  it('đọc JSON dán thẳng vào biến môi trường', async () => {
    expect(await loadServiceAccount({ FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify(account) })).toEqual(account);
  });

  it('đọc bản base64 của JSON', async () => {
    const b64 = Buffer.from(JSON.stringify(account)).toString('base64');
    expect(await loadServiceAccount({ FIREBASE_SERVICE_ACCOUNT_JSON: b64 })).toEqual(account);
  });

  it('không có biến JSON thì đọc file', async () => {
    const dir = await mkdtemp(join(tmpdir(), 'fcm-'));
    const file = join(dir, 'sa.json');
    await writeFile(file, JSON.stringify(account));
    expect(await loadServiceAccount({ FIREBASE_SERVICE_ACCOUNT_PATH: file })).toEqual(account);
  });
});
