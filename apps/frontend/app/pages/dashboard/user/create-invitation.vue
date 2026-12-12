<script setup lang="ts">
import { ArrowLeft, Check, Copy, Download, LoaderCircle, QrCode, Send } from 'lucide-vue-next'
import QRCode from 'qrcode'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select'

definePageMeta({ layout: 'dashboard' })
const supabase = useSupabaseClient()
const { text } = useAppLanguage()

const guestName = ref('')
const guestCompany = ref('')
const guestPhone = ref('')
const guestEmail = ref('')
const meetingRoomId = ref('')
const visitDate = ref('')
const purpose = ref('')
type MeetingRoomOption = {
  id: string
  name: string
  plant_location: string
  capacity: number | null
}

const meetingRooms = ref<MeetingRoomOption[]>([])
const isLoadingMeetingRooms = ref(true)
const meetingRoomError = ref('')
const isSubmitting = ref(false)
const formError = ref('')
const qrError = ref('')
const copyError = ref('')
const linkCopied = ref(false)
const invitationUrl = ref('')
const qrCodeDataUrl = ref('')
const createdInvitation = ref<{ id: string; qr_code: string } | null>(null)
const minimumVisitDate = ref('')
const selectedMeetingRoom = computed(() => (
  meetingRooms.value.find(room => room.id === meetingRoomId.value) ?? null
))

function getErrorMessage(error: unknown) {
  if (error instanceof Error) return error.message
  if (typeof error === 'object' && error !== null && 'message' in error
    && typeof error.message === 'string') {
    return error.message
  }
  return text('Terjadi kesalahan. Silakan coba kembali.', 'Something went wrong. Please try again.')
}

function toLocalDateTimeValue(value: Date) {
  const localDate = new Date(value.getTime() - value.getTimezoneOffset() * 60_000)
  return localDate.toISOString().slice(0, 16)
}

async function createInvitation() {
  const meetingRoom = selectedMeetingRoom.value
  if (!meetingRoom) {
    formError.value = text('Pilih ruang rapat yang tersedia.', 'Select an available meeting room.')
    return
  }

  isSubmitting.value = true
  formError.value = ''
  qrError.value = ''
  copyError.value = ''

  try {
    const { data: authData, error: authError } = await supabase.auth.getUser()
    if (authError) throw authError
    if (!authData.user) {
      throw new Error(text('Sesi pengguna tidak ditemukan. Silakan masuk kembali.', 'User session not found. Please sign in again.'))
    }

    const qrCode = crypto.randomUUID()
    const { data, error } = await supabase
      .from('guest_invitations')
      .insert({
        qr_code: qrCode,
        guest_name: guestName.value.trim(),
        guest_company: guestCompany.value.trim(),
        guest_phone: guestPhone.value.trim(),
        guest_email: guestEmail.value.trim(),
        meeting_room_id: meetingRoom.id,
        meeting_room: `${meetingRoom.name} · ${meetingRoom.plant_location}`,
        host_id: authData.user.id,
        visit_date: new Date(visitDate.value).toISOString(),
        purpose: purpose.value.trim(),
      })
      .select('id, qr_code')
      .single()

    if (error) throw error
    if (!data) throw new Error(text('Undangan tersimpan tanpa data tiket.', 'The invitation was saved without ticket details.'))

    createdInvitation.value = data
    invitationUrl.value = new URL(
      `/public/invitation/${encodeURIComponent(data.qr_code)}`,
      window.location.origin,
    ).toString()

    try {
      qrCodeDataUrl.value = await QRCode.toDataURL(invitationUrl.value, {
        errorCorrectionLevel: 'M',
        margin: 3,
        width: 420,
        color: { dark: '#18181B', light: '#FFFFFF' },
      })
    } catch (error) {
      console.error('Unable to generate guest invitation QR code', error)
      qrError.value = text(
        'Undangan berhasil dibuat, tetapi QR gagal dibuat. Gunakan tautan tiket di bawah.',
        'The invitation was created, but the QR code could not be generated. Use the ticket link below.',
      )
    }
  } catch (error) {
    console.error('Unable to create guest invitation', error)
    formError.value = getErrorMessage(error)
  } finally {
    isSubmitting.value = false
  }
}

async function loadMeetingRooms() {
  isLoadingMeetingRooms.value = true
  meetingRoomError.value = ''

  try {
    const { data: roomMetadata, error: metadataError } = await supabase
      .from('meeting_rooms')
      .select('map_node_id, capacity')
    if (metadataError) throw metadataError

    const mapNodeIds = (roomMetadata ?? []).map(room => room.map_node_id)
    if (mapNodeIds.length === 0) {
      meetingRooms.value = []
      return
    }

    const { data, error } = await supabase
      .from('map_nodes')
      .select('id, name, plant_location')
      .eq('node_type', 'meeting_room')
      .eq('is_active', true)
      .in('id', mapNodeIds)
      .order('plant_location', { ascending: true })
      .order('name', { ascending: true })

    if (error) throw error
    const capacityByNodeId = new Map(
      (roomMetadata ?? []).map(room => [room.map_node_id, room.capacity as number | null]),
    )
    meetingRooms.value = (data ?? []).map(room => ({
      ...room,
      capacity: capacityByNodeId.get(room.id) ?? null,
    }))
  } catch (error) {
    console.error('Unable to load available meeting rooms', error)
    meetingRoomError.value = getErrorMessage(error)
  } finally {
    isLoadingMeetingRooms.value = false
  }
}

