<script setup lang="ts">
import { KeyRound, Plus, RefreshCw, ShieldCheck, UserRoundCog, Users } from 'lucide-vue-next'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'
import type { UserRole } from '@/utils/auth'

definePageMeta({ layout: 'dashboard' })
const { text } = useAppLanguage()
const { showSuccess } = useSuccessModal()
const currentUser = useSupabaseUser()

type ManagedUser = {
  id: string
  email: string
  full_name: string
  phone_number: string | null
  role: UserRole
  plant_location: string | null
  created_at: string | null
  is_active: boolean
}

const userRoleChoices: Array<{ value: UserRole, id: string, en: string }> = [
  { value: 'super_admin', id: 'Super Admin Sistem', en: 'Super Admin System' },
  { value: 'admin_logistics', id: 'Admin Logistik', en: 'Logistics Admin' },
  { value: 'operator_logistics', id: 'Operator Yard', en: 'Yard Operator' },
  { value: 'admin_fs', id: 'Admin FS / GA', en: 'FS / GA Admin' },
  { value: 'user_paragonian', id: 'User Paragonian', en: 'Paragonian User' },
  { value: 'it_support', id: 'IT Support', en: 'IT Support' },
]

const users = ref<ManagedUser[]>([])
const selectedUser = ref<ManagedUser | null>(null)
const searchQuery = ref('')
const roleFilter = ref('all')
const isLoading = ref(true)
const isCreateDialogOpen = ref(false)
const isDetailDialogOpen = ref(false)
const isStatusConfirmOpen = ref(false)
const isSubmitting = ref(false)
const pendingAction = ref<'profile' | 'password' | 'status' | null>(null)
const pageError = ref('')
const formError = ref('')
const actionError = ref('')
const roleDraft = ref<UserRole>('user_paragonian')
const plantDraft = ref('')
const passwordDraft = ref('')
const confirmPasswordDraft = ref('')
const createForm = reactive({
  fullName: '',
  email: '',
  phoneNumber: '',
  role: 'user_paragonian' as UserRole,
  plantLocation: '',
  password: '',
  confirmPassword: '',
})

const filteredUsers = computed(() => {
  const query = searchQuery.value.trim().toLowerCase()
  return users.value.filter((user) => {
    const matchesRole = roleFilter.value === 'all' || user.role === roleFilter.value
    const matchesQuery = !query || [
      user.full_name,
      user.email,
      user.plant_location ?? '',
    ].some(value => value.toLowerCase().includes(query))
    return matchesRole && matchesQuery
  })
})

const activeUserCount = computed(() => users.value.filter(user => user.is_active).length)
const inactiveUserCount = computed(() => users.value.length - activeUserCount.value)
const selectedRoleIsProtected = computed(() => selectedUser.value?.role === 'super_admin')

onMounted(() => {
  void loadUsers()
})

function getErrorMessage(error: unknown) {
  if (typeof error === 'object' && error !== null && 'data' in error) {
    const data = error.data
    if (typeof data === 'object' && data !== null && 'statusMessage' in data
      && typeof data.statusMessage === 'string') {
      return data.statusMessage
    }
  }
  if (error instanceof Error) return error.message
  return text('Terjadi kesalahan yang tidak diketahui.', 'An unknown error occurred.')
}

function roleLabel(role: UserRole) {
  const choice = userRoleChoices.find(item => item.value === role)
  return choice ? text(choice.id, choice.en) : role
}

function resetCreateForm() {
  createForm.fullName = ''
  createForm.email = ''
  createForm.phoneNumber = ''
  createForm.role = 'user_paragonian'
  createForm.plantLocation = ''
  createForm.password = ''
  createForm.confirmPassword = ''
  formError.value = ''
}

function openCreateDialog() {
  resetCreateForm()
  isCreateDialogOpen.value = true
}

function handleCreateDialogOpenChange(open: boolean) {
  if (!open && isSubmitting.value) return
  isCreateDialogOpen.value = open
  if (!open) resetCreateForm()
}

