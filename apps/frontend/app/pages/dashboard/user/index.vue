<script setup lang="ts">
import { CalendarDays, Check, Clock3, Copy, ExternalLink, Eye, Plus, RefreshCw, UserRoundPlus } from 'lucide-vue-next'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { isVisitDateTodayOrFuture } from '@/utils/guestInvitations'
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'

definePageMeta({ layout: 'dashboard' })
const supabase = useSupabaseClient()
const { language, text } = useAppLanguage()

type GuestInvitation = {
  id: string
  qr_code: string
  guest_name: string
  guest_company: string | null
  guest_phone: string | null
  guest_email: string | null
  meeting_room: string | null
  visit_date: string
  checked_in_at: string | null
  checked_out_at: string | null
  purpose: string
  status: 'invited' | 'checked_in' | 'completed' | 'cancelled'
}

const invitations = ref<GuestInvitation[]>([])
const isLoading = ref(true)
const pageError = ref('')
const copyError = ref('')
const cancelError = ref('')
const cancelSuccess = ref('')
const copiedInvitationId = ref('')
const selectedInvitation = ref<GuestInvitation | null>(null)
const dialogMode = ref<'details' | 'confirm-cancel' | null>(null)
const isCancelling = ref(false)
const realtimeError = ref('')
const arrivalNotice = ref('')
let invitationChannel: ReturnType<typeof supabase.channel> | undefined

const activeInvitations = computed(() => {
  return invitations.value
    .filter((invitation) => (
      ['invited', 'checked_in'].includes(invitation.status)
      && isVisitDateTodayOrFuture(invitation.visit_date)
    ))
    .sort((first, second) => Date.parse(first.visit_date) - Date.parse(second.visit_date))
})
function getErrorMessage(error: unknown) {
  if (error instanceof Error) return error.message
  if (typeof error === 'object' && error !== null && 'message' in error
    && typeof error.message === 'string') {
    return error.message
  }
  return text('Terjadi kesalahan. Silakan coba kembali.', 'Something went wrong. Please try again.')
}

function formatVisitDate(value: string) {
  return new Intl.DateTimeFormat(language.value === 'id' ? 'id-ID' : 'en-US', {
    dateStyle: 'medium',
    timeStyle: 'short',
    timeZone: 'Asia/Jakarta',
  }).format(new Date(value))
}

function statusLabel(status: GuestInvitation['status']) {
  const labels: Record<GuestInvitation['status'], [string, string]> = {
    invited: ['Menunggu kedatangan', 'Awaiting arrival'],
    checked_in: ['Tamu sudah tiba', 'Guest arrived'],
    completed: ['Selesai', 'Completed'],
    cancelled: ['Dibatalkan', 'Cancelled'],
  }
  return text(...labels[status])
}

async function copyInvitationLink(invitation: GuestInvitation) {
  copyError.value = ''
  copiedInvitationId.value = ''

  try {
    const invitationUrl = new URL(
      `/public/invitation/${encodeURIComponent(invitation.qr_code)}`,
      window.location.origin,
    ).toString()
    await navigator.clipboard.writeText(invitationUrl)
    copiedInvitationId.value = invitation.id
  } catch (error) {
    console.error('Unable to copy guest invitation link from dashboard', error)
    copyError.value = text(
      'Link undangan gagal disalin. Silakan coba lagi.',
      'Could not copy the invitation link. Please try again.',
    )
  }
}

function openInvitationDetails(invitation: GuestInvitation) {
  selectedInvitation.value = invitation
  dialogMode.value = 'details'
  copyError.value = ''
  cancelError.value = ''
}

function openCancelConfirmation() {
  if (selectedInvitation.value?.status !== 'invited') return
  cancelError.value = ''
  dialogMode.value = 'confirm-cancel'
}

function handleDialogOpenChange(isOpen: boolean) {
  if (!isOpen && isCancelling.value) return
  if (!isOpen) {
    dialogMode.value = null
    selectedInvitation.value = null
  }
}

function returnToInvitationDetails() {
  if (isCancelling.value || !selectedInvitation.value) return
  cancelError.value = ''
  dialogMode.value = 'details'
}

