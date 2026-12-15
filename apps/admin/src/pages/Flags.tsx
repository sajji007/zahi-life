import { useCallback, useState } from 'react';
import type { AdminData } from '../lib/data';
import { FLAG_DEFS, remoteDocument, type FlagRow } from '../lib/flags';
import { useAsync } from '../components/useAsync';

export function Flags({ data, canEdit }: { data: AdminData; canEdit: boolean }) {
  const { value: rows, error, reload, setError } = useAsync(useCallback(() => data.listFlags(), [data]));
  const [pending, setPending] = useState<FlagRow | null>(null);
  if (!rows) return error ? <p className="error">{error}</p> : <p>Loading…</p>;
  const label = (k: string) => FLAG_DEFS.find((f) => f.key === k)?.label ?? k;

  async function save(row: FlagRow) {
    try {
      await data.saveFlag(row);
      setPending(null);
      await reload();
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    }
  }

  return (
    <>
      <h2>Feature flags</h2>
      <p className="muted">The app only accepts known flags as on/off values, checks them, and keeps working with its own defaults if the server cannot be reached. Flags never send code to the app. The password vault is locked off.</p>
      {error && <p className="error" role="alert">{error}</p>}
      <div className="card">
        <table>
          <thead><tr><th>Feature</th><th>State</th><th>Rollout</th><th>Min version</th><th /></tr></thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.key}>
                <td>{label(r.key)}<div className="muted">{r.key}</div></td>
                <td><span className={r.enabled ? 'tag on' : 'tag'}>{r.enabled ? 'On' : 'Off'}</span></td>
                <td>{r.rollout_percent}%</td>
                <td>{r.min_app_version ?? 'Any'}</td>
                <td>{canEdit && <button className="secondary" onClick={() => setPending({ ...r })}>Change</button>}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {pending && (
        <div className="card" role="dialog" aria-label={`Change ${label(pending.key)}`}>
          <h3>{label(pending.key)}</h3>
          <label className="row"><input type="checkbox" checked={pending.enabled} onChange={(e) => setPending({ ...pending, enabled: e.target.checked })} /> On</label>
          <label htmlFor="rollout">Rollout percent</label>
          <input id="rollout" type="number" min={0} max={100} value={pending.rollout_percent} onChange={(e) => setPending({ ...pending, rollout_percent: Number(e.target.value) })} />
          <label htmlFor="minv">Minimum app version (optional, like 1.2.0)</label>
          <input id="minv" value={pending.min_app_version ?? ''} onChange={(e) => setPending({ ...pending, min_app_version: e.target.value.trim() || null })} />
          <label htmlFor="note">Note (optional)</label>
          <input id="note" value={pending.note ?? ''} onChange={(e) => setPending({ ...pending, note: e.target.value || null })} />
          <div className="row" style={{ marginTop: 12 }}>
            <button onClick={() => void save(pending)}>Save</button>
            <button className="secondary" onClick={() => setPending(null)}>Cancel</button>
          </div>
        </div>
      )}
      <details className="card">
        <summary>Document the app receives</summary>
        <pre>{JSON.stringify(remoteDocument(rows), null, 2)}</pre>
      </details>
    </>
  );
}
