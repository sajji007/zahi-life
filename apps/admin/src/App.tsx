import { useCallback, useEffect, useState } from 'react';
import { NavLink, Navigate, Route, Routes } from 'react-router-dom';
import type { AdminData, AdminUser } from './lib/data';
import { can, ROLE_LABELS, type Permission } from './lib/roles';
import { Login } from './pages/Login';
import { Dashboard } from './pages/Dashboard';
import { Flags } from './pages/Flags';
import { Plans } from './pages/Plans';
import { Announcements } from './pages/Announcements';
import { Admins } from './pages/Admins';
import { Audit } from './pages/Audit';

const NAV: { to: string; label: string; perm: Permission }[] = [
  { to: '/', label: 'Overview', perm: 'dashboard.view' },
  { to: '/flags', label: 'Feature flags', perm: 'flags.view' },
  { to: '/plans', label: 'Plans & prices', perm: 'plans.view' },
  { to: '/announcements', label: 'Announcements', perm: 'announcements.view' },
  { to: '/admins', label: 'Admin users', perm: 'admins.view' },
  { to: '/audit', label: 'Audit log', perm: 'audit.view' },
];

export function App({ data }: { data: AdminData }) {
  const [me, setMe] = useState<AdminUser | null | undefined>(undefined);
  const refresh = useCallback(async () => setMe(await data.current()), [data]);
  useEffect(() => {
    void refresh();
  }, [refresh]);

  if (me === undefined) return <p style={{ padding: 24 }}>Loading…</p>;
  if (!me || !me.mfa) return <Login data={data} onDone={refresh} needsMfa={!!me && !me.mfa} />;

  const allowed = (p: Permission) => can(me.role, p);
  return (
    <div className="shell">
      <aside className="side">
        <h1>Zahi Life Admin</h1>
        <div className="who">
          {me.email}
          <br />
          {ROLE_LABELS[me.role]}
        </div>
        <nav>
          {NAV.filter((n) => allowed(n.perm)).map((n) => (
            <NavLink key={n.to} to={n.to} end>
              {n.label}
            </NavLink>
          ))}
        </nav>
        <button className="secondary" onClick={async () => { await data.signOut(); await refresh(); }}>
          Sign out
        </button>
      </aside>
      <main>
        {data.mode === 'demo' && (
          <div className="banner" role="status">
            Demo mode: not connected to a server. Changes stay in this browser only. Set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY to connect.
          </div>
        )}
        <p className="muted">
          This panel manages app settings only. Users' notes, money records, health records, documents and passwords stay on their phones and are never visible here.
        </p>
        <Routes>
          <Route path="/" element={<Dashboard data={data} />} />
          <Route path="/flags" element={allowed('flags.view') ? <Flags data={data} canEdit={allowed('flags.edit')} /> : <Navigate to="/" />} />
          <Route path="/plans" element={allowed('plans.view') ? <Plans data={data} canEdit={allowed('plans.edit')} /> : <Navigate to="/" />} />
          <Route path="/announcements" element={allowed('announcements.view') ? <Announcements data={data} canEdit={allowed('announcements.edit')} /> : <Navigate to="/" />} />
          <Route path="/admins" element={allowed('admins.view') ? <Admins data={data} me={me} canEdit={allowed('admins.edit')} /> : <Navigate to="/" />} />
          <Route path="/audit" element={allowed('audit.view') ? <Audit data={data} /> : <Navigate to="/" />} />
          <Route path="*" element={<Navigate to="/" />} />
        </Routes>
      </main>
    </div>
  );
}
