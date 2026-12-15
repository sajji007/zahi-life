import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { defaultFlagRows, validateFlagRow, type FlagRow } from './flags';
import { DEFAULT_PLANS, planSchema, type PlanRow } from './plans';
import { can, isRole, type Permission, type Role } from './roles';

export interface AdminUser {
  id: string;
  email: string;
  role: Role;
  /** True once the session has passed a second factor (TOTP). */
  mfa: boolean;
}

export interface Announcement {
  id: string;
  title: string;
  body: string;
  language: string;
  active: boolean;
  starts_at: string | null;
  ends_at: string | null;
}

export interface AuditEntry {
  id: string;
  at: string;
  actor: string;
  action: string;
  target: string;
}

export interface Stats {
  flagsOn: number;
  flagsTotal: number;
  activeAnnouncements: number;
  verifiedPurchases: number | null;
  aiRequestsToday: number | null;
}

export type SignInResult = { status: 'ok' } | { status: 'mfa_required' } | { status: 'error'; message: string };

export interface AdminData {
  readonly mode: 'demo' | 'supabase';
  current(): Promise<AdminUser | null>;
  signIn(email: string, password: string, demoRole?: Role): Promise<SignInResult>;
  verifyMfa(code: string): Promise<SignInResult>;
  signOut(): Promise<void>;
  listFlags(): Promise<FlagRow[]>;
  saveFlag(row: FlagRow): Promise<void>;
  listPlans(): Promise<PlanRow[]>;
  savePlan(row: PlanRow): Promise<void>;
  listAnnouncements(): Promise<Announcement[]>;
  saveAnnouncement(a: Announcement): Promise<void>;
  deleteAnnouncement(id: string): Promise<void>;
  listAdmins(): Promise<{ email: string; role: Role }[]>;
  setAdminRole(email: string, role: Role | null): Promise<void>;
  listAudit(): Promise<AuditEntry[]>;
  stats(): Promise<Stats>;
}

export class PermissionError extends Error {
  constructor(permission: Permission) {
    super(`You do not have permission for this (${permission}).`);
  }
}

function newId(): string {
  return crypto.randomUUID();
}

const ANNOUNCEMENT_LANGS = new Set(['en', 'ur', 'ar', 'hi', 'tr', 'es', 'fr', 'bn']);

export function validateAnnouncement(a: Announcement): string | null {
  if (!a.title.trim() || a.title.length > 120) return 'Title is required (up to 120 characters).';
  if (!a.body.trim() || a.body.length > 1000) return 'Message is required (up to 1000 characters).';
  if (!ANNOUNCEMENT_LANGS.has(a.language)) return 'Unknown language.';
  if (/<\s*script|javascript:/i.test(a.title + a.body)) return 'Plain text only.';
  if (a.starts_at && a.ends_at && a.starts_at > a.ends_at) return 'The end must be after the start.';
  return null;
}

/**
 * Demo mode: everything lives in this browser's localStorage. It exists so the
 * panel can be tried without a backend, and so the role rules can be tested.
 * It is clearly labelled in the UI and holds no real data.
 */
export class DemoData implements AdminData {
  readonly mode = 'demo' as const;
  private storage: Storage;
  constructor(storage: Storage = localStorage) {
    this.storage = storage;
  }
  private read<T>(key: string, fallback: T): T {
    try {
      const raw = this.storage.getItem(`zl_admin_demo_${key}`);
      return raw ? (JSON.parse(raw) as T) : fallback;
    } catch {
      return fallback;
    }
  }
  private write(key: string, value: unknown) {
    this.storage.setItem(`zl_admin_demo_${key}`, JSON.stringify(value));
  }
  private async require(p: Permission): Promise<AdminUser> {
    const me = await this.current();
    if (!me || !can(me.role, p)) throw new PermissionError(p);
    return me;
  }
  private audit(actor: string, action: string, target: string) {
    const log = this.read<AuditEntry[]>('audit', []);
    log.unshift({ id: newId(), at: new Date().toISOString(), actor, action, target });
    this.write('audit', log.slice(0, 500));
  }

