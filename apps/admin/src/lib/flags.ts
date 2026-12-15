import { z } from 'zod';
import contract from '../../../../packages/shared_contracts/feature_flags.json';

export interface FlagDef {
  key: string;
  default: boolean;
  label: string;
  group: string;
}

export const FLAG_DEFS: FlagDef[] = contract.flags;
export const LOCKED_KEYS = new Set(contract.locked.map((l) => l.key));
const KNOWN = new Set(FLAG_DEFS.map((f) => f.key));

export const flagRowSchema = z.object({
  key: z.string().refine((k) => KNOWN.has(k), 'Unknown flag'),
  enabled: z.boolean(),
  rollout_percent: z.number().int().min(0).max(100),
  min_app_version: z
    .string()
    .regex(/^\d+\.\d+\.\d+$/, 'Use a version like 1.2.0')
    .nullable(),
  note: z.string().max(500).nullable(),
});

export type FlagRow = z.infer<typeof flagRowSchema>;

export function defaultFlagRows(): FlagRow[] {
  return FLAG_DEFS.map((f) => ({ key: f.key, enabled: f.default, rollout_percent: 100, min_app_version: null, note: null }));
}

/** The flat document the app reads: known keys only, booleans only. */
export function remoteDocument(rows: FlagRow[]): Record<string, boolean> {
  const out: Record<string, boolean> = {};
  for (const r of rows) {
    if (KNOWN.has(r.key) && !LOCKED_KEYS.has(r.key)) out[r.key] = r.enabled;
  }
  return out;
}

export function validateFlagRow(row: unknown): { ok: true; row: FlagRow } | { ok: false; error: string } {
  if (row && typeof row === 'object' && LOCKED_KEYS.has((row as { key?: string }).key ?? '')) {
    return { ok: false, error: 'This flag is locked and cannot be changed remotely.' };
  }
  const r = flagRowSchema.safeParse(row);
  return r.success ? { ok: true, row: r.data } : { ok: false, error: r.error.issues.map((i) => i.message).join(', ') };
}
