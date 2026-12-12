import type { H3Event } from 'h3'
import { createError } from 'h3'
import { serverSupabaseClient, serverSupabaseServiceRole } from '#supabase/server'
import { assertAuditLogReady, recordAuditLog } from './audit'

export async function requireSuperAdmin(event: H3Event) {
  const supabase = await serverSupabaseClient(event)
  const { data: authData, error: authError } = await supabase.auth.getUser()

  if (authError || !authData.user) {
    throw createError({
      statusCode: 401,
      statusMessage: 'Sesi pengguna tidak valid. Silakan masuk kembali.',
    })
  }

  const { data: profile, error: profileError } = await supabase
    .from('profiles')
    .select('role')
    .eq('id', authData.user.id)
    .single()

  if (profileError) {
    console.error('Unable to verify Super Admin profile', profileError)
    throw createError({
      statusCode: 500,
      statusMessage: 'Profil Super Admin gagal diverifikasi.',
    })
  }

  if (profile.role !== 'super_admin') {
    throw createError({
      statusCode: 403,
      statusMessage: 'Akses hanya tersedia untuk Super Admin.',
    })
  }

  return { user: authData.user }
}

export function getSuperAdminServiceRole(event: H3Event) {
  try {
    return serverSupabaseServiceRole(event)
  } catch (error) {
    console.error('Supabase server key is unavailable for Super Admin actions', error)
    throw createError({
      statusCode: 503,
      statusMessage: 'Fitur ini belum dikonfigurasi. Atur secret key Supabase di environment server.',
    })
  }
}

export async function ensureAnotherActiveSuperAdmin(event: H3Event, excludedUserId: string) {
  const supabase = getSuperAdminServiceRole(event)
  const { data: admins, error } = await supabase
    .from('profiles')
    .select('id')
    .eq('role', 'super_admin')
    .neq('id', excludedUserId)

  if (error) {
    console.error('Unable to verify remaining Super Admin accounts', error)
    throw createError({ statusCode: 500, statusMessage: 'Akun Super Admin lain gagal diverifikasi.' })
  }

  for (const admin of admins ?? []) {
    const { data, error: authError } = await supabase.auth.admin.getUserById(admin.id)
    if (authError) {
      console.error('Unable to verify Super Admin account status', authError)
      throw createError({ statusCode: 502, statusMessage: 'Status akun Super Admin gagal diverifikasi.' })
    }

    const bannedUntil = data.user.banned_until ? Date.parse(data.user.banned_until) : 0
    if (Number.isFinite(bannedUntil) && bannedUntil <= Date.now()) return
  }

  throw createError({
    statusCode: 409,
    statusMessage: 'Perubahan ditolak karena harus ada minimal satu akun Super Admin aktif.',
  })
}

export async function assertSuperAdminAuditReady(event: H3Event) {
  await assertAuditLogReady(event)
}

export async function recordSuperAdminAudit(
  event: H3Event,
  actorId: string,
  action: string,
  entityTable: string,
  entityId: string | null,
  oldValues: Record<string, unknown> | null,
  newValues: Record<string, unknown> | null,
) {
  await recordAuditLog(event, actorId, 'super_admin', action, entityTable, entityId, oldValues, newValues)
}
