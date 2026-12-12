import { createError, defineEventHandler, readBody } from 'h3'
import { requireLogisticsOperator } from '../../../../utils/admin-logistics'
import { assertAuditLogReady, recordAuditLog } from '../../../../utils/audit'

type OperatorStatusBody = {
  is_active?: unknown
}

export default defineEventHandler(async (event) => {
  const { actor, operator, supabase } = await requireLogisticsOperator(event)
  const body = await readBody<OperatorStatusBody>(event)

  if (typeof body?.is_active !== 'boolean') {
    throw createError({ statusCode: 400, statusMessage: 'Status akun tidak valid.' })
  }

  const { data: currentAuth, error: currentAuthError } = await supabase.auth.admin.getUserById(operator.id)
  if (currentAuthError) {
    console.error('Unable to verify current logistics operator status', currentAuthError)
    throw createError({ statusCode: 502, statusMessage: 'Status akun operator gagal diverifikasi.' })
  }
  const currentBannedUntil = currentAuth.user.banned_until ? Date.parse(currentAuth.user.banned_until) : 0
  const wasActive = Number.isFinite(currentBannedUntil) && currentBannedUntil <= Date.now()
  if (wasActive === body.is_active) return { is_active: wasActive }

  await assertAuditLogReady(event)
  const { data, error } = await supabase.auth.admin.updateUserById(operator.id, {
    ban_duration: body.is_active ? 'none' : '876000h',
  })

  if (error) {
    console.error('Unable to update logistics operator status', error)
    throw createError({ statusCode: 500, statusMessage: 'Status akun operator gagal diperbarui.' })
  }

  const bannedUntil = data.user.banned_until ? Date.parse(data.user.banned_until) : 0
  const isActive = Number.isFinite(bannedUntil) && bannedUntil <= Date.now()
  await recordAuditLog(
    event,
    actor.id,
    'admin_logistics',
    isActive ? 'activate' : 'deactivate',
    'auth.users',
    operator.id,
    { is_active: wasActive },
    { is_active: isActive },
  )
  return { is_active: isActive }
})