async function cancelInvitation() {
  const invitation = selectedInvitation.value
  if (!invitation || invitation.status !== 'invited') return

  isCancelling.value = true
  cancelError.value = ''
  cancelSuccess.value = ''

  try {
    const { data: authData, error: authError } = await supabase.auth.getUser()
    if (authError) throw authError
    if (!authData.user) {
      throw new Error(text('Sesi pengguna tidak ditemukan. Silakan masuk kembali.', 'User session not found. Please sign in again.'))
    }

    const { data, error } = await supabase
      .from('guest_invitations')
      .update({ status: 'cancelled' })
      .eq('id', invitation.id)
      .eq('host_id', authData.user.id)
      .eq('status', 'invited')
      .select('id')
      .maybeSingle()

    if (error) throw error
    if (!data) {
      throw new Error(text(
        'Undangan sudah berubah status atau tidak dapat dibatalkan. Muat ulang data terlebih dahulu.',
        'The invitation status changed or it can no longer be cancelled. Refresh the list first.',
      ))
    }

    invitations.value = invitations.value.map(existing => (
      existing.id === invitation.id
        ? { ...existing, status: 'cancelled' }
        : existing
    ))
    cancelSuccess.value = text(
      `Undangan untuk ${invitation.guest_name} berhasil dibatalkan.`,
      `The invitation for ${invitation.guest_name} was cancelled.`,
    )
    dialogMode.value = null
    selectedInvitation.value = null
  } catch (error) {
    console.error('Unable to cancel guest invitation', error)
    cancelError.value = getErrorMessage(error)
  } finally {
    isCancelling.value = false
  }
}

