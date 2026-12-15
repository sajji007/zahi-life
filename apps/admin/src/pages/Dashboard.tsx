import { useCallback } from 'react';
import type { AdminData } from '../lib/data';
import { useAsync } from '../components/useAsync';

export function Dashboard({ data }: { data: AdminData }) {
  const { value: s, error } = useAsync(useCallback(() => data.stats(), [data]));
  if (error) return <p className="error">{error}</p>;
  if (!s) return <p>Loading…</p>;
  const tile = (label: string, v: number | string | null, hint?: string) => (
    <div className="card">
      <div className="muted">{label}</div>
      <div className="stat">{v ?? '—'}</div>
      {hint && <div className="muted">{hint}</div>}
    </div>
  );
  return (
    <>
      <h2>Overview</h2>
      <div className="grid">
        {tile('Feature flags on', `${s.flagsOn} / ${s.flagsTotal}`)}
        {tile('Active announcements', s.activeAnnouncements)}
        {tile('Verified purchases', s.verifiedPurchases, s.verifiedPurchases === null ? 'Needs the purchase check on the server' : undefined)}
        {tile('Online command help today', s.aiRequestsToday, s.aiRequestsToday === null ? 'Off until the AI proxy is set up' : undefined)}
      </div>
      <p className="muted">Only totals are shown. There are no per-user records here, by design.</p>
    </>
  );
}
