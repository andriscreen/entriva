import { createError, defineEventHandler, getRouterParam, readBody } from 'h3'
import {
  assertSuperAdminAuditReady,
  ensureAnotherActiveSuperAdmin,
  getSuperAdminServiceRole,
  recordSuperAdminAudit,
  requireSuperAdmin,
} from '../../../../utils/super-admin'

type UserStatusBody = {
  is_active?: unknown
}

export default defineEventHandler(async (event) => {
  const { user: actor } = await requireSuperAdmin(event)
  const id = getRouterParam(event, 'id')
  if (!id) throw createError({ statusCode: 400, statusMessage: 'ID akun tidak valid.' })

  const body = await readBody<UserStatusBody>(event)
  if (typeof body?.is_active !== 'boolean') {
    throw createError({ statusCode: 400, statusMessage: 'Status akun tidak valid.' })
  }
  if (id === actor.id) {
    throw createError({ statusCode: 409, statusMessage: 'Akun yang sedang digunakan tidak dapat dinonaktifkan dari halaman ini.' })
  }

  const supabase = getSuperAdminServiceRole(event)
  const { data: target, error: targetError } = await supabase
    .from('profiles')
    .select('id, role')
    .eq('id', id)
    .maybeSingle()

  if (targetError) {
    console.error('Unable to load target account status', targetError)
    throw createError({ statusCode: 500, statusMessage: 'Data akun gagal dimuat.' })
  }
  if (!target) throw createError({ statusCode: 404, statusMessage: 'Akun tidak ditemukan.' })

  const { data: currentAuthData, error: currentAuthError } = await supabase.auth.admin.getUserById(id)
  if (currentAuthError) {
    console.error('Unable to verify current target account status', currentAuthError)
    throw createError({ statusCode: 502, statusMessage: 'Status akun gagal diverifikasi.' })
  }
  const currentBannedUntil = currentAuthData.user.banned_until
    ? Date.parse(currentAuthData.user.banned_until)
    : 0
  const wasActive = Number.isFinite(currentBannedUntil) && currentBannedUntil <= Date.now()
  if (wasActive === body.is_active) return { is_active: wasActive }

  if (!body.is_active && target.role === 'super_admin') {
    await ensureAnotherActiveSuperAdmin(event, id)
  }

  await assertSuperAdminAuditReady(event)
  const { data, error } = await supabase.auth.admin.updateUserById(id, {
    ban_duration: body.is_active ? 'none' : '876000h',
  })

  if (error) {
    console.error('Unable to update Super Admin managed account status', error)
    throw createError({ statusCode: 500, statusMessage: 'Status akun gagal diperbarui.' })
  }

  const bannedUntil = data.user.banned_until ? Date.parse(data.user.banned_until) : 0
  const isActive = Number.isFinite(bannedUntil) && bannedUntil <= Date.now()
  await recordSuperAdminAudit(
    event,
    actor.id,
    isActive ? 'activate' : 'deactivate',
    'auth.users',
    id,
    { is_active: wasActive },
    { is_active: isActive },
  )

  return { is_active: isActive }
})