  async current() {
    return this.read<AdminUser | null>('session', null);
  }
  async signIn(email: string, password: string, demoRole: Role = 'super_admin'): Promise<SignInResult> {
    if (!email.includes('@') || password.length < 8) return { status: 'error', message: 'Enter an email and a password of at least 8 characters.' };
    this.write('session', { id: 'demo', email, role: demoRole, mfa: true } satisfies AdminUser);
    this.audit(email, 'sign_in', 'demo');
    return { status: 'ok' };
  }
  async verifyMfa(): Promise<SignInResult> {
    return { status: 'ok' };
  }
  async signOut() {
    this.storage.removeItem('zl_admin_demo_session');
  }
  async listFlags() {
    await this.require('flags.view');
    const saved = this.read<FlagRow[]>('flags', []);
    return defaultFlagRows().map((d) => saved.find((s) => s.key === d.key) ?? d);
  }
  async saveFlag(row: FlagRow) {
    const me = await this.require('flags.edit');
    const v = validateFlagRow(row);
    if (!v.ok) throw new Error(v.error);
    const rows = (await this.listFlags()).map((r) => (r.key === row.key ? v.row : r));
    this.write('flags', rows);
    this.audit(me.email, 'flag_updated', `${row.key}=${row.enabled} (${row.rollout_percent}%)`);
  }
  async listPlans() {
    await this.require('plans.view');
    return this.read<PlanRow[]>('plans', DEFAULT_PLANS);
  }
  async savePlan(row: PlanRow) {
    const me = await this.require('plans.edit');
    const parsed = planSchema.parse(row);
    this.write('plans', (await this.listPlans()).map((p) => (p.id === parsed.id ? parsed : p)));
    this.audit(me.email, 'plan_updated', `${parsed.id} ${parsed.priceMinor}`);
  }
  async listAnnouncements() {
    await this.require('announcements.view');
    return this.read<Announcement[]>('announcements', []);
  }
  async saveAnnouncement(a: Announcement) {
    const me = await this.require('announcements.edit');
    const err = validateAnnouncement(a);
    if (err) throw new Error(err);
    const list = await this.listAnnouncements();
    const item = { ...a, id: a.id || newId() };
    this.write('announcements', list.some((x) => x.id === item.id) ? list.map((x) => (x.id === item.id ? item : x)) : [item, ...list]);
    this.audit(me.email, 'announcement_saved', item.title);
  }
  async deleteAnnouncement(id: string) {
    const me = await this.require('announcements.edit');
    this.write('announcements', (await this.listAnnouncements()).filter((x) => x.id !== id));
    this.audit(me.email, 'announcement_deleted', id);
  }
  async listAdmins() {
    await this.require('admins.view');
    const me = (await this.current())!;
    const others = this.read<{ email: string; role: Role }[]>('admins', []);
    return [{ email: me.email, role: me.role }, ...others.filter((o) => o.email !== me.email)];
  }
  async setAdminRole(email: string, role: Role | null) {
    const me = await this.require('admins.edit');
    if (email === me.email) throw new Error('You cannot change your own role.');
    if (role !== null && !isRole(role)) throw new Error('Unknown role.');
    const others = this.read<{ email: string; role: Role }[]>('admins', []).filter((o) => o.email !== email);
    this.write('admins', role ? [...others, { email, role }] : others);
    this.audit(me.email, role ? 'admin_role_set' : 'admin_removed', `${email} ${role ?? ''}`.trim());
  }
  async listAudit() {
    await this.require('audit.view');
    return this.read<AuditEntry[]>('audit', []);
  }
  async stats(): Promise<Stats> {
    await this.require('dashboard.view');
    const me = (await this.current())!;
    const flags = can(me.role, 'flags.view') ? await this.listFlags() : defaultFlagRows();
    const anns = can(me.role, 'announcements.view') ? await this.listAnnouncements() : [];
    return {
      flagsOn: flags.filter((f) => f.enabled).length,
      flagsTotal: flags.length,
      activeAnnouncements: anns.filter((a) => a.active).length,
      verifiedPurchases: null,
      aiRequestsToday: null,
    };
  }
}

/**
 * Supabase mode. The browser uses only the public anon key. Every table is
 * protected by Row Level Security that checks admin_users and requires a
 * second factor (aal2) for writes; see backend/supabase/migrations.
 */
