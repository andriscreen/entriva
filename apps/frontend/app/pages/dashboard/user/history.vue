<script setup lang="ts">
import { Check, Copy, ExternalLink, Eye, History, RefreshCw } from 'lucide-vue-next'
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
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'
import {
  getEffectiveGuestInvitationStatus,
  isVisitDateTodayOrFuture,
  type GuestInvitationDisplayStatus,
} from '@/utils/guestInvitations'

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
const copiedInvitationId = ref('')
const selectedInvitation = ref<GuestInvitation | null>(null)
const isDetailOpen = ref(false)

const visitHistory = computed(() => invitations.value.filter(invitation => (
  !['invited', 'checked_in'].includes(invitation.status)
  || !isVisitDateTodayOrFuture(invitation.visit_date)
)))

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

function statusLabel(status: GuestInvitationDisplayStatus) {
  const labels: Record<GuestInvitationDisplayStatus, [string, string]> = {
    invited: ['Menunggu kedatangan', 'Awaiting arrival'],
    checked_in: ['Tamu sudah tiba', 'Guest arrived'],
    completed: ['Selesai', 'Completed'],
    cancelled: ['Dibatalkan', 'Cancelled'],
    expired: ['Kedaluwarsa', 'Expired'],
  }
  return text(...labels[status])
}

function openInvitationDetails(invitation: GuestInvitation) {
  selectedInvitation.value = invitation
  copyError.value = ''
  isDetailOpen.value = true
}

function handleDetailDialogOpenChange(isOpen: boolean) {
  isDetailOpen.value = isOpen
  if (!isOpen) selectedInvitation.value = null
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
    console.error('Unable to copy guest invitation link from visit history', error)
    copyError.value = text(
      'Link undangan gagal disalin. Silakan coba lagi.',
      'Could not copy the invitation link. Please try again.',
    )
  }
}

async function loadVisitHistory() {
  isLoading.value = true
  pageError.value = ''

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
      .order('visit_date', { ascending: false })

    if (error) throw error
    invitations.value = (data ?? []) as GuestInvitation[]
  } catch (error) {
    console.error('Unable to load host visit history', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

onMounted(() => {
  void loadVisitHistory()
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-4">
      <div>
        <p class="text-sm text-muted-foreground">{{ text('Area kerja host', 'Host workspace') }}</p>
        <h1 class="text-3xl font-semibold tracking-tight">{{ text('Riwayat kunjungan', 'Visit history') }}</h1>
      </div>
      <Button variant="outline" :disabled="isLoading" @click="loadVisitHistory">
        <RefreshCw class="size-4" :class="isLoading ? 'animate-spin' : ''" />
        {{ text('Muat ulang', 'Refresh') }}
      </Button>
    </div>

    <p v-if="pageError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">
      {{ pageError }}
    </p>
    <Card>
      <CardHeader>
        <CardTitle class="flex items-center gap-2"><History class="size-5" />{{ text('Kunjungan terdahulu', 'Past visits') }}</CardTitle>
        <CardDescription>{{ text('Kunjungan yang sudah selesai, tanggalnya berlalu, atau undangannya dibatalkan.', 'Completed visits, past dates, and cancelled invitations.') }}</CardDescription>
      </CardHeader>
      <CardContent>
        <Table>
          <TableHeader>
            <TableRow>
              <TableHead>{{ text('Tamu', 'Guest') }}</TableHead>
              <TableHead>{{ text('Ruang rapat', 'Meeting room') }}</TableHead>
              <TableHead>{{ text('Tanggal kunjungan', 'Visit date') }}</TableHead>
              <TableHead>{{ text('Status', 'Status') }}</TableHead>
              <TableHead />
            </TableRow>
          </TableHeader>
          <TableBody>
            <TableRow v-if="isLoading">
              <TableCell colspan="5" class="h-24 text-center text-muted-foreground">{{ text('Memuat riwayat...', 'Loading history...') }}</TableCell>
            </TableRow>
            <TableRow v-else-if="visitHistory.length === 0">
              <TableCell colspan="5" class="h-24 text-center text-muted-foreground">
                <span class="flex items-center justify-center gap-2"><History class="size-4" />{{ text('Belum ada riwayat kunjungan.', 'No visit history yet.') }}</span>
              </TableCell>
            </TableRow>
            <TableRow v-for="invitation in visitHistory" :key="invitation.id">
              <TableCell>
                <span class="block font-medium">{{ invitation.guest_name }}</span>
                <span class="block text-xs text-muted-foreground">{{ invitation.guest_company || text('Instansi tidak dicantumkan', 'No institution listed') }}</span>
                <span v-if="invitation.guest_email" class="block text-xs text-muted-foreground">{{ invitation.guest_email }}</span>
              </TableCell>
              <TableCell>{{ invitation.meeting_room || '—' }}</TableCell>
              <TableCell>{{ formatVisitDate(invitation.visit_date) }}</TableCell>
              <TableCell>
                <Badge :variant="getEffectiveGuestInvitationStatus(invitation.status, invitation.visit_date) === 'expired' ? 'destructive' : 'outline'">
                  {{ statusLabel(getEffectiveGuestInvitationStatus(invitation.status, invitation.visit_date)) }}
                </Badge>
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

    <Dialog :open="isDetailOpen" @update:open="handleDetailDialogOpenChange">
      <DialogContent class="max-h-[85vh] overflow-y-auto sm:max-w-2xl">
        <DialogHeader>
          <DialogTitle>{{ text('Detail kunjungan', 'Visit details') }}</DialogTitle>
          <DialogDescription>{{ text('Informasi lengkap tamu dan akses undangan.', 'Complete guest and invitation access details.') }}</DialogDescription>
        </DialogHeader>
        <template v-if="selectedInvitation">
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
            <dd>
              <Badge
                :variant="getEffectiveGuestInvitationStatus(selectedInvitation.status, selectedInvitation.visit_date) === 'expired'
                  ? 'destructive'
                  : selectedInvitation.status === 'checked_in' ? 'secondary' : 'outline'"
              >
                {{ statusLabel(getEffectiveGuestInvitationStatus(selectedInvitation.status, selectedInvitation.visit_date)) }}
              </Badge>
            </dd>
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
          </DialogFooter>
        </template>
      </DialogContent>
    </Dialog>
  </div>
</template>
