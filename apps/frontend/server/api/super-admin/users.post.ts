import { createError, defineEventHandler, readBody } from 'h3'
import {
  assertSuperAdminAuditReady,
  getSuperAdminServiceRole,
  recordSuperAdminAudit,
  requireSuperAdmin,
} from '../../utils/super-admin'

const userRoles = [
  'super_admin',
  'admin_logistics',
  'operator_logistics',
  'admin_fs',
  'user_paragonian',
  'it_support',
] as const

type CreateUserBody = {
  email?: unknown
  full_name?: unknown
  phone_number?: unknown
  role?: unknown
  plant_location?: unknown
  password?: unknown
}

export default defineEventHandler(async (event) => {
  const { user: actor } = await requireSuperAdmin(event)
  const body = await readBody<CreateUserBody>(event)

  const email = typeof body?.email === 'string' ? body.email.trim().toLowerCase() : ''
  const fullName = typeof body?.full_name === 'string' ? body.full_name.trim() : ''
  const phoneNumber = typeof body?.phone_number === 'string' ? body.phone_number.trim() : ''
  const plantLocation = typeof body?.plant_location === 'string' ? body.plant_location.trim() : ''
  const password = typeof body?.password === 'string' ? body.password : ''
  const role = body?.role

  if (!email || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    throw createError({ statusCode: 400, statusMessage: 'Alamat email tidak valid.' })
  }
  if (!fullName || fullName.length > 120) {
    throw createError({ statusCode: 400, statusMessage: 'Nama wajib diisi dan maksimal 120 karakter.' })
  }
  if (phoneNumber.length > 40) {
    throw createError({ statusCode: 400, statusMessage: 'Nomor telepon maksimal 40 karakter.' })
  }
  if (!plantLocation || plantLocation.length > 80) {
    throw createError({ statusCode: 400, statusMessage: 'Lokasi plant wajib diisi dan maksimal 80 karakter.' })
  }
  if (typeof role !== 'string' || !userRoles.includes(role as typeof userRoles[number])) {
    throw createError({ statusCode: 400, statusMessage: 'Role akun tidak valid.' })
  }
  if (password.length < 8 || password.length > 128) {
    throw createError({ statusCode: 400, statusMessage: 'Kata sandi harus terdiri dari 8–128 karakter.' })
  }

  await assertSuperAdminAuditReady(event)
  const supabase = getSuperAdminServiceRole(event)
  const { data: authResult, error: authError } = await supabase.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { full_name: fullName },
  })

  if (authError) {
    console.error('Unable to create Super Admin managed auth account', authError)
    const alreadyExists = authError.code === 'email_exists'
      || authError.message.toLowerCase().includes('already registered')
    throw createError({
      statusCode: alreadyExists ? 409 : 400,
      statusMessage: alreadyExists ? 'Email tersebut sudah terdaftar.' : 'Akun gagal dibuat.',
    })
  }

  const authUser = authResult.user
  if (!authUser) {
    throw createError({ statusCode: 500, statusMessage: 'Supabase tidak mengembalikan akun yang dibuat.' })
  }

  const { data: profile, error: profileError } = await supabase
    .from('profiles')
    .insert({
      id: authUser.id,
      email,
      full_name: fullName,
      phone_number: phoneNumber || null,
      role,
      plant_location: plantLocation,
    })
    .select('id, email, full_name, phone_number, role, plant_location, created_at')
    .single()

  if (profileError) {
    console.error('Unable to create Super Admin managed user profile; removing auth account', profileError)
    const { error: cleanupError } = await supabase.auth.admin.deleteUser(authUser.id)
    if (cleanupError) {
      console.error('Unable to remove orphaned Super Admin managed auth account', {
        userId: authUser.id,
        error: cleanupError,
      })
      throw createError({
        statusCode: 500,
        statusMessage: 'Profil gagal dibuat dan akun autentikasi gagal dibersihkan. Hubungi administrator.',
      })
    }

    throw createError({
      statusCode: profileError.code === '23505' ? 409 : 500,
      statusMessage: profileError.code === '23505'
        ? 'Akun dengan email tersebut sudah memiliki profil.'
        : 'Profil akun gagal dibuat.',
    })
  }

  try {
    await recordSuperAdminAudit(
      event,
      actor.id,
      'create',
      'auth.users',
      authUser.id,
      null,
      { email, role, plant_location: plantLocation },
    )
  } catch (error) {
    console.error('Unable to audit newly created Super Admin managed account; removing account', error)
    const { error: cleanupError } = await supabase.auth.admin.deleteUser(authUser.id)
    if (cleanupError) {
      console.error('Unable to remove unaudited Super Admin managed account', {
        userId: authUser.id,
        error: cleanupError,
      })
      throw createError({
        statusCode: 500,
        statusMessage: 'Akun dibuat tetapi audit gagal dan akun tidak dapat dibersihkan. Hubungi administrator.',
      })
    }
    throw error
  }

  return { user: { ...profile, is_active: true } }
})