async function copyInvitationLink() {
  copyError.value = ''
  linkCopied.value = false
  try {
    await navigator.clipboard.writeText(invitationUrl.value)
    linkCopied.value = true
  } catch (error) {
    console.error('Unable to copy guest invitation link', error)
    copyError.value = text('Tautan gagal disalin. Silakan salin tautan secara manual.', 'Could not copy the link. Please copy it manually.')
  }
}

function createAnotherInvitation() {
  guestName.value = ''
  guestCompany.value = ''
  guestPhone.value = ''
  guestEmail.value = ''
  meetingRoomId.value = ''
  visitDate.value = ''
  purpose.value = ''
  invitationUrl.value = ''
  qrCodeDataUrl.value = ''
  createdInvitation.value = null
  formError.value = ''
  qrError.value = ''
  copyError.value = ''
  linkCopied.value = false
}

onMounted(() => {
  minimumVisitDate.value = toLocalDateTimeValue(new Date())
  void loadMeetingRooms()
})
</script>

<template>
  <div class="mx-auto max-w-5xl space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-4">
      <div>
        <Button as-child variant="ghost" class="-ml-3 mb-2">
          <NuxtLink to="/dashboard/user"><ArrowLeft class="size-4" />{{ text('Kembali ke undangan', 'Back to invitations') }}</NuxtLink>
        </Button>
        <p class="text-sm text-muted-foreground">{{ text('Area kerja host', 'Host workspace') }}</p>
        <h1 class="text-3xl font-semibold tracking-tight">{{ text('Undangan baru', 'New invitation') }}</h1>
      </div>
    </div>

    <div v-if="formError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">
      {{ formError }}
    </div>

    <div class="grid gap-6 lg:grid-cols-[minmax(0,1.3fr)_minmax(280px,0.7fr)]">
      <Card>
        <CardHeader>
          <CardTitle>{{ text('Data tamu', 'Guest details') }}</CardTitle>
          <CardDescription>{{ text('Isi informasi untuk membuat surat undangan resmi dan tiket akses gerbang.', 'Enter the details to create a formal invitation and gate access ticket.') }}</CardDescription>
        </CardHeader>
        <CardContent>
          <form class="space-y-5" @submit.prevent="createInvitation">
            <div class="space-y-2">
              <Label for="guest-name">{{ text('Nama tamu', 'Guest name') }}</Label>
              <Input id="guest-name" v-model="guestName" autocomplete="name" required maxlength="160" :placeholder="text('Nama lengkap tamu', 'Guest full name')" />
            </div>

            <div class="space-y-2">
              <Label for="guest-company">{{ text('Instansi / perusahaan', 'Institution / company') }}</Label>
              <Input id="guest-company" v-model="guestCompany" autocomplete="organization" required maxlength="160" :placeholder="text('Nama instansi tamu', 'Guest institution name')" />
            </div>

            <div class="space-y-2">
              <Label for="guest-phone">{{ text('Nomor telepon tamu', 'Guest phone number') }}</Label>
              <Input id="guest-phone" v-model="guestPhone" type="tel" autocomplete="tel" required maxlength="30" :placeholder="text('Contoh: 081234567890', 'Example: +6281234567890')" />
              <p class="text-xs text-muted-foreground">{{ text('Nomor diperlukan untuk pencatatan undangan.', 'A phone number is required to register the invitation.') }}</p>
            </div>

            <div class="space-y-2">
              <Label for="guest-email">{{ text('Email tamu', 'Guest email') }}</Label>
              <Input id="guest-email" v-model="guestEmail" type="email" autocomplete="email" required maxlength="254" :placeholder="text('nama@perusahaan.com', 'name@company.com')" />
            </div>

            <div class="space-y-2">
              <Label for="meeting-room">{{ text('Ruang rapat', 'Meeting room') }}</Label>
              <Select v-model="meetingRoomId" :disabled="isLoadingMeetingRooms || meetingRooms.length === 0">
                <SelectTrigger id="meeting-room" class="w-full">
                  <SelectValue :placeholder="isLoadingMeetingRooms ? text('Memuat ruang rapat...', 'Loading meeting rooms...') : text('Pilih ruang rapat', 'Select a meeting room')" />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem v-for="room in meetingRooms" :key="room.id" :value="room.id">
                    {{ room.name }} · {{ room.plant_location }} · {{ room.capacity === null ? text('kapasitas belum diatur', 'capacity not set') : text(`${room.capacity} orang`, `${room.capacity} people`) }}
                  </SelectItem>
                </SelectContent>
              </Select>
              <p v-if="meetingRoomError" role="alert" class="text-sm text-red-700 dark:text-red-300">{{ text('Ruang rapat gagal dimuat:', 'Failed to load meeting rooms:') }} {{ meetingRoomError }}</p>
              <p v-else-if="!isLoadingMeetingRooms && meetingRooms.length === 0" role="alert" class="text-sm text-amber-700 dark:text-amber-300">
                {{ text('Belum ada ruang rapat aktif. Hubungi admin untuk menambahkannya.', 'No active meeting rooms are configured. Contact an admin to add one.') }}
              </p>
            </div>

            <div class="space-y-2">
              <Label for="visit-date">{{ text('Tanggal dan waktu kunjungan', 'Visit date and time') }}</Label>
              <Input id="visit-date" v-model="visitDate" type="datetime-local" :min="minimumVisitDate" required />
            </div>

            <div class="space-y-2">
              <Label for="visit-purpose">{{ text('Tujuan kunjungan', 'Visit purpose') }}</Label>
              <textarea
                id="visit-purpose"
                v-model="purpose"
                required
                maxlength="1000"
                rows="4"
                :placeholder="text('Jelaskan tujuan kunjungan tamu', 'Describe the purpose of the visit')"
                class="flex w-full rounded-md border border-input bg-background px-3 py-2 text-sm shadow-sm outline-none transition-colors placeholder:text-muted-foreground focus-visible:ring-1 focus-visible:ring-ring disabled:cursor-not-allowed disabled:opacity-50"
              />
            </div>

            <Button
              type="submit"
              class="w-full border-[#FACC15] bg-[#FACC15] text-[#090909] shadow-sm hover:bg-[#FDE68A] hover:text-[#090909] sm:w-auto"
              :disabled="isSubmitting || Boolean(createdInvitation) || isLoadingMeetingRooms || meetingRooms.length === 0"
            >
              <LoaderCircle v-if="isSubmitting" class="size-4 animate-spin" />
              <Send v-else class="size-4" />
              {{ isSubmitting ? text('Membuat undangan...', 'Creating invitation...') : text('Buat surat & QR undangan', 'Create invitation & QR') }}
            </Button>
          </form>
        </CardContent>
      </Card>

      <Card class="h-fit">
        <CardHeader>
          <CardTitle class="flex items-center gap-2"><QrCode class="size-5" />{{ text('Tiket akses gerbang', 'Gate access ticket') }}</CardTitle>
          <CardDescription>{{ text('QR dan tautan tiket akan tersedia setelah undangan tersimpan.', 'The QR code and ticket link will be available after the invitation is saved.') }}</CardDescription>
        </CardHeader>
        <CardContent>
          <div v-if="createdInvitation" class="space-y-4">
            <div class="flex items-center gap-2 rounded-lg border border-emerald-500/25 bg-emerald-500/10 p-3 text-sm text-emerald-800 dark:text-emerald-300">
              <Check class="size-4 shrink-0" />
              {{ text('Undangan berhasil dibuat.', 'Invitation created successfully.') }}
            </div>
            <div v-if="qrCodeDataUrl" class="flex justify-center rounded-xl border bg-white p-4">
              <img :src="qrCodeDataUrl" :alt="text('QR Code tiket akses gerbang', 'Gate access ticket QR code')" class="size-56 max-w-full object-contain">
            </div>
            <p v-if="qrError" role="alert" class="text-sm text-amber-700 dark:text-amber-300">{{ qrError }}</p>

            <div class="space-y-2">
              <Label for="invitation-link">{{ text('Tautan tiket tamu', 'Guest ticket link') }}</Label>
              <Input id="invitation-link" :model-value="invitationUrl" readonly />
            </div>
            <p v-if="copyError" role="alert" class="text-sm text-red-700 dark:text-red-300">{{ copyError }}</p>
            <div class="flex flex-wrap gap-2">
              <Button variant="outline" @click="copyInvitationLink">
                <Check v-if="linkCopied" class="size-4" />
                <Copy v-else class="size-4" />
                {{ linkCopied ? text('Tersalin', 'Copied') : text('Salin tautan', 'Copy link') }}
              </Button>
              <Button v-if="qrCodeDataUrl" as-child variant="outline">
                <a :href="qrCodeDataUrl" :download="`undangan-${createdInvitation.qr_code}.png`">
                  <Download class="size-4" />{{ text('Unduh QR', 'Download QR') }}
                </a>
              </Button>
            </div>
            <Button variant="ghost" class="w-full" @click="createAnotherInvitation">
              {{ text('Buat undangan lain', 'Create another invitation') }}
            </Button>
          </div>
          <div v-else class="flex min-h-48 flex-col items-center justify-center gap-3 rounded-xl border border-dashed text-center text-sm text-muted-foreground">
            <span class="flex size-12 items-center justify-center rounded-full bg-muted"><QrCode class="size-6" /></span>
            <p class="max-w-56">{{ text('QR unik akan dibuat setelah data tamu berhasil disimpan.', 'A unique QR code will be generated after the guest details are saved.') }}</p>
          </div>
        </CardContent>
      </Card>
    </div>
  </div>
</template>
