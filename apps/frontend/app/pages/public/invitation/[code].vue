<script setup lang="ts">
import { CalendarDays, Printer } from 'lucide-vue-next'
import QRCode from 'qrcode'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import {
  getEffectiveGuestInvitationStatus,
  type GuestInvitationDisplayStatus,
} from '@/utils/guestInvitations'

definePageMeta({ layout: 'default' })
const supabase = useSupabaseClient()
const route = useRoute()
const { language, text } = useAppLanguage()

type PublicInvitation = {
  qr_code: string
  guest_name: string
  guest_company: string | null
  meeting_room: string | null
  visit_date: string
  purpose: string
  status: 'invited' | 'checked_in' | 'completed' | 'cancelled'
}

const invitation = ref<PublicInvitation | null>(null)
const isLoading = ref(true)
const pageError = ref('')
const qrCodeDataUrl = ref('')
const qrError = ref('')
const effectiveInvitationStatus = computed(() => (
  invitation.value
    ? getEffectiveGuestInvitationStatus(invitation.value.status, invitation.value.visit_date)
    : null
))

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
    dateStyle: 'full',
    timeStyle: 'short',
    timeZone: 'Asia/Jakarta',
  }).format(new Date(value))
}

const statusLabel = computed(() => {
  if (!effectiveInvitationStatus.value) return ''
  const labels: Record<GuestInvitationDisplayStatus, [string, string]> = {
    invited: ['Undangan aktif', 'Invitation active'],
    checked_in: ['Tamu sudah tiba', 'Guest arrived'],
    completed: ['Kunjungan selesai', 'Visit completed'],
    cancelled: ['Undangan dibatalkan', 'Invitation cancelled'],
    expired: ['Kedaluwarsa', 'Expired'],
  }
  return text(...labels[effectiveInvitationStatus.value])
})

function printInvitation() {
  window.print()
}

