<script setup lang="ts">
import { KeyRound, LoaderCircle, RefreshCw, ShieldOff, Trash2, UserRoundPlus, Users } from 'lucide-vue-next'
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
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'

definePageMeta({ layout: 'dashboard' })
const { text } = useAppLanguage()

type OperatorRecord = {
  id: string
  email: string
  full_name: string
  phone_number: string | null
  role: 'operator_logistics'
  plant_location: string
  created_at: string | null
  is_active: boolean
}

const { showSuccess } = useSuccessModal()
const operators = ref<OperatorRecord[]>([])
const plantLocation = ref('')
const fullName = ref('')
const email = ref('')
const phoneNumber = ref('')
const password = ref('')
const selectedOperator = ref<OperatorRecord | null>(null)
const isDetailDialogOpen = ref(false)
const newOperatorPassword = ref('')
const confirmOperatorPassword = ref('')
const deleteConfirmationEmail = ref('')
const isDeleteConfirmationOpen = ref(false)
const isLoading = ref(true)
const isSubmitting = ref(false)
const pendingAction = ref<'reset-password' | 'status' | 'delete' | null>(null)
const pageError = ref('')
const formError = ref('')
const actionError = ref('')

const isOperatorActionBusy = computed(() => pendingAction.value !== null)

onMounted(() => {
  void loadOperators()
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

async function loadOperators() {
  isLoading.value = true
  pageError.value = ''

  try {
    const response = await $fetch<{ plantLocation: string, operators: OperatorRecord[] }>(
      '/api/admin-logistics/operators',
    )
    plantLocation.value = response.plantLocation
    operators.value = response.operators
  } catch (error) {
    console.error('Unable to load logistics operators', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

async function createOperator() {
  isSubmitting.value = true
  formError.value = ''

  try {
    const response = await $fetch<{ operator: Omit<OperatorRecord, 'is_active'> }>('/api/admin-logistics/operators', {
      method: 'POST',
      body: {
        email: email.value,
        full_name: fullName.value,
        phone_number: phoneNumber.value,
        password: password.value,
      },
    })

    operators.value = [...operators.value, { ...response.operator, is_active: true }]
      .sort((first, second) => first.full_name.localeCompare(second.full_name))
    showSuccess(text(`Akun operator ${response.operator.full_name} berhasil dibuat.`, `Operator account ${response.operator.full_name} was created successfully.`))
    fullName.value = ''
    email.value = ''
    phoneNumber.value = ''
    password.value = ''
  } catch (error) {
    console.error('Unable to create logistics operator', error)
    formError.value = getErrorMessage(error)
  } finally {
    isSubmitting.value = false
  }
}

function openOperatorDetails(operator: OperatorRecord) {
  selectedOperator.value = operator
  newOperatorPassword.value = ''
  confirmOperatorPassword.value = ''
  deleteConfirmationEmail.value = ''
  isDeleteConfirmationOpen.value = false
  actionError.value = ''
  isDetailDialogOpen.value = true
}

function handleDetailsDialogOpenChange(open: boolean) {
  if (!open && isOperatorActionBusy.value) return
  isDetailDialogOpen.value = open
  if (!open) {
    selectedOperator.value = null
    isDeleteConfirmationOpen.value = false
    actionError.value = ''
  }
}

async function resetOperatorPassword() {
  const operator = selectedOperator.value
  if (!operator) return
  if (newOperatorPassword.value.length < 8 || newOperatorPassword.value.length > 128) {
    actionError.value = text('Kata sandi harus terdiri dari 8–128 karakter.', 'Password must be 8–128 characters long.')
    return
  }
  if (newOperatorPassword.value !== confirmOperatorPassword.value) {
    actionError.value = text('Konfirmasi kata sandi tidak cocok.', 'Password confirmation does not match.')
    return
  }

  pendingAction.value = 'reset-password'
  actionError.value = ''
  try {
    await $fetch(`/api/admin-logistics/operators/${encodeURIComponent(operator.id)}/password`, {
      method: 'PATCH',
      body: { password: newOperatorPassword.value },
    })
    newOperatorPassword.value = ''
    confirmOperatorPassword.value = ''
    showSuccess(text(`Kata sandi akun ${operator.full_name} berhasil direset.`, `Password for ${operator.full_name}'s account was reset successfully.`))
  } catch (error) {
    console.error('Unable to reset logistics operator password', error)
    actionError.value = getErrorMessage(error)
  } finally {
    pendingAction.value = null
  }
}

async function toggleOperatorStatus() {
  const operator = selectedOperator.value
  if (!operator) return

  pendingAction.value = 'status'
  actionError.value = ''
  try {
    const response = await $fetch<{ is_active: boolean }>(
      `/api/admin-logistics/operators/${encodeURIComponent(operator.id)}/status`,
      {
        method: 'PATCH',
        body: { is_active: !operator.is_active },
      },
    )

    operators.value = operators.value.map(existing => (
      existing.id === operator.id ? { ...existing, is_active: response.is_active } : existing
    ))
    selectedOperator.value = { ...operator, is_active: response.is_active }
    showSuccess(text(
      `Akun ${operator.full_name} berhasil ${response.is_active ? 'diaktifkan' : 'dinonaktifkan'}.`,
      `${operator.full_name}'s account was ${response.is_active ? 'activated' : 'deactivated'} successfully.`,
    ))
  } catch (error) {
    console.error('Unable to update logistics operator status', error)
    actionError.value = getErrorMessage(error)
  } finally {
    pendingAction.value = null
  }
}

async function deleteOperator() {
  const operator = selectedOperator.value
  if (!operator || deleteConfirmationEmail.value.trim().toLowerCase() !== operator.email.toLowerCase()) return

  pendingAction.value = 'delete'
  actionError.value = ''
  try {
    await $fetch(`/api/admin-logistics/operators/${encodeURIComponent(operator.id)}`, {
      method: 'DELETE',
    })
    operators.value = operators.value.filter(existing => existing.id !== operator.id)
    selectedOperator.value = null
    isDeleteConfirmationOpen.value = false
    isDetailDialogOpen.value = false
    showSuccess(text(`Akun ${operator.full_name} berhasil dihapus.`, `Account ${operator.full_name} was deleted successfully.`))
  } catch (error) {
    console.error('Unable to delete logistics operator', error)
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
        <p class="text-sm text-muted-foreground">
          {{ text('Operasional logistik', 'Logistics operations') }}<span v-if="plantLocation"> · {{ plantLocation }}</span>
        </p>
        <h1 class="text-3xl font-semibold tracking-tight">{{ text('Akun operator', 'Operator accounts') }}</h1>
      </div>
      <Button variant="outline" :disabled="isLoading || isSubmitting" @click="loadOperators">
        <RefreshCw class="size-4" :class="isLoading ? 'animate-spin' : ''" />
        {{ text('Muat ulang', 'Refresh') }}
      </Button>
    </div>

    <p
      v-if="pageError"
      role="alert"
      class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300"
    >
      {{ pageError }}
    </p>

    <div class="grid gap-6 xl:grid-cols-[minmax(0,1fr)_minmax(0,1.5fr)]">
      <Card class="h-fit">
        <CardHeader>
          <CardTitle class="flex items-center gap-2"><UserRoundPlus class="size-5" /> {{ text('Tambah akun operator', 'Add operator account') }}</CardTitle>
          <CardDescription>
            {{ text(`Akun dibuat khusus untuk peran Operator Yard dan plant ${plantLocation || 'akun ini'}.`, `This account is for the Yard Operator role at ${plantLocation || 'this plant'}.`) }}
          </CardDescription>
        </CardHeader>
        <CardContent>
          <form class="space-y-4" @submit.prevent="createOperator">
            <div class="space-y-2">
              <Label for="operator-name">{{ text('Nama lengkap', 'Full name') }}</Label>
              <Input id="operator-name" v-model="fullName" maxlength="120" autocomplete="name" required />
            </div>
            <div class="space-y-2">
              <Label for="operator-email">Email</Label>
              <Input id="operator-email" v-model="email" type="email" autocomplete="email" required />
            </div>
            <div class="space-y-2">
              <Label for="operator-phone">{{ text('Nomor telepon', 'Phone number') }}</Label>
              <Input id="operator-phone" v-model="phoneNumber" type="tel" maxlength="40" autocomplete="tel" />
            </div>
            <div class="space-y-2">
              <Label for="operator-password">{{ text('Kata sandi awal', 'Initial password') }}</Label>
              <Input
                id="operator-password"
                v-model="password"
                type="password"
                minlength="8"
                maxlength="128"
                autocomplete="new-password"
                required
              />
              <p class="text-xs text-muted-foreground">{{ text('Minimal 8 karakter. Sampaikan kata sandi ini secara aman kepada operator.', 'At least 8 characters. Share this password securely with the operator.') }}</p>
            </div>
            <p v-if="formError" role="alert" class="text-sm text-red-600 dark:text-red-400">
              {{ formError }}
            </p>
            <Button class="w-full" type="submit" :disabled="isSubmitting || isLoading || !plantLocation">
              <LoaderCircle v-if="isSubmitting" class="size-4 animate-spin" />
              {{ isSubmitting ? text('Membuat akun...', 'Creating account...') : text('Buat akun operator', 'Create operator account') }}
            </Button>
          </form>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle class="flex items-center gap-2"><Users class="size-5" /> {{ text('Operator terdaftar', 'Registered operators') }}</CardTitle>
          <CardDescription>{{ text(`Daftar operator yang ditugaskan ke plant ${plantLocation || 'akun ini'}.`, `Operators assigned to ${plantLocation || 'this plant'}.`) }}</CardDescription>
        </CardHeader>
        <CardContent>
          <div class="overflow-x-auto">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>{{ text('Nama', 'Name') }}</TableHead>
                  <TableHead>Email</TableHead>
                  <TableHead>{{ text('Telepon', 'Phone') }}</TableHead>
                  <TableHead>{{ text('Status akun', 'Account status') }}</TableHead>
                  <TableHead class="text-right">{{ text('Aksi', 'Actions') }}</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                <TableRow v-if="isLoading">
                  <TableCell colspan="5" class="py-8 text-center text-muted-foreground">
                    <LoaderCircle class="mr-2 inline size-4 animate-spin" />
                    {{ text('Memuat operator...', 'Loading operators...') }}
                  </TableCell>
                </TableRow>
                <TableRow v-else-if="pageError">
                  <TableCell colspan="5" class="py-8 text-center text-muted-foreground">
                    {{ text('Data operator tidak dapat ditampilkan.', 'Operator data could not be displayed.') }}
                  </TableCell>
                </TableRow>
                <TableRow v-else-if="operators.length === 0">
                  <TableCell colspan="5" class="py-8 text-center text-muted-foreground">
                    {{ text('Belum ada operator untuk plant ini.', 'There are no operators at this plant yet.') }}
                  </TableCell>
                </TableRow>
                <TableRow v-for="operator in operators" v-else :key="operator.id">
                  <TableCell class="font-medium">{{ operator.full_name }}</TableCell>
                  <TableCell>{{ operator.email }}</TableCell>
                  <TableCell>{{ operator.phone_number || '—' }}</TableCell>
                  <TableCell>
                    <Badge :variant="operator.is_active ? 'secondary' : 'outline'">
                      {{ operator.is_active ? text('Aktif', 'Active') : text('Nonaktif', 'Inactive') }}
                    </Badge>
                  </TableCell>
                  <TableCell class="text-right">
                    <Button
                      variant="outline"
                      size="sm"
                      :disabled="isOperatorActionBusy"
                      @click="openOperatorDetails(operator)"
                    >
                      {{ text('Detail', 'Details') }}
                    </Button>
                  </TableCell>
                </TableRow>
              </TableBody>
            </Table>
          </div>
        </CardContent>
      </Card>
    </div>

    <Dialog :open="isDetailDialogOpen" @update:open="handleDetailsDialogOpenChange">
      <DialogContent class="max-h-[90vh] overflow-y-auto sm:max-w-xl">
        <DialogHeader>
          <DialogTitle>{{ text('Detail akun operator', 'Operator account details') }}</DialogTitle>
          <DialogDescription>
            {{ text(`Atur akses dan kata sandi ${selectedOperator?.full_name || 'operator'}.`, `Manage access and password for ${selectedOperator?.full_name || 'the operator'}.`) }}
          </DialogDescription>
        </DialogHeader>

        <template v-if="selectedOperator">
          <div class="rounded-xl border bg-muted/20 p-4">
            <div class="flex flex-wrap items-center justify-between gap-3">
              <div class="min-w-0">
                <p class="font-semibold">{{ selectedOperator.full_name }}</p>
                <p class="truncate text-sm text-muted-foreground">{{ selectedOperator.email }}</p>
                <p class="mt-1 text-xs text-muted-foreground">
                  {{ selectedOperator.phone_number || text('Telepon belum diisi', 'Phone not provided') }} · {{ selectedOperator.plant_location }}
                </p>
              </div>
              <Badge :variant="selectedOperator.is_active ? 'secondary' : 'outline'">
                {{ selectedOperator.is_active ? text('Aktif', 'Active') : text('Nonaktif', 'Inactive') }}
              </Badge>
            </div>
          </div>

          <p v-if="actionError" role="alert" class="text-sm text-red-600 dark:text-red-400">
            {{ actionError }}
          </p>

          <section class="space-y-3 rounded-xl border p-4">
            <div class="flex items-center gap-2">
              <KeyRound class="size-4 text-muted-foreground" />
              <h3 class="font-medium">{{ text('Atur ulang kata sandi', 'Reset password') }}</h3>
            </div>
            <form class="space-y-3" @submit.prevent="resetOperatorPassword">
              <div class="space-y-2">
                <Label for="operator-new-password">{{ text('Kata sandi baru', 'New password') }}</Label>
                <Input
                  id="operator-new-password"
                  v-model="newOperatorPassword"
                  type="password"
                  minlength="8"
                  maxlength="128"
                  autocomplete="new-password"
                  required
                />
              </div>
              <div class="space-y-2">
                <Label for="operator-confirm-password">{{ text('Konfirmasi kata sandi', 'Confirm password') }}</Label>
                <Input
                  id="operator-confirm-password"
                  v-model="confirmOperatorPassword"
                  type="password"
                  minlength="8"
                  maxlength="128"
                  autocomplete="new-password"
                  required
                />
              </div>
              <Button
                type="submit"
                variant="secondary"
                :disabled="isOperatorActionBusy || newOperatorPassword.length < 8 || newOperatorPassword !== confirmOperatorPassword"
              >
                <LoaderCircle v-if="pendingAction === 'reset-password'" class="size-4 animate-spin" />
                {{ pendingAction === 'reset-password' ? text('Mereset...', 'Resetting...') : text('Atur ulang kata sandi', 'Reset password') }}
              </Button>
            </form>
          </section>

          <section class="flex flex-wrap items-center justify-between gap-3 rounded-xl border p-4">
            <div class="flex items-center gap-2">
              <ShieldOff class="size-4 text-muted-foreground" />
              <div>
                <h3 class="font-medium">{{ text('Status akun', 'Account status') }}</h3>
                <p class="text-xs text-muted-foreground">
                  {{ selectedOperator.is_active ? text('Operator dapat masuk ke aplikasi.', 'The operator can sign in to the application.') : text('Operator tidak dapat masuk ke aplikasi.', 'The operator cannot sign in to the application.') }}
                </p>
              </div>
            </div>
            <Button
              :variant="selectedOperator.is_active ? 'destructive' : 'secondary'"
              :disabled="isOperatorActionBusy"
              @click="toggleOperatorStatus"
            >
              <LoaderCircle v-if="pendingAction === 'status'" class="size-4 animate-spin" />
              {{ pendingAction === 'status'
                ? text('Memproses...', 'Processing...')
                : selectedOperator.is_active
                  ? text('Nonaktifkan akun', 'Deactivate account')
                  : text('Aktifkan akun', 'Activate account') }}
            </Button>
          </section>

          <section class="space-y-3 rounded-xl border border-destructive/30 p-4">
            <div class="flex items-center gap-2">
              <Trash2 class="size-4 text-destructive" />
              <h3 class="font-medium">{{ text('Hapus akun', 'Delete account') }}</h3>
            </div>
            <p class="text-sm text-muted-foreground">
              {{ text('Akun akan dihapus permanen. Riwayat persetujuan tetap menyimpan nama approver.', 'The account will be permanently deleted. Approval history will retain the approver name.') }}
            </p>
            <Button
              v-if="!isDeleteConfirmationOpen"
              variant="destructive"
              :disabled="isOperatorActionBusy"
              @click="isDeleteConfirmationOpen = true"
            >
              {{ text('Hapus akun operator', 'Delete operator account') }}
            </Button>
            <div v-else class="space-y-3">
              <p class="text-sm">
                {{ text('Ketik email', 'Type the email') }} <span class="font-semibold">{{ selectedOperator.email }}</span> {{ text('untuk mengonfirmasi.', 'to confirm.') }}
              </p>
              <Input
                v-model="deleteConfirmationEmail"
                :disabled="isOperatorActionBusy"
                autocomplete="off"
                :aria-label="text('Konfirmasi email untuk menghapus akun', 'Confirm email to delete account')"
              />
              <div class="flex flex-wrap justify-end gap-2">
                <Button
                  variant="outline"
                  :disabled="isOperatorActionBusy"
                  @click="isDeleteConfirmationOpen = false"
                >
                  {{ text('Batal', 'Cancel') }}
                </Button>
                <Button
                  variant="destructive"
                  :disabled="isOperatorActionBusy || deleteConfirmationEmail.trim().toLowerCase() !== selectedOperator.email.toLowerCase()"
                  @click="deleteOperator"
                >
                  <LoaderCircle v-if="pendingAction === 'delete'" class="size-4 animate-spin" />
                  {{ pendingAction === 'delete' ? text('Menghapus...', 'Deleting...') : text('Ya, hapus permanen', 'Yes, delete permanently') }}
                </Button>
              </div>
            </div>
          </section>
        </template>

        <DialogFooter>
          <Button variant="outline" :disabled="isOperatorActionBusy" @click="handleDetailsDialogOpenChange(false)">
            {{ text('Tutup', 'Close') }}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  </div>
</template>