async function loadInvitations() {
  isLoading.value = true
  pageError.value = ''
  realtimeError.value = ''

  try {
    const { data: authData, error: authError } = await supabase.auth.getUser()
    if (authError) throw authError
    if (!authData.user) {
      throw new Error(text('Sesi pengguna tidak ditemukan. Silakan masuk kembali.', 'User session not found. Please sign in again.'))
    }

    const { data, error } = await supabase
      .from('guest_invitations')
      .select('id, qr_code, guest_name, guest_company, guest_phone, guest_email, meeting_room, visit_date, checked_in_at, checked_out_at, purpose, status')
      .eq('host_id', authData.user.id)
      .in('status', ['invited', 'checked_in'])
      .order('visit_date', { ascending: false })

    if (error) throw error
    invitations.value = (data ?? []) as GuestInvitation[]

    if (!invitationChannel) {
      invitationChannel = supabase
        .channel(`host-invitations-${authData.user.id}-${crypto.randomUUID()}`)
        .on(
          'postgres_changes',
          {
            event: 'UPDATE',
            schema: 'public',
            table: 'guest_invitations',
            filter: `host_id=eq.${authData.user.id}`,
          },
          (payload) => {
            const updated = payload.new as Partial<GuestInvitation>
            if (typeof updated.id !== 'string') return

            invitations.value = invitations.value.map((invitation) => (
              invitation.id === updated.id
                ? { ...invitation, ...updated } as GuestInvitation
                : invitation
            ))
            if (selectedInvitation.value?.id === updated.id) {
              selectedInvitation.value = { ...selectedInvitation.value, ...updated } as GuestInvitation
              if (dialogMode.value === 'confirm-cancel' && updated.status && updated.status !== 'invited') {
                dialogMode.value = 'details'
                cancelError.value = text(
                  'Status undangan sudah berubah sehingga pembatalan tidak dapat dilanjutkan.',
                  'The invitation status changed, so cancellation cannot continue.',
                )
              }
            }
            if (updated.status === 'checked_in' && typeof updated.guest_name === 'string') {
              arrivalNotice.value = text(
                `${updated.guest_name} telah tiba di gerbang.`,
                `${updated.guest_name} has arrived at the gate.`,
              )
            }
          },
        )
        .subscribe((status) => {
          if (status === 'CHANNEL_ERROR' || status === 'TIMED_OUT') {
            realtimeError.value = text(
              'Pemberitahuan langsung tidak tersedia. Muat ulang untuk melihat status terbaru.',
              'Live notifications are unavailable. Refresh to see the latest status.',
            )
          }
        })
    }
  } catch (error) {
    console.error('Unable to load host invitations', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

onMounted(() => {
  void loadInvitations()
})

onUnmounted(() => {
  if (invitationChannel) void supabase.removeChannel(invitationChannel)
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-4">
      <div>
        <p class="text-sm text-muted-foreground">{{ text('Area kerja host', 'Host workspace') }}</p>
        <h1 class="text-3xl font-semibold tracking-tight">{{ text('Undangan saya', 'My invitations') }}</h1>
      </div>
      <Button as-child>
        <NuxtLink to="/dashboard/user/create-invitation">
          <Plus class="size-4" />
          {{ text('Buat undangan', 'Create invitation') }}
        </NuxtLink>
      </Button>
    </div>

    <div
      v-if="arrivalNotice"
      role="status"
      class="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-emerald-500/25 bg-emerald-500/10 px-4 py-3 text-sm text-emerald-800 dark:text-emerald-300"
    >
      <span>{{ arrivalNotice }}</span>
      <Button variant="ghost" size="sm" @click="arrivalNotice = ''">
        {{ text('Tutup', 'Dismiss') }}
      </Button>
    </div>
    <p v-if="pageError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">
      {{ pageError }}
    </p>
    <p v-if="cancelSuccess" role="status" class="rounded-xl border border-emerald-500/25 bg-emerald-500/10 px-4 py-3 text-sm text-emerald-800 dark:text-emerald-300">
      {{ cancelSuccess }}
    </p>
    <p v-if="realtimeError" role="status" class="text-sm text-muted-foreground">
      {{ realtimeError }}
    </p>

    <section class="grid gap-4 md:grid-cols-2" :aria-label="text('Ringkasan undangan', 'Invitation summary')">
      <Card>
        <CardHeader>
          <CardDescription>{{ text('Undangan aktif', 'Active invitations') }}</CardDescription>
          <CardTitle class="text-3xl">{{ isLoading ? '—' : activeInvitations.length }}</CardTitle>
        </CardHeader>
        <CardContent class="pt-0"><p class="text-xs text-muted-foreground">{{ text('Kunjungan hari ini dan mendatang', 'Today’s and upcoming visits') }}</p></CardContent>
      </Card>
      <Card>
        <CardHeader>
          <CardDescription>{{ text('Tamu sudah tiba', 'Guests arrived') }}</CardDescription>
          <CardTitle class="text-3xl">{{ isLoading ? '—' : activeInvitations.filter(invitation => invitation.status === 'checked_in').length }}</CardTitle>
        </CardHeader>
        <CardContent class="pt-0"><p class="text-xs text-muted-foreground">{{ text('Status diperbarui dari gerbang', 'Status updates from the gate') }}</p></CardContent>
      </Card>
    </section>

    <Card>
      <CardHeader class="flex-row items-center justify-between space-y-0">
        <div>
          <CardTitle>{{ text('Undangan aktif', 'Active invitations') }}</CardTitle>
          <CardDescription class="mt-1">{{ text('Pantau jadwal dan status kedatangan tamu Anda.', 'Track your guests’ schedules and arrival status.') }}</CardDescription>
        </div>
        <Button variant="outline" :disabled="isLoading" @click="loadInvitations">
          <RefreshCw class="size-4" :class="isLoading ? 'animate-spin' : ''" />
          {{ text('Muat ulang', 'Refresh') }}
        </Button>
      </CardHeader>
      <CardContent>
        <Table>
          <TableHeader>
            <TableRow>
              <TableHead>{{ text('Tamu', 'Guest') }}</TableHead>
              <TableHead>{{ text('Ruang rapat', 'Meeting room') }}</TableHead>
              <TableHead>{{ text('Tanggal kunjungan', 'Visit date') }}</TableHead>
              <TableHead>{{ text('Status', 'Status') }}</TableHead>
              <TableHead>{{ text('Aksi', 'Actions') }}</TableHead>
            </TableRow>
          </TableHeader>
          <TableBody>
            <TableRow v-if="isLoading">
              <TableCell colspan="5" class="h-24 text-center text-muted-foreground">{{ text('Memuat undangan...', 'Loading invitations...') }}</TableCell>
            </TableRow>
            <TableRow v-else-if="activeInvitations.length === 0">
              <TableCell colspan="5" class="h-24 text-center text-muted-foreground">{{ text('Belum ada undangan aktif.', 'No active invitations yet.') }}</TableCell>
            </TableRow>
            <TableRow v-for="invitation in activeInvitations" :key="invitation.id">
              <TableCell>
                <span class="block font-medium">{{ invitation.guest_name }}</span>
                <span class="text-xs text-muted-foreground">{{ invitation.guest_company || text('Instansi tidak dicantumkan', 'No institution listed') }}</span>
              </TableCell>
              <TableCell>{{ invitation.meeting_room || '—' }}</TableCell>
              <TableCell>
                <span class="flex items-center gap-2"><Clock3 class="size-3.5 text-muted-foreground" />{{ formatVisitDate(invitation.visit_date) }}</span>
              </TableCell>
              <TableCell>
                <Badge :variant="invitation.status === 'checked_in' ? 'secondary' : 'outline'">{{ statusLabel(invitation.status) }}</Badge>
              </TableCell>
              <TableCell>
                <Button variant="outline" size="sm" @click="openInvitationDetails(invitation)">
                  <Eye class="size-4" />
                  {{ text('Detail', 'Details') }}
                </Button>
              </TableCell>
            </TableRow>
          </TableBody>
        </Table>
      </CardContent>
    </Card>

    <Card class="border-dashed">
      <CardContent class="flex flex-wrap items-center justify-between gap-4 p-5">
        <div class="flex items-center gap-3">
          <span class="flex size-10 items-center justify-center rounded-xl bg-primary/10 text-primary"><UserRoundPlus class="size-5" /></span>
          <div>
            <p class="font-medium">{{ text('Ada tamu yang akan berkunjung?', 'Expecting a guest?') }}</p>
            <p class="text-sm text-muted-foreground">{{ text('Buat surat undangan dan bagikan tiket QR akses gerbang.', 'Create an invitation letter and share the gate access QR ticket.') }}</p>
          </div>
        </div>
        <Button as-child variant="outline">
          <NuxtLink to="/dashboard/user/create-invitation"><Plus class="size-4" />{{ text('Undangan baru', 'New invitation') }}</NuxtLink>
        </Button>
      </CardContent>
    </Card>

    <Dialog :open="dialogMode !== null" @update:open="handleDialogOpenChange">
      <DialogContent class="max-h-[85vh] overflow-y-auto sm:max-w-2xl" :show-close-button="!isCancelling">
        <DialogHeader>
          <DialogTitle>
            {{ dialogMode === 'confirm-cancel' ? text('Batalkan undangan?', 'Cancel invitation?') : text('Detail undangan', 'Invitation details') }}
          </DialogTitle>
          <DialogDescription>
            {{ dialogMode === 'confirm-cancel'
              ? text(
                  `Undangan untuk ${selectedInvitation?.guest_name} akan dibatalkan dan tiket QR tidak lagi berlaku.`,
                  `The invitation for ${selectedInvitation?.guest_name} will be cancelled and its QR ticket will no longer be valid.`,
                )
              : text('Informasi lengkap tamu dan akses undangan.', 'Complete guest and invitation access details.') }}
          </DialogDescription>
        </DialogHeader>
        <template v-if="dialogMode === 'details' && selectedInvitation">
          <dl class="grid gap-x-4 gap-y-4 sm:grid-cols-[150px_minmax(0,1fr)]">
            <dt class="text-sm text-muted-foreground">{{ text('Nama tamu', 'Guest name') }}</dt>
            <dd class="font-medium">{{ selectedInvitation.guest_name }}</dd>
            <dt class="text-sm text-muted-foreground">{{ text('Instansi', 'Institution') }}</dt>
            <dd class="font-medium">{{ selectedInvitation.guest_company || '—' }}</dd>
            <dt class="text-sm text-muted-foreground">{{ text('Nomor telepon', 'Phone number') }}</dt>
            <dd class="font-medium">{{ selectedInvitation.guest_phone || '—' }}</dd>
            <dt class="text-sm text-muted-foreground">{{ text('Email', 'Email') }}</dt>
            <dd class="break-all font-medium">{{ selectedInvitation.guest_email || '—' }}</dd>
            <dt class="text-sm text-muted-foreground">{{ text('Ruang rapat', 'Meeting room') }}</dt>
            <dd class="font-medium">{{ selectedInvitation.meeting_room || '—' }}</dd>
            <dt class="text-sm text-muted-foreground">{{ text('Tanggal kunjungan', 'Visit date') }}</dt>
            <dd class="font-medium">{{ formatVisitDate(selectedInvitation.visit_date) }}</dd>
            <dt class="text-sm text-muted-foreground">{{ text('Waktu check-in', 'Check-in time') }}</dt>
            <dd class="font-medium">{{ selectedInvitation.checked_in_at ? formatVisitDate(selectedInvitation.checked_in_at) : '—' }}</dd>
            <dt class="text-sm text-muted-foreground">{{ text('Waktu check-out', 'Check-out time') }}</dt>
            <dd class="font-medium">{{ selectedInvitation.checked_out_at ? formatVisitDate(selectedInvitation.checked_out_at) : '—' }}</dd>
            <dt class="text-sm text-muted-foreground">{{ text('Tujuan', 'Purpose') }}</dt>
            <dd class="whitespace-pre-wrap font-medium">{{ selectedInvitation.purpose }}</dd>
            <dt class="text-sm text-muted-foreground">{{ text('Status', 'Status') }}</dt>
            <dd><Badge :variant="selectedInvitation.status === 'checked_in' ? 'secondary' : 'outline'">{{ statusLabel(selectedInvitation.status) }}</Badge></dd>
            <dt class="text-sm text-muted-foreground">{{ text('Kode tiket', 'Ticket code') }}</dt>
            <dd class="break-all font-mono text-sm">{{ selectedInvitation.qr_code }}</dd>
          </dl>
          <p v-if="copyError" role="alert" class="rounded-lg border border-red-500/20 bg-red-500/10 px-3 py-2 text-sm text-red-700 dark:text-red-300">
            {{ copyError }}
          </p>
          <DialogFooter class="flex-col-reverse gap-2 sm:flex-row sm:flex-wrap">
            <Button
              as-child
              variant="outline"
              class="border-[#FACC15] bg-[#FACC15] text-[#090909] shadow-sm hover:bg-[#FDE68A] hover:text-[#090909]"
            >
              <NuxtLink
                :to="`/public/invitation/${encodeURIComponent(selectedInvitation.qr_code)}`"
                target="_blank"
                rel="noopener noreferrer"
              >
                <ExternalLink class="size-4" />
                {{ text('Lihat tiket', 'View ticket') }}
              </NuxtLink>
            </Button>
            <Button
              variant="outline"
              :aria-label="copiedInvitationId === selectedInvitation.id ? text('Link tiket tersalin', 'Ticket link copied') : text(`Salin link undangan ${selectedInvitation.guest_name}`, `Copy ${selectedInvitation.guest_name} invitation link`)"
              @click="copyInvitationLink(selectedInvitation)"
            >
              <Check v-if="copiedInvitationId === selectedInvitation.id" class="size-4" />
              <Copy v-else class="size-4" />
              {{ copiedInvitationId === selectedInvitation.id ? text('Tersalin', 'Copied') : text('Salin link', 'Copy link') }}
            </Button>
            <Button
              v-if="selectedInvitation.status === 'invited'"
              variant="destructive"
              @click="openCancelConfirmation"
            >
              {{ text('Batalkan undangan', 'Cancel invitation') }}
            </Button>
          </DialogFooter>
        </template>
        <template v-else-if="dialogMode === 'confirm-cancel' && selectedInvitation">
          <p v-if="cancelError" role="alert" class="rounded-lg border border-red-500/20 bg-red-500/10 px-3 py-2 text-sm text-red-700 dark:text-red-300">
            {{ cancelError }}
          </p>
          <DialogFooter>
            <Button variant="outline" :disabled="isCancelling" @click="returnToInvitationDetails">
              {{ text('Kembali ke detail', 'Back to details') }}
            </Button>
            <Button variant="destructive" :disabled="isCancelling" @click="cancelInvitation">
              <RefreshCw v-if="isCancelling" class="size-4 animate-spin" />
              {{ isCancelling ? text('Membatalkan...', 'Cancelling...') : text('Ya, batalkan', 'Yes, cancel') }}
            </Button>
          </DialogFooter>
        </template>
      </DialogContent>
    </Dialog>
  </div>
</template>
