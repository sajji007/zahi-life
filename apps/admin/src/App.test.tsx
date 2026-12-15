import { cleanup, render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { afterEach, describe, expect, it } from 'vitest';
import { App } from './App';
import { DemoData } from './lib/data';

afterEach(() => { cleanup(); localStorage.clear(); });

describe('App', () => {
  it('shows the sign-in form when signed out', async () => {
    render(<MemoryRouter><App data={new DemoData()} /></MemoryRouter>);
    expect(await screen.findByLabelText('Email')).toBeTruthy();
  });

  it('hides admin management from a content editor', async () => {
    const d = new DemoData();
    await d.signIn('c@example.com', 'password1', 'content_editor');
    render(<MemoryRouter><App data={d} /></MemoryRouter>);
    expect(await screen.findByText('Announcements')).toBeTruthy();
    expect(screen.queryByText('Admin users')).toBeNull();
    expect(screen.queryByText('Feature flags')).toBeNull();
    expect(screen.getByText(/Demo mode/)).toBeTruthy();
  });
});
