import { useCallback, useState } from 'react';
import type { AdminData, AdminUser } from '../lib/data';
import { ROLE_LABELS, ROLES, type Role } from '../lib/roles';
import { useAsync } from '../components/useAsync';

export function Admins({ data, me, canEdit }: { data: AdminData; me: AdminUser; canEdit: boolean }) {
  const { value: admins, error, reload, setError } = useAsync(useCallback(() => data.listAdmins(), [data]));
  const [email, setEmail] = useState('');
  const [role, setRole] = useState<Role>('support');
  if (!admins) return error ? <p className="error">{error}</p> : <p>Loading…</p>;

  async function set(target: string, r: Role | null) {
    try {
      await data.setAdminRole(target, r);
      setEmail('');
      await reload();
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    }
  }

  return (
    <>
      <h2>Admin users</h2>
      <p className="muted">The person must already have an account on the server. Every admin needs an authenticator app (second factor) before they can change anything.</p>
      {error && <p className="error" role="alert">{error}</p>}
      <div className="card">
        <table>
          <thead><tr><th>Email</th><th>Role</th><th /></tr></thead>
          <tbody>
            {admins.map((a) => (
              <tr key={a.email}>
                <td>{a.email}{a.email === me.email && ' (you)'}</td>
                <td>{ROLE_LABELS[a.role]}</td>
                <td>{canEdit && a.email !== me.email && <button className="danger" onClick={() => { if (confirm(`Remove ${a.email} as admin?`)) void set(a.email, null); }}>Remove</button>}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {canEdit && (
        <div className="card">
          <h3>Add or change an admin</h3>
          <label htmlFor="ae">Email</label>
          <input id="ae" type="email" value={email} onChange={(e) => setEmail(e.target.value)} />
          <label htmlFor="ar">Role</label>
          <select id="ar" value={role} onChange={(e) => setRole(e.target.value as Role)}>
            {ROLES.map((r) => <option key={r} value={r}>{ROLE_LABELS[r]}</option>)}
          </select>
          <div className="row" style={{ marginTop: 12 }}>
            <button disabled={!email.includes('@')} onClick={() => void set(email.trim(), role)}>Save</button>
          </div>
        </div>
      )}
    </>
  );
}
