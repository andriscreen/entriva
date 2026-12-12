import { createError, defineEventHandler } from 'h3'
import { getSuperAdminServiceRole, requireSuperAdmin } from '../../utils/super-admin'

const authUsersPerPage = 500
const maxAuthUserPages = 20

export default defineEventHandler(async (event) => {
  await requireSuperAdmin(event)
  const supabase = getSuperAdminServiceRole(event)
  const authUsers: Array<{
    id: string
    banned_until?: string | null
  }> = []

  for (let page = 1; page <= maxAuthUserPages; page += 1) {
    const { data, error } = await supabase.auth.admin.listUsers({
      page,
      perPage: authUsersPerPage,
    })

    if (error) {
      console.error('Unable to load Supabase Auth users', error)
      throw createError({ statusCode: 502, statusMessage: 'Daftar akun autentikasi gagal dimuat.' })
    }

    authUsers.push(...data.users.map(user => ({
      id: user.id,
      banned_until: user.banned_until,
    })))

    if (data.users.length < authUsersPerPage) break
    if (page === maxAuthUserPages) {
      throw createError({
        statusCode: 413,
        statusMessage: 'Jumlah akun melebihi batas daftar yang didukung. Gunakan pencarian server sebelum memuat semua akun.',
      })
    }
  }

  const authUserById = new Map(authUsers.map(user => [user.id, user]))
  const userIds = authUsers.map(user => user.id)
  if (userIds.length === 0) return { users: [] }

  const profileRows = []
  for (let offset = 0; offset < userIds.length; offset += 500) {
    const { data, error } = await supabase
      .from('profiles')
      .select('id, email, full_name, phone_number, role, plant_location, created_at')
      .in('id', userIds.slice(offset, offset + 500))
      .order('full_name', { ascending: true })

    if (error) {
      console.error('Unable to load Super Admin user profiles', error)
      throw createError({ statusCode: 500, statusMessage: 'Profil akun gagal dimuat.' })
    }
    profileRows.push(...(data ?? []))
  }

  const now = Date.now()
  return {
    users: profileRows.map((profile) => {
      const authUser = authUserById.get(profile.id)
      const bannedUntil = authUser?.banned_until ? Date.parse(authUser.banned_until) : 0
      return {
        ...profile,
        is_active: Number.isFinite(bannedUntil) && bannedUntil <= now,
      }
    }),
  }
})
