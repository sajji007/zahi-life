import { useCallback, useState } from 'react';
import type { AdminData, Announcement } from '../lib/data';
import { useAsync } from '../components/useAsync';

const empty: Announcement = { id: '', title: '', body: '', language: 'en', active: false, starts_at: null, ends_at: null };

export function Announcements({ data, canEdit }: { data: AdminData; canEdit: boolean }) {
  const { value: list, error, reload, setError } = useAsync(useCallback(() => data.listAnnouncements(), [data]));
  const [edit, setEdit] = useState<Announcement | null>(null);
  if (!list) return error ? <p className="error">{error}</p> : <p>Loading…</p>;

  async function run(fn: () => Promise<void>) {
    try {
      await fn();
      setEdit(null);
      await reload();
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    }
  }

  return (
    <>
      <h2>Announcements</h2>
      <p className="muted">Short plain-text notices shown inside the app. No links or code are sent.</p>
      {error && <p className="error" role="alert">{error}</p>}
      {canEdit && !edit && <button onClick={() => setEdit({ ...empty })}>New announcement</button>}
      {edit && (
        <div className="card">
          <label htmlFor="t">Title</label>
          <input id="t" maxLength={120} value={edit.title} onChange={(e) => setEdit({ ...edit, title: e.target.value })} />
          <label htmlFor="b">Message</label>
          <textarea id="b" rows={4} maxLength={1000} value={edit.body} onChange={(e) => setEdit({ ...edit, body: e.target.value })} />
          <label htmlFor="l">Language</label>
          <select id="l" value={edit.language} onChange={(e) => setEdit({ ...edit, language: e.target.value })}>
            <option value="en">English</option><option value="ur">Urdu</option>
          </select>
          <label className="row"><input type="checkbox" checked={edit.active} onChange={(e) => setEdit({ ...edit, active: e.target.checked })} /> Show in the app</label>
          <div className="row" style={{ marginTop: 12 }}>
            <button onClick={() => void run(() => data.saveAnnouncement(edit))}>Save</button>
            <button className="secondary" onClick={() => setEdit(null)}>Cancel</button>
          </div>
        </div>
      )}
      {list.length === 0 ? (
        <p className="muted">No announcements yet.</p>
      ) : (
        list.map((a) => (
          <div className="card" key={a.id}>
            <div className="row"><strong>{a.title}</strong><span className={a.active ? 'tag on' : 'tag'}>{a.active ? 'Live' : 'Draft'}</span><span className="tag">{a.language}</span></div>
            <p>{a.body}</p>
            {canEdit && (
              <div className="row">
                <button className="secondary" onClick={() => setEdit({ ...a })}>Edit</button>
                <button className="danger" onClick={() => { if (confirm('Delete this announcement?')) void run(() => data.deleteAnnouncement(a.id)); }}>Delete</button>
              </div>
            )}
          </div>
        ))
      )}
    </>
  );
}