async function loadInvitation() {
  isLoading.value = true
  pageError.value = ''
  qrError.value = ''
  qrCodeDataUrl.value = ''

  try {
    const code = Array.isArray(route.params.code) ? route.params.code[0] : route.params.code
    if (typeof code !== 'string' || !code) {
      throw new Error(text('Kode undangan tidak valid.', 'Invalid invitation code.'))
    }

    const { data, error } = await supabase
      .from('guest_invitations')
      .select('qr_code, guest_name, guest_company, meeting_room, visit_date, purpose, status')
      .eq('qr_code', code)
      .maybeSingle()

    if (error) throw error
    if (!data) {
      pageError.value = text('Tiket undangan tidak ditemukan atau sudah tidak tersedia.', 'Invitation ticket was not found or is no longer available.')
      return
    }
    invitation.value = data as PublicInvitation

    if (getEffectiveGuestInvitationStatus(data.status, data.visit_date) !== 'expired') {
      try {
        qrCodeDataUrl.value = await QRCode.toDataURL(data.qr_code, {
          errorCorrectionLevel: 'M',
          margin: 3,
          width: 420,
          color: { dark: '#18181B', light: '#FFFFFF' },
        })
      } catch (error) {
        console.error('Unable to generate QR code for guest invitation ticket', error)
        qrError.value = text(
          'QR Code gagal dibuat. Tunjukkan kode tiket kepada petugas gate.',
          'The QR code could not be generated. Show the ticket code to the gate officer.',
        )
      }
    }
  } catch (error) {
    console.error('Unable to load public guest invitation', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

onMounted(() => {
  void loadInvitation()
})
</script>

<template>
  <main class="min-h-screen bg-background px-4 py-10 sm:px-6">
    <div class="mx-auto max-w-2xl">
      <Card class="overflow-hidden">
        <div class="h-2 bg-primary" />
        <CardHeader class="space-y-4 pb-4">
          <div class="flex items-start justify-between gap-4">
            <div>
              <p class="text-xs font-semibold uppercase tracking-[0.2em] text-muted-foreground">ENTRIVA · PLANT ACCESS</p>
              <CardTitle class="mt-3 text-2xl sm:text-3xl">{{ text('Surat Undangan Kunjungan', 'Visit Invitation') }}</CardTitle>
              <CardDescription class="mt-2">{{ text('Tunjukkan tiket ini kepada petugas gerbang saat kedatangan.', 'Present this ticket to the gate officer upon arrival.') }}</CardDescription>
            </div>
            <Badge v-if="invitation" :variant="effectiveInvitationStatus === 'expired' ? 'destructive' : 'outline'">{{ statusLabel }}</Badge>
          </div>
        </CardHeader>
        <CardContent>
          <div v-if="isLoading" class="py-12 text-center text-sm text-muted-foreground">
            {{ text('Memuat tiket undangan...', 'Loading invitation ticket...') }}
          </div>
          <div v-else-if="pageError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">
            {{ pageError }}
          </div>
          <template v-else-if="invitation">
            <div class="space-y-5 border-y py-6">
              <p class="text-sm leading-7 text-muted-foreground">
                {{ text('Dengan hormat,', 'Dear Guest,') }}<br>
                {{ text('Anda diundang untuk mengunjungi fasilitas kami dengan rincian sebagai berikut:', 'You are invited to visit our facility with the following details:') }}
              </p>
              <dl class="grid gap-4 sm:grid-cols-[160px_1fr]">
                <dt class="text-sm text-muted-foreground">{{ text('Nama tamu', 'Guest name') }}</dt>
                <dd class="font-medium">{{ invitation.guest_name }}</dd>
                <dt class="text-sm text-muted-foreground">{{ text('Instansi', 'Institution') }}</dt>
                <dd class="font-medium">{{ invitation.guest_company || '—' }}</dd>
                <dt class="text-sm text-muted-foreground">{{ text('Waktu kunjungan', 'Visit date') }}</dt>
                <dd class="flex items-center gap-2 font-medium"><CalendarDays class="size-4 text-muted-foreground" />{{ formatVisitDate(invitation.visit_date) }}</dd>
                <dt class="text-sm text-muted-foreground">{{ text('Ruang rapat', 'Meeting room') }}</dt>
                <dd class="font-medium">{{ invitation.meeting_room || '—' }}</dd>
                <dt class="text-sm text-muted-foreground">{{ text('Tujuan', 'Purpose') }}</dt>
                <dd class="font-medium">{{ invitation.purpose }}</dd>
              </dl>
            </div>

            <section class="flex flex-col items-center gap-3 border-b py-6 text-center">
              <div v-if="qrCodeDataUrl && effectiveInvitationStatus !== 'expired'" class="rounded-xl border bg-white p-3">
                <img
                  :src="qrCodeDataUrl"
                  :alt="text('QR Code akses gerbang untuk tamu', 'Guest gate access QR code')"
                  class="size-56 object-contain"
                >
              </div>
              <p v-if="effectiveInvitationStatus === 'expired'" role="status" class="text-sm text-destructive">
                {{ text('Undangan ini kedaluwarsa karena tanggal kunjungan sudah lewat. QR tidak dapat digunakan; minta host membuat undangan baru.', 'This invitation expired because its visit date has passed. The QR code is no longer valid; ask the host to create a new invitation.') }}
              </p>
              <p v-else-if="qrError" role="alert" class="text-sm text-amber-700 dark:text-amber-300">{{ qrError }}</p>
              <p v-else class="text-sm text-muted-foreground">{{ text('Pindai QR ini di gerbang saat kedatangan.', 'Scan this QR code at the gate upon arrival.') }}</p>
            </section>

            <div class="mt-5 flex flex-wrap items-end justify-between gap-4">
              <div>
                <p class="text-xs text-muted-foreground">{{ text('Kode tiket akses gerbang', 'Gate access ticket code') }}</p>
                <p class="mt-1 break-all font-mono text-sm font-semibold">{{ invitation.qr_code }}</p>
              </div>
              <Button variant="outline" class="print:hidden" @click="printInvitation">
                <Printer class="size-4" />{{ text('Cetak undangan', 'Print invitation') }}
              </Button>
            </div>
            <p class="mt-6 text-xs leading-5 text-muted-foreground">
              {{ effectiveInvitationStatus === 'expired'
                ? text('Untuk tanggal kunjungan baru, host perlu membuat undangan baru.', 'For a new visit date, the host needs to create a new invitation.')
                : text('Tiket ini hanya berlaku sesuai jadwal kunjungan. Hubungi host jika terdapat perubahan.', 'This ticket is valid only for the scheduled visit. Contact your host if details need to change.') }}
            </p>
          </template>
        </CardContent>
      </Card>
    </div>
  </main>
</template>

<style>
@media print {
  body {
    background: white !important;
  }
}
</style>
