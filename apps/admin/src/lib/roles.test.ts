import { describe, expect, it } from 'vitest';
import { can, ROLES } from './roles';

describe('roles', () => {
  it('only super admins can manage admins', () => {
    for (const r of ROLES) expect(can(r, 'admins.edit')).toBe(r === 'super_admin');
  });
  it('support and analysts cannot change flags', () => {
    expect(can('support', 'flags.edit')).toBe(false);
    expect(can('analyst', 'flags.edit')).toBe(false);
    expect(can('admin', 'flags.edit')).toBe(true);
  });
  it('unknown or missing roles get nothing', () => {
    expect(can(null, 'dashboard.view')).toBe(false);
    expect(can('owner' as never, 'dashboard.view')).toBe(false);
  });
  it('every role can see the overview', () => {
    for (const r of ROLES) expect(can(r, 'dashboard.view')).toBe(true);
  });
});
