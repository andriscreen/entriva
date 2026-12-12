const dashboardPathByRole = {
  super_admin: '/dashboard/super-admin',
  admin_logistics: '/dashboard/admin-logistics',
  operator_logistics: '/dashboard/operator',
  admin_fs: '/dashboard/admin-fs',
  user_paragonian: '/dashboard/user',
  it_support: '/dashboard/it-support',
} as const

export type UserRole = keyof typeof dashboardPathByRole

const roleByDashboardSubpage: Record<string, UserRole> = {
  '/dashboard/super-admin/users': 'super_admin',
  '/dashboard/super-admin/node-editor': 'super_admin',
  '/dashboard/super-admin/audit-logs': 'super_admin',
  '/dashboard/admin-logistics/docks': 'admin_logistics',
  '/dashboard/admin-logistics/history': 'admin_logistics',
  '/dashboard/admin-logistics/operators': 'admin_logistics',
  '/dashboard/admin-logistics/vendors': 'admin_logistics',
  '/dashboard/admin-fs/visitors': 'admin_fs',
  '/dashboard/admin-fs/mess': 'admin_fs',
  '/dashboard/admin-fs/mess-allocations': 'admin_fs',
  '/dashboard/admin-fs/meeting-rooms': 'admin_fs',
  '/dashboard/operator/live-queue': 'operator_logistics',
  '/dashboard/operator/queue-history': 'operator_logistics',
  '/dashboard/operator/notifications': 'operator_logistics',
  '/dashboard/user/create-invitation': 'user_paragonian',
  '/dashboard/user/history': 'user_paragonian',
}

export function getDashboardPath(role: unknown): string | null {
  if (typeof role !== 'string' || !Object.prototype.hasOwnProperty.call(dashboardPathByRole, role)) {
    return null
  }

  return dashboardPathByRole[role as UserRole]
}

export function getDashboardRole(path: string): UserRole | null {
  for (const [role, dashboardPath] of Object.entries(dashboardPathByRole)) {
    if (dashboardPath === path) return role as UserRole
  }

  return roleByDashboardSubpage[path] ?? null
}
