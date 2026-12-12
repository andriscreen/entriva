import { createError, defineEventHandler, getRouterParam, readBody } from 'h3'
import {
  assertSuperAdminAuditReady,
  getSuperAdminServiceRole,
  recordSuperAdminAudit,
  requireSuperAdmin,
} from '../../../../utils/super-admin'

type ResetPasswordBody = {
  password?: unknown
}

export default defineEventHandler(async (event) => {
  const { user: actor } = await requireSuperAdmin(event)
  const id = getRouterParam(event, 'id')
  if (!id) throw createError({ statusCode: 400, statusMessage: 'ID akun tidak valid.' })
  if (id === actor.id) {
    throw createError({ statusCode: 409, statusMessage: 'Gunakan pengaturan akun sendiri untuk mengganti kata sandi.' })
  }

  const body = await readBody<ResetPasswordBody>(event)
  const password = typeof body?.password === 'string' ? body.password : ''
  if (password.length < 8 || password.length > 128) {
    throw createError({ statusCode: 400, statusMessage: 'Kata sandi harus terdiri dari 8–128 karakter.' })
  }

  const supabase = getSuperAdminServiceRole(event)
  const { data: target, error: targetError } = await supabase
    .from('profiles')
    .select('id')
    .eq('id', id)
    .maybeSingle()

  if (targetError) {
    console.error('Unable to verify target account for password reset', targetError)
    throw createError({ statusCode: 500, statusMessage: 'Akun gagal diverifikasi.' })
  }
  if (!target) throw createError({ statusCode: 404, statusMessage: 'Akun tidak ditemukan.' })

  await assertSuperAdminAuditReady(event)
  const { error } = await supabase.auth.admin.updateUserById(id, { password })
  if (error) {
    console.error('Unable to reset Super Admin managed account password', error)
    throw createError({ statusCode: 500, statusMessage: 'Kata sandi akun gagal direset.' })
  }

  await recordSuperAdminAudit(
    event,
    actor.id,
    'password_reset',
    'auth.users',
    id,
    null,
    null,
  )

  return { success: true }
})
