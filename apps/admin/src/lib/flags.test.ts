import { describe, expect, it } from 'vitest';
import { defaultFlagRows, remoteDocument, validateFlagRow } from './flags';

describe('feature flags', () => {
  it('rejects unknown, locked and malformed flags', () => {
    expect(validateFlagRow({ key: 'evil', enabled: true, rollout_percent: 100, min_app_version: null, note: null }).ok).toBe(false);
    expect(validateFlagRow({ key: 'passwordVault', enabled: true, rollout_percent: 100, min_app_version: null, note: null }).ok).toBe(false);
    expect(validateFlagRow({ key: 'ads', enabled: 'yes', rollout_percent: 100, min_app_version: null, note: null }).ok).toBe(false);
    expect(validateFlagRow({ key: 'ads', enabled: true, rollout_percent: 101, min_app_version: null, note: null }).ok).toBe(false);
    expect(validateFlagRow({ key: 'ads', enabled: true, rollout_percent: 50, min_app_version: '1.2', note: null }).ok).toBe(false);
    expect(validateFlagRow({ key: 'ads', enabled: true, rollout_percent: 50, min_app_version: '1.2.0', note: null }).ok).toBe(true);
  });
  it('the app document holds known booleans only', () => {
    const doc = remoteDocument([...defaultFlagRows(), { key: 'passwordVault', enabled: true, rollout_percent: 100, min_app_version: null, note: null }]);
    expect(doc.passwordVault).toBeUndefined();
    expect(Object.values(doc).every((v) => typeof v === 'boolean')).toBe(true);
    expect(doc.ads).toBe(false);
    expect(doc.billing).toBe(false);
    expect(doc.externalAI).toBe(false);
  });
});
