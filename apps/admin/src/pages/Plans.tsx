import { useCallback, useState } from 'react';
import type { AdminData } from '../lib/data';
import { formatPkr, type PlanRow } from '../lib/plans';
import { useAsync } from '../components/useAsync';

export function Plans({ data, canEdit }: { data: AdminData; canEdit: boolean }) {
  const { value: plans, error, reload, setError } = useAsync(useCallback(() => data.listPlans(), [data]));
  const [edit, setEdit] = useState<PlanRow | null>(null);
  if (!plans) return error ? <p className="error">{error}</p> : <p>Loading…</p>;

  async function save() {
    if (!edit) return;
    try {
      await data.savePlan(edit);
      setEdit(null);
      await reload();
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Check the values.');
    }
  }

  return (
    <>
      <h2>Plans & prices</h2>
      <p className="muted">These are display defaults. Google Play decides the real price the user pays, and the product IDs must match products in Play Console. Paid plans stay closed in the app until the billing flag is on.</p>
      {error && <p className="error" role="alert">{error}</p>}
      <div className="card">
        <table>
          <thead><tr><th>Plan</th><th>Play product</th><th>Price</th><th>Ad-free</th><th>Document limit</th><th /></tr></thead>
          <tbody>
            {plans.map((p) => (
              <tr key={p.id}>
                <td>{p.id}</td>
                <td>{p.productId ?? '—'}</td>
                <td>{formatPkr(p.priceMinor)}{p.period ? ` / ${p.period}` : p.productId ? ' once' : ''}</td>
                <td>{p.adFree ? 'Yes' : 'No'}</td>
                <td>{p.documentLimit ?? 'Unlimited'}</td>
                <td>{canEdit && p.id !== 'free' && <button className="secondary" onClick={() => setEdit({ ...p })}>Edit price</button>}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {edit && (
        <div className="card">
          <h3>{edit.id}</h3>
          <label htmlFor="price">Price in PKR</label>
          <input id="price" type="number" min={0} step="1" value={edit.priceMinor / 100} onChange={(e) => setEdit({ ...edit, priceMinor: Math.round(Number(e.target.value) * 100) })} />
          <div className="row" style={{ marginTop: 12 }}>
            <button onClick={() => void save()}>Save</button>
            <button className="secondary" onClick={() => setEdit(null)}>Cancel</button>
          </div>
        </div>
      )}
    </>
  );
}