async function loadUsers() {
  isLoading.value = true
  pageError.value = ''
  try {
    const response = await $fetch<{ users: ManagedUser[] }>('/api/super-admin/users')
    users.value = response.users
  } catch (error) {
    console.error('Unable to load Super Admin user list', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

async function createUser() {
  formError.value = ''
  if (createForm.password.length < 8 || createForm.password.length > 128) {
    formError.value = text('Kata sandi harus terdiri dari 8–128 karakter.', 'Password must be 8–128 characters long.')
    return
  }
  if (createForm.password !== createForm.confirmPassword) {
    formError.value = text('Konfirmasi kata sandi tidak cocok.', 'Password confirmation does not match.')
    return
  }

  isSubmitting.value = true
  try {
    const response = await $fetch<{ user: ManagedUser }>('/api/super-admin/users', {
      method: 'POST',
      body: {
        email: createForm.email,
        full_name: createForm.fullName,
        phone_number: createForm.phoneNumber,
        role: createForm.role,
        plant_location: createForm.plantLocation,
        password: createForm.password,
      },
    })
    users.value = [...users.value, response.user]
      .sort((first, second) => first.full_name.localeCompare(second.full_name))
    isCreateDialogOpen.value = false
    resetCreateForm()
    showSuccess(text(`Akun ${response.user.full_name} berhasil dibuat.`, `Account ${response.user.full_name} was created successfully.`))
  } catch (error) {
    console.error('Unable to create managed user', error)
    formError.value = getErrorMessage(error)
  } finally {
    isSubmitting.value = false
  }
}

function openUserDetails(user: ManagedUser) {
  selectedUser.value = user
  roleDraft.value = user.role
  plantDraft.value = user.plant_location ?? ''
  passwordDraft.value = ''
  confirmPasswordDraft.value = ''
  actionError.value = ''
  isDetailDialogOpen.value = true
}

function handleDetailDialogOpenChange(open: boolean) {
  if (!open && pendingAction.value) return
  isDetailDialogOpen.value = open
  if (!open) {
    selectedUser.value = null
    actionError.value = ''
    passwordDraft.value = ''
    confirmPasswordDraft.value = ''
    isStatusConfirmOpen.value = false
  }
}

async function saveUserProfile() {
  const user = selectedUser.value
  if (!user) return
  const plantLocation = plantDraft.value.trim()
  if (!plantLocation) {
    actionError.value = text('Lokasi plant wajib diisi.', 'Plant location is required.')
    return
  }

  pendingAction.value = 'profile'
  actionError.value = ''
  try {
    const response = await $fetch<{ user: ManagedUser }>(`/api/super-admin/users/${encodeURIComponent(user.id)}`, {
      method: 'PATCH',
      body: { role: roleDraft.value, plant_location: plantLocation },
    })
    users.value = users.value.map(existing => existing.id === user.id ? response.user : existing)
    selectedUser.value = response.user
    showSuccess(text('Role dan plant akun berhasil diperbarui.', 'Account role and plant were updated successfully.'))
  } catch (error) {
    console.error('Unable to update managed user role and plant', error)
    actionError.value = getErrorMessage(error)
  } finally {
    pendingAction.value = null
  }
}

async function resetUserPassword() {
  const user = selectedUser.value
  if (!user) return
  if (passwordDraft.value.length < 8 || passwordDraft.value.length > 128) {
    actionError.value = text('Kata sandi harus terdiri dari 8–128 karakter.', 'Password must be 8–128 characters long.')
    return
  }
  if (passwordDraft.value !== confirmPasswordDraft.value) {
    actionError.value = text('Konfirmasi kata sandi tidak cocok.', 'Password confirmation does not match.')
    return
  }

  pendingAction.value = 'password'
  actionError.value = ''
  try {
    await $fetch(`/api/super-admin/users/${encodeURIComponent(user.id)}/password`, {
      method: 'PATCH',
      body: { password: passwordDraft.value },
    })
    passwordDraft.value = ''
    confirmPasswordDraft.value = ''
    showSuccess(text(`Kata sandi ${user.full_name} berhasil direset.`, `Password for ${user.full_name} was reset.`))
  } catch (error) {
    console.error('Unable to reset managed user password', error)
    actionError.value = getErrorMessage(error)
  } finally {
    pendingAction.value = null
  }
}

async function toggleUserStatus() {
  const user = selectedUser.value
  if (!user) return

  pendingAction.value = 'status'
  actionError.value = ''
  try {
    const response = await $fetch<{ is_active: boolean }>(
      `/api/super-admin/users/${encodeURIComponent(user.id)}/status`,
      { method: 'PATCH', body: { is_active: !user.is_active } },
    )
    const updatedUser = { ...user, is_active: response.is_active }
    users.value = users.value.map(existing => existing.id === user.id ? updatedUser : existing)
    selectedUser.value = updatedUser
    isStatusConfirmOpen.value = false
    showSuccess(text(
      `Akun ${user.full_name} berhasil ${response.is_active ? 'diaktifkan' : 'dinonaktifkan'}.`,
      `${user.full_name}'s account was ${response.is_active ? 'activated' : 'deactivated'}.`,
    ))
  } catch (error) {
    console.error('Unable to update managed user status', error)
    actionError.value = getErrorMessage(error)
  } finally {
    pendingAction.value = null
  }
}
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-4">
      <div>
        <p class="text-sm text-muted-foreground">{{ text('Administrasi sistem', 'System administration') }}</p>
        <h1 class="text-3xl font-semibold tracking-tight">{{ text('Manajemen pengguna', 'User management') }}</h1>
      </div>
      <div class="flex gap-2">
        <Button variant="outline" :disabled="isLoading" @click="loadUsers">
          <RefreshCw class="size-4" :class="isLoading ? 'animate-spin' : ''" />{{ text('Muat ulang', 'Refresh') }}
        </Button>
        <Button @click="openCreateDialog">
          <Plus class="size-4" />{{ text('Tambah pengguna', 'Add user') }}
        </Button>
      </div>
    </div>

    <p v-if="pageError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">
      {{ pageError }}
    </p>

    <section class="grid gap-4 sm:grid-cols-3">
      <Card>
        <CardHeader class="flex-row items-start justify-between space-y-0">
          <div><CardDescription>{{ text('Total pengguna', 'Total users') }}</CardDescription><CardTitle class="mt-2 text-3xl">{{ isLoading ? '—' : users.length }}</CardTitle></div>
          <Users class="size-5 text-primary" />
        </CardHeader>
      </Card>
      <Card>
        <CardHeader class="flex-row items-start justify-between space-y-0">
          <div><CardDescription>{{ text('Akun aktif', 'Active accounts') }}</CardDescription><CardTitle class="mt-2 text-3xl">{{ isLoading ? '—' : activeUserCount }}</CardTitle></div>
          <UserRoundCog class="size-5 text-emerald-500" />
        </CardHeader>
      </Card>
      <Card>
        <CardHeader class="flex-row items-start justify-between space-y-0">
          <div><CardDescription>{{ text('Akun nonaktif', 'Inactive accounts') }}</CardDescription><CardTitle class="mt-2 text-3xl">{{ isLoading ? '—' : inactiveUserCount }}</CardTitle></div>
          <ShieldCheck class="size-5 text-muted-foreground" />
        </CardHeader>
      </Card>
    </section>

    <Card>
      <CardHeader>
        <CardTitle>{{ text('Daftar akun', 'Account directory') }}</CardTitle>
        <CardDescription>{{ text('Kelola role dan plant, reset kata sandi, atau nonaktifkan akun tanpa menghapus riwayat operasionalnya.', 'Manage roles and plants, reset passwords, or deactivate accounts without deleting their operational history.') }}</CardDescription>
      </CardHeader>
      <CardContent class="space-y-4">
        <div class="grid gap-3 sm:grid-cols-[minmax(0,1fr)_16rem]">
          <Input v-model="searchQuery" :placeholder="text('Cari nama, email, atau plant...', 'Search name, email, or plant...')" />
          <Select v-model="roleFilter">
            <SelectTrigger><SelectValue :placeholder="text('Semua role', 'All roles')" /></SelectTrigger>
            <SelectContent>
              <SelectItem value="all">{{ text('Semua role', 'All roles') }}</SelectItem>
              <SelectItem v-for="role in userRoleChoices" :key="role.value" :value="role.value">{{ text(role.id, role.en) }}</SelectItem>
            </SelectContent>
          </Select>
        </div>
        <div class="overflow-x-auto">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>{{ text('Pengguna', 'User') }}</TableHead>
                <TableHead>{{ text('Role', 'Role') }}</TableHead>
                <TableHead>Plant</TableHead>
                <TableHead>{{ text('Status', 'Status') }}</TableHead>
                <TableHead />
              </TableRow>
            </TableHeader>
            <TableBody>
              <TableRow v-if="isLoading"><TableCell colspan="5" class="h-20 text-center text-muted-foreground">{{ text('Memuat daftar akun...', 'Loading accounts...') }}</TableCell></TableRow>
              <TableRow v-else-if="filteredUsers.length === 0"><TableCell colspan="5" class="h-20 text-center text-muted-foreground">{{ text('Tidak ada akun yang cocok.', 'No matching accounts.') }}</TableCell></TableRow>
              <TableRow v-for="user in filteredUsers" :key="user.id">
                <TableCell>
                  <p class="font-medium">{{ user.full_name }}</p>
                  <p class="text-xs text-muted-foreground">{{ user.email }}</p>
                </TableCell>
                <TableCell><Badge variant="outline">{{ roleLabel(user.role) }}</Badge></TableCell>
                <TableCell>{{ user.plant_location || '—' }}</TableCell>
                <TableCell><Badge :variant="user.is_active ? 'secondary' : 'destructive'">{{ user.is_active ? text('Aktif', 'Active') : text('Nonaktif', 'Inactive') }}</Badge></TableCell>
                <TableCell>
                  <Button variant="outline" size="sm" @click="openUserDetails(user)">{{ text('Detail', 'Details') }}</Button>
                </TableCell>
              </TableRow>
            </TableBody>
          </Table>
        </div>
      </CardContent>
    </Card>

    <Dialog :open="isCreateDialogOpen" @update:open="handleCreateDialogOpenChange">
      <DialogContent class="max-h-[90vh] overflow-y-auto sm:max-w-xl">
        <DialogHeader>
          <DialogTitle>{{ text('Tambah pengguna', 'Add user') }}</DialogTitle>
          <DialogDescription>{{ text('Buat akun autentikasi dan profil dengan salah satu dari enam role sistem.', 'Create an authentication account and profile with one of the six system roles.') }}</DialogDescription>
        </DialogHeader>
        <form class="grid gap-4 sm:grid-cols-2" @submit.prevent="createUser">
          <div class="space-y-2">
            <Label for="super-user-name">{{ text('Nama lengkap', 'Full name') }}</Label>
            <Input id="super-user-name" v-model="createForm.fullName" maxlength="120" autocomplete="name" required />
          </div>
          <div class="space-y-2">
            <Label for="super-user-email">Email</Label>
            <Input id="super-user-email" v-model="createForm.email" type="email" maxlength="254" autocomplete="email" required />
          </div>
          <div class="space-y-2">
            <Label for="super-user-phone">{{ text('Nomor telepon', 'Phone number') }}</Label>
            <Input id="super-user-phone" v-model="createForm.phoneNumber" type="tel" maxlength="40" autocomplete="tel" />
          </div>
          <div class="space-y-2">
            <Label>{{ text('Role', 'Role') }}</Label>
            <Select v-model="createForm.role">
              <SelectTrigger><SelectValue /></SelectTrigger>
              <SelectContent>
                <SelectItem v-for="role in userRoleChoices" :key="role.value" :value="role.value">{{ text(role.id, role.en) }}</SelectItem>
              </SelectContent>
            </Select>
          </div>
          <div class="space-y-2 sm:col-span-2">
            <Label for="super-user-plant">{{ text('Plant', 'Plant') }}</Label>
            <Input id="super-user-plant" v-model="createForm.plantLocation" maxlength="80" placeholder="Jatake 1" required />
          </div>
          <div class="space-y-2">
            <Label for="super-user-password">{{ text('Kata sandi sementara', 'Temporary password') }}</Label>
            <Input id="super-user-password" v-model="createForm.password" type="password" minlength="8" maxlength="128" autocomplete="new-password" required />
          </div>
          <div class="space-y-2">
            <Label for="super-user-password-confirm">{{ text('Konfirmasi kata sandi', 'Confirm password') }}</Label>
            <Input id="super-user-password-confirm" v-model="createForm.confirmPassword" type="password" minlength="8" maxlength="128" autocomplete="new-password" required />
          </div>
          <p v-if="formError" role="alert" class="sm:col-span-2 text-sm text-destructive">{{ formError }}</p>
          <DialogFooter class="sm:col-span-2">
            <Button type="button" variant="outline" :disabled="isSubmitting" @click="handleCreateDialogOpenChange(false)">{{ text('Batal', 'Cancel') }}</Button>
            <Button type="submit" :disabled="isSubmitting">{{ isSubmitting ? text('Membuat...', 'Creating...') : text('Buat akun', 'Create account') }}</Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>

    <Dialog :open="isDetailDialogOpen" @update:open="handleDetailDialogOpenChange">
      <DialogContent class="max-h-[90vh] overflow-y-auto sm:max-w-xl">
        <DialogHeader>
          <DialogTitle>{{ selectedUser?.full_name ?? text('Detail pengguna', 'User details') }}</DialogTitle>
          <DialogDescription>{{ selectedUser?.email }}</DialogDescription>
        </DialogHeader>
        <template v-if="selectedUser">
          <div class="grid gap-3 rounded-xl border p-4 sm:grid-cols-2">
            <div><p class="text-xs text-muted-foreground">{{ text('Status akun', 'Account status') }}</p><Badge class="mt-1" :variant="selectedUser.is_active ? 'secondary' : 'destructive'">{{ selectedUser.is_active ? text('Aktif', 'Active') : text('Nonaktif', 'Inactive') }}</Badge></div>
            <div><p class="text-xs text-muted-foreground">{{ text('Nomor telepon', 'Phone number') }}</p><p class="mt-1 text-sm">{{ selectedUser.phone_number || '—' }}</p></div>
            <div><p class="text-xs text-muted-foreground">{{ text('Dibuat', 'Created') }}</p><p class="mt-1 text-sm">{{ selectedUser.created_at ? new Date(selectedUser.created_at).toLocaleString() : '—' }}</p></div>
          </div>

          <form class="space-y-4 rounded-xl border p-4" @submit.prevent="saveUserProfile">
            <h3 class="font-medium">{{ text('Role dan plant', 'Role and plant') }}</h3>
            <div class="grid gap-4 sm:grid-cols-2">
              <div class="space-y-2">
                <Label>{{ text('Role', 'Role') }}</Label>
                <Select v-model="roleDraft" :disabled="selectedUser.id === currentUser?.id || selectedRoleIsProtected">
                  <SelectTrigger><SelectValue /></SelectTrigger>
                  <SelectContent>
                    <SelectItem v-for="role in userRoleChoices" :key="role.value" :value="role.value">{{ text(role.id, role.en) }}</SelectItem>
                  </SelectContent>
                </Select>
              </div>
              <div class="space-y-2">
                <Label for="managed-user-plant">{{ text('Plant', 'Plant') }}</Label>
                <Input id="managed-user-plant" v-model="plantDraft" maxlength="80" :disabled="selectedUser.id === currentUser?.id" required />
              </div>
            </div>
            <p v-if="selectedRoleIsProtected" class="text-xs text-muted-foreground">{{ text('Role Super Admin tidak dapat diubah dari halaman ini untuk menghindari akun terakhir terkunci.', 'Super Admin roles cannot be changed here to prevent locking out the final admin.') }}</p>
            <Button type="submit" size="sm" :disabled="pendingAction !== null || selectedUser.id === currentUser?.id">
              {{ pendingAction === 'profile' ? text('Menyimpan...', 'Saving...') : text('Simpan perubahan', 'Save changes') }}
            </Button>
          </form>

          <form class="space-y-4 rounded-xl border p-4" @submit.prevent="resetUserPassword">
            <h3 class="flex items-center gap-2 font-medium"><KeyRound class="size-4" />{{ text('Reset kata sandi', 'Reset password') }}</h3>
            <div class="grid gap-4 sm:grid-cols-2">
              <div class="space-y-2">
                <Label for="managed-user-password">{{ text('Kata sandi baru', 'New password') }}</Label>
                <Input id="managed-user-password" v-model="passwordDraft" type="password" minlength="8" maxlength="128" autocomplete="new-password" required />
              </div>
              <div class="space-y-2">
                <Label for="managed-user-password-confirm">{{ text('Konfirmasi kata sandi', 'Confirm password') }}</Label>
                <Input id="managed-user-password-confirm" v-model="confirmPasswordDraft" type="password" minlength="8" maxlength="128" autocomplete="new-password" required />
              </div>
            </div>
            <Button type="submit" size="sm" variant="outline" :disabled="pendingAction !== null || selectedUser.id === currentUser?.id">
              {{ pendingAction === 'password' ? text('Mereset...', 'Resetting...') : text('Reset kata sandi', 'Reset password') }}
            </Button>
          </form>

          <p v-if="actionError" role="alert" class="text-sm text-destructive">{{ actionError }}</p>
          <DialogFooter>
            <Button
              variant="outline"
              :disabled="pendingAction !== null || selectedUser.id === currentUser?.id"
              @click="isStatusConfirmOpen = true"
            >
              {{ selectedUser.is_active ? text('Nonaktifkan akun', 'Deactivate account') : text('Aktifkan akun', 'Activate account') }}
            </Button>
            <Button variant="outline" :disabled="pendingAction !== null" @click="handleDetailDialogOpenChange(false)">{{ text('Tutup', 'Close') }}</Button>
          </DialogFooter>
        </template>
      </DialogContent>
    </Dialog>

    <Dialog :open="isStatusConfirmOpen" @update:open="isStatusConfirmOpen = $event">
      <DialogContent class="sm:max-w-md">
        <DialogHeader>
          <DialogTitle>{{ selectedUser?.is_active ? text('Nonaktifkan akun?', 'Deactivate account?') : text('Aktifkan akun?', 'Activate account?') }}</DialogTitle>
          <DialogDescription>
            {{ selectedUser?.is_active
              ? text('Pengguna tidak akan bisa masuk, tetapi data dan riwayat operasionalnya tetap disimpan.', 'The user will not be able to sign in, but their profile and operational history will be preserved.')
              : text('Pengguna akan dapat masuk kembali dengan kata sandinya.', 'The user will be able to sign in again with their password.') }}
          </DialogDescription>
        </DialogHeader>
        <DialogFooter>
          <Button variant="outline" :disabled="pendingAction === 'status'" @click="isStatusConfirmOpen = false">{{ text('Batal', 'Cancel') }}</Button>
          <Button :disabled="pendingAction === 'status'" @click="toggleUserStatus">
            {{ pendingAction === 'status' ? text('Memproses...', 'Processing...') : text('Konfirmasi', 'Confirm') }}
          </Button>
        </DialogFooter>
        <p v-if="actionError" role="alert" class="text-sm text-destructive">{{ actionError }}</p>
      </DialogContent>
    </Dialog>
  </div>
</template>