export class SupabaseData implements AdminData {
  readonly mode = 'supabase' as const;
  private sb: SupabaseClient;
  constructor(url: string, anonKey: string) {
    this.sb = createClient(url, anonKey, { auth: { persistSession: true, autoRefreshToken: true } });
  }
  private async aal(): Promise<boolean> {
    const { data } = await this.sb.auth.mfa.getAuthenticatorAssuranceLevel();
    return data?.currentLevel === 'aal2';
  }
  async current(): Promise<AdminUser | null> {
    const { data } = await this.sb.auth.getUser();
    const user = data.user;
    if (!user) return null;
    const { data: row } = await this.sb.from('admin_users').select('role').eq('user_id', user.id).maybeSingle();
    if (!row || !isRole(row.role)) return null;
    return { id: user.id, email: user.email ?? '', role: row.role, mfa: await this.aal() };
  }
  async signIn(email: string, password: string): Promise<SignInResult> {
    const { error } = await this.sb.auth.signInWithPassword({ email, password });
    if (error) return { status: 'error', message: 'Sign-in failed. Check the email and password.' };
    if (await this.aal()) return { status: 'ok' };
    return { status: 'mfa_required' };
  }
  async verifyMfa(code: string): Promise<SignInResult> {
    const { data: factors } = await this.sb.auth.mfa.listFactors();
    const totp = factors?.totp?.[0];
    if (!totp) return { status: 'error', message: 'Set up an authenticator app for this admin account first.' };
    const { data: ch, error: chErr } = await this.sb.auth.mfa.challenge({ factorId: totp.id });
    if (chErr || !ch) return { status: 'error', message: 'Could not start the check. Try again.' };
    const { error } = await this.sb.auth.mfa.verify({ factorId: totp.id, challengeId: ch.id, code });
    return error ? { status: 'error', message: 'That code did not work.' } : { status: 'ok' };
  }
  async signOut() {
    await this.sb.auth.signOut();
  }
  private check<T>(res: { data: T | null; error: { message: string } | null }): T {
    if (res.error) throw new Error(res.error.message);
    return res.data as T;
  }
  async listFlags() {
    const rows = this.check(await this.sb.from('feature_flags').select('key, enabled, rollout_percent, min_app_version, note')) as FlagRow[];
    return defaultFlagRows().map((d) => rows.find((r) => r.key === d.key) ?? d);
  }
  async saveFlag(row: FlagRow) {
    const v = validateFlagRow(row);
    if (!v.ok) throw new Error(v.error);
    this.check(await this.sb.from('feature_flags').upsert(v.row));
  }
  async listPlans() {
    const rows = this.check(await this.sb.from('plans_config').select('id, product_id, price_minor, period, ad_free, document_limit')) as {
      id: PlanRow['id']; product_id: string | null; price_minor: number; period: PlanRow['period']; ad_free: boolean; document_limit: number | null;
    }[];
    if (!rows.length) return DEFAULT_PLANS;
    return rows.map((r) => ({ id: r.id, productId: r.product_id, priceMinor: r.price_minor, period: r.period, adFree: r.ad_free, documentLimit: r.document_limit }));
  }
  async savePlan(row: PlanRow) {
    const p = planSchema.parse(row);
    this.check(await this.sb.from('plans_config').upsert({ id: p.id, product_id: p.productId, price_minor: p.priceMinor, period: p.period, ad_free: p.adFree, document_limit: p.documentLimit }));
  }
  async listAnnouncements() {
    return this.check(await this.sb.from('announcements').select('id, title, body, language, active, starts_at, ends_at').order('created_at', { ascending: false })) as Announcement[];
  }
  async saveAnnouncement(a: Announcement) {
    const err = validateAnnouncement(a);
    if (err) throw new Error(err);
    this.check(await this.sb.from('announcements').upsert({ ...a, id: a.id || newId() }));
  }
  async deleteAnnouncement(id: string) {
    this.check(await this.sb.from('announcements').delete().eq('id', id));
  }
  async listAdmins() {
    return this.check(await this.sb.from('admin_users_view').select('email, role')) as { email: string; role: Role }[];
  }
  async setAdminRole(email: string, role: Role | null) {
    this.check(await this.sb.rpc('set_admin_role', { target_email: email, new_role: role }));
  }
  async listAudit() {
    return this.check(await this.sb.from('admin_audit_log').select('id, at, actor, action, target').order('at', { ascending: false }).limit(200)) as AuditEntry[];
  }
  async stats(): Promise<Stats> {
    return this.check(await this.sb.rpc('admin_stats')) as Stats;
  }
}

export function createData(): AdminData {
  const url = import.meta.env.VITE_SUPABASE_URL as string | undefined;
  const key = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined;
  return url && key ? new SupabaseData(url, key) : new DemoData();
}
