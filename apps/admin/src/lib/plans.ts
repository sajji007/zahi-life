import { z } from 'zod';
import contract from '../../../../packages/shared_contracts/plans.json';

export const planSchema = z.object({
  id: z.enum(['free', 'premium', 'family', 'lifetime']),
  productId: z.string().regex(/^[a-z0-9_.]{3,100}$/).nullable(),
  priceMinor: z.number().int().min(0).max(100_000_000),
  period: z.enum(['month', 'year']).nullable(),
  adFree: z.boolean(),
  documentLimit: z.number().int().min(1).max(100000).nullable(),
});
export type PlanRow = z.infer<typeof planSchema>;

export const DEFAULT_PLANS: PlanRow[] = contract.plans.map((p) => planSchema.parse(p));

export function formatPkr(minor: number): string {
  return `PKR ${(minor / 100).toLocaleString('en-PK', { maximumFractionDigits: 2 })}`;
}
