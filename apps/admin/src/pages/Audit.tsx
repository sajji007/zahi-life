import { useCallback } from 'react';
import type { AdminData } from '../lib/data';
import { useAsync } from '../components/useAsync';

export function Audit({ data }: { data: AdminData }) {
  const { value: log, error } = useAsync(useCallback(() => data.listAudit(), [data]));
  if (!log) return error ? <p className="error">{error}</p> : <p>Loading…</p>;
  return (
    <>
      <h2>Audit log</h2>
      <p className="muted">Every admin change is recorded on the server and cannot be edited from this panel.</p>
      <div className="card">
        {log.length === 0 ? <p className="muted">Nothing recorded yet.</p> : (
          <table>
            <thead><tr><th>When</th><th>Who</th><th>What</th><th>Details</th></tr></thead>
            <tbody>
              {log.map((e) => (
                <tr key={e.id}><td>{new Date(e.at).toLocaleString()}</td><td>{e.actor}</td><td>{e.action}</td><td>{e.target}</td></tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </>
  );
}
