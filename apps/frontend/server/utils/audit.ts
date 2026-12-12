import type { H3Event } from 'h3'
import { createError } from 'h3'
import { serverSupabaseServiceRole } from '#supabase/server'

function getAuditSupabaseClient(event: H3Event) {
  try {
    return serverSupabaseServiceRole(event)
  } catch (error) {
    console.error('Supabase server key is unavailable for audit logging', error)
    throw createError({
      statusCode: 503,
      statusMessage: 'Audit trail belum dapat digunakan. Periksa konfigurasi secret Supabase di server.',
    })
  }
}

export async function assertAuditLogReady(event: H3Event) {
  const supabase = getAuditSupabaseClient(event)
  const { error } = await supabase.from('audit_logs').select('id').limit(1)
  if (error) {
    console.error('Audit log table is unavailable', error)
    throw createError({
      statusCode: 503,
      statusMessage: 'Audit trail belum siap. Terapkan migrasi 00018 sebelum melakukan perubahan.',
    })
  }
}

export async function recordAuditLog(
  event: H3Event,
  actorId: string,
  actorRole: string,
  action: string,
  entityTable: string,
  entityId: string | null,
  oldValues: Record<string, unknown> | null,
  newValues: Record<string, unknown> | null,
) {
  const supabase = getAuditSupabaseClient(event)
  const { error } = await supabase
    .from('audit_logs')
    .insert({
      actor_id: actorId,
      actor_role: actorRole,
      action,
      entity_table: entityTable,
      entity_id: entityId,
      old_values: oldValues,
      new_values: newValues,
    })

  if (error) {
    console.error('Unable to write audit log entry', error)
    throw createError({
      statusCode: 500,
      statusMessage: 'Perubahan berhasil diproses tetapi audit log gagal disimpan. Hubungi administrator.',
    })
  }
}
