import rolesContract from '../../../../packages/shared_contracts/roles.json';

export type Permission =
  | 'dashboard.view'
  | 'flags.view'
  | 'flags.edit'
  | 'plans.view'
  | 'plans.edit'
  | 'announcements.view'
  | 'announcements.edit'
  | 'admins.view'
  | 'admins.edit'
  | 'audit.view'
  | 'ai.view'
  | 'ai.edit';

export type Role = keyof typeof rolesContract.roles;

export const ROLES = Object.keys(rolesContract.roles) as Role[];

const matrix = rolesContract.roles as Record<Role, Permission[]>;

export function isRole(value: unknown): value is Role {
  return typeof value === 'string' && value in matrix;
}

/** Client-side check for showing UI only. The server enforces the same rules. */
export function can(role: Role | null | undefined, permission: Permission): boolean {
  if (!role || !isRole(role)) return false;
  return matrix[role].includes(permission);
}

export const ROLE_LABELS: Record<Role, string> = {
  super_admin: 'Super admin',
  admin: 'Admin',
  support: 'Support',
  content_editor: 'Content editor',
  finance_viewer: 'Finance viewer',
  analyst: 'Analyst',
};
