import { useState, type FormEvent } from 'react';
import type { AdminData } from '../lib/data';
import { ROLE_LABELS, ROLES, type Role } from '../lib/roles';

export function Login({ data, onDone, needsMfa }: { data: AdminData; onDone: () => void; needsMfa: boolean }) {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [code, setCode] = useState('');
  const [role, setRole] = useState<Role>('super_admin');
  const [step, setStep] = useState<'password' | 'mfa'>(needsMfa ? 'mfa' : 'password');
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function submit(e: FormEvent) {
    e.preventDefault();
    setBusy(true);
    setError(null);
    const r = step === 'password' ? await data.signIn(email.trim(), password, role) : await data.verifyMfa(code.trim());
    setBusy(false);
    if (r.status === 'error') setError(r.message);
    else if (r.status === 'mfa_required') setStep('mfa');
    else onDone();
  }

  return (
    <form className="card login" onSubmit={submit}>
      <h2>Zahi Life Admin</h2>
      {step === 'password' ? (
        <>
          <label htmlFor="email">Email</label>
          <input id="email" type="email" autoComplete="username" value={email} onChange={(e) => setEmail(e.target.value)} required />
          <label htmlFor="password">Password</label>
          <input id="password" type="password" autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)} required />
          {data.mode === 'demo' && (
            <>
              <label htmlFor="role">Demo role</label>
              <select id="role" value={role} onChange={(e) => setRole(e.target.value as Role)}>
                {ROLES.map((r) => (
                  <option key={r} value={r}>{ROLE_LABELS[r]}</option>
                ))}
              </select>
              <p className="muted">Demo mode: no server is connected and any email works.</p>
            </>
          )}
        </>
      ) : (
        <>
          <p>Enter the 6-digit code from your authenticator app.</p>
          <label htmlFor="code">Code</label>
          <input id="code" inputMode="numeric" autoComplete="one-time-code" pattern="[0-9]{6}" value={code} onChange={(e) => setCode(e.target.value)} required />
        </>
      )}
      {error && <p className="error" role="alert">{error}</p>}
      <div className="row" style={{ marginTop: 14 }}>
        <button type="submit" disabled={busy}>{step === 'password' ? 'Sign in' : 'Verify'}</button>
      </div>
    </form>
  );
}
