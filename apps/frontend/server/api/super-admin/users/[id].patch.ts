import { createError, defineEventHandler, getRouterParam, readBody } from 'h3'
import {
  assertSuperAdminAuditReady,
  ensureAnotherActiveSuperAdmin,
  getSuperAdminServiceRole,
  recordSuperAdminAudit,
  requireSuperAdmin,
} from '../../../utils/super-admin'

const userRoles = [
  'super_admin',
  'admin_logistics',
  'operator_logistics',
  'admin_fs',
  'user_paragonian',
  'it_support',
] as const

type UpdateUserBody = {
  role?: unknown
  plant_location?: unknown
}

export default defineEventHandler(async (event) => {
  const { user: actor } = await requireSuperAdmin(event)
  const id = getRouterParam(event, 'id')
  if (!id) throw createError({ statusCode: 400, statusMessage: 'ID akun tidak valid.' })

  const body = await readBody<UpdateUserBody>(event)
  const role = body?.role
  const plantLocation = typeof body?.plant_location === 'string' ? body.plant_location.trim() : ''

  if (typeof role !== 'string' || !userRoles.includes(role as typeof userRoles[number])) {
    throw createError({ statusCode: 400, statusMessage: 'Role akun tidak valid.' })
  }
  if (!plantLocation || plantLocation.length > 80) {
    throw createError({ statusCode: 400, statusMessage: 'Lokasi plant wajib diisi dan maksimal 80 karakter.' })
  }
  if (id === actor.id) {
    throw createError({ statusCode: 409, statusMessage: 'Akun yang sedang digunakan tidak dapat diubah dari halaman manajemen akun.' })
  }

  const supabase = getSuperAdminServiceRole(event)
  const { data: current, error: currentError } = await supabase
    .from('profiles')
    .select('id, role, plant_location')
    .eq('id', id)
    .maybeSingle()

  if (currentError) {
    console.error('Unable to load target Super Admin managed profile', currentError)
    throw createError({ statusCode: 500, statusMessage: 'Profil akun gagal dimuat.' })
  }
  if (!current) throw createError({ statusCode: 404, statusMessage: 'Akun tidak ditemukan.' })

  if (current.role === 'super_admin' && role !== 'super_admin') {
    await ensureAnotherActiveSuperAdmin(event, id)
  }

  await assertSuperAdminAuditReady(event)
  const { data: updated, error: updateError } = await supabase
    .from('profiles')
    .update({ role, plant_location: plantLocation, updated_at: new Date().toISOString() })
    .eq('id', id)
    .select('id, email, full_name, phone_number, role, plant_location, created_at')
    .single()

  if (updateError) {
    console.error('Unable to update Super Admin managed profile', updateError)
    throw createError({ statusCode: 500, statusMessage: 'Profil akun gagal diperbarui.' })
  }

  const { data: authData, error: authError } = await supabase.auth.admin.getUserById(id)
  if (authError) {
    console.error('Unable to load updated account status', authError)
    throw createError({ statusCode: 502, statusMessage: 'Status akun gagal dimuat.' })
  }
  const bannedUntil = authData.user.banned_until ? Date.parse(authData.user.banned_until) : 0

  await recordSuperAdminAudit(
    event,
    actor.id,
    'update_role_and_plant',
    'profiles',
    id,
    { role: current.role, plant_location: current.plant_location },
    { role, plant_location: plantLocation },
  )

  return {
    user: {
      ...updated,
      is_active: Number.isFinite(bannedUntil) && bannedUntil <= Date.now(),
    },
  }
})
