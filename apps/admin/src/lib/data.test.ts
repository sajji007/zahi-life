import { beforeEach, describe, expect, it } from 'vitest';
import { DemoData, validateAnnouncement } from './data';

class MemoryStorage implements Storage {
  private m = new Map<string, string>();
  get length() { return this.m.size; }
  clear() { this.m.clear(); }
  getItem(k: string) { return this.m.get(k) ?? null; }
  key(i: number) { return [...this.m.keys()][i] ?? null; }
  removeItem(k: string) { this.m.delete(k); }
  setItem(k: string, v: string) { this.m.set(k, v); }
}

describe('demo data permissions', () => {
  let d: DemoData;
  beforeEach(() => { d = new DemoData(new MemoryStorage()); });

  it('a support user cannot change flags, plans or admins', async () => {
    await d.signIn('s@example.com', 'password1', 'support');
    const flags = await d.listFlags();
    await expect(d.saveFlag({ ...flags[0], enabled: false })).rejects.toThrow(/permission/);
    await expect(d.savePlan({ id: 'premium', productId: 'zahi_life_premium_monthly', priceMinor: 1, period: 'month', adFree: true, documentLimit: null })).rejects.toThrow(/permission/);
    await expect(d.setAdminRole('x@example.com', 'admin')).rejects.toThrow(/permission/);
  });

  it('an admin change is saved and audited', async () => {
    await d.signIn('a@example.com', 'password1', 'super_admin');
    const ads = (await d.listFlags()).find((f) => f.key === 'ads')!;
    await d.saveFlag({ ...ads, enabled: true, rollout_percent: 10 });
    expect((await d.listFlags()).find((f) => f.key === 'ads')!.enabled).toBe(true);
    const log = await d.listAudit();
    expect(log[0].action).toBe('flag_updated');
  });

  it('a super admin cannot change their own role', async () => {
    await d.signIn('a@example.com', 'password1', 'super_admin');
    await expect(d.setAdminRole('a@example.com', null)).rejects.toThrow(/own role/);
  });

  it('signed out means no access', async () => {
    await expect(d.listFlags()).rejects.toThrow(/permission/);
  });

  it('announcements are plain text and checked', () => {
    const base = { id: '', title: 'Hi', body: 'Update ready', language: 'ur', active: true, starts_at: null, ends_at: null };
    expect(validateAnnouncement(base)).toBeNull();
    expect(validateAnnouncement({ ...base, body: '<script>x</script>' })).not.toBeNull();
    expect(validateAnnouncement({ ...base, language: 'xx' })).not.toBeNull();
    expect(validateAnnouncement({ ...base, title: '' })).not.toBeNull();
  });
});
