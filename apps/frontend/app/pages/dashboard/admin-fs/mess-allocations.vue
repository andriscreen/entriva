<script setup lang="ts">
import { ArrowLeft, BedDouble, CalendarDays, RefreshCw, Users, X } from 'lucide-vue-next'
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
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'

definePageMeta({ layout: 'dashboard' })
const supabase = useSupabaseClient()
const { language, text } = useAppLanguage()

type RoomType = 'vip' | 'regular'
type MessRoom = {
  id: string
  room_name: string
  plant_location: string
  room_type: RoomType
  capacity: number | null
}
type GuestStatus = 'invited' | 'checked_in'
type GuestOption = {
  id: string
  guest_name: string
  guest_company: string | null
  visit_date: string
  status: GuestStatus
}
type MessAllocation = {
  id: string
  mess_room_id: string
  guest_invitation_id: string
  check_in_date: string
  check_out_date: string
  status: 'reserved' | 'cancelled'
}

const rooms = ref<MessRoom[]>([])
const allocations = ref<MessAllocation[]>([])
const guests = ref<GuestOption[]>([])
const guestNames = ref<Record<string, string>>({})
const isLoading = ref(true)
const pageError = ref('')
const allocationError = ref('')
const successMessage = ref('')
const isAllocating = ref(false)
const isCancelling = ref(false)
const todayDate = ref('')

const selectedGuestId = ref('')
const selectedRoomId = ref('')
const checkInDate = ref('')
const checkOutDate = ref('')
const allocationToCancel = ref<MessAllocation | null>(null)

const roomById = computed(() => Object.fromEntries(rooms.value.map(room => [room.id, room])))
const activeGuestAllocationIds = computed(() => new Set(
  allocations.value.map(allocation => allocation.guest_invitation_id),
))
const allocatableGuests = computed(() => guests.value.filter(guest => (
  !activeGuestAllocationIds.value.has(guest.id)
)))
const availableRooms = computed(() => rooms.value.filter(room => (
  availableCapacity(room, checkInDate.value, checkOutDate.value) > 0
)))
const selectedGuest = computed(() => guests.value.find(guest => guest.id === selectedGuestId.value) ?? null)
const activeAllocationCount = computed(() => allocations.value.length)
const reservedCapacityToday = computed(() => allocations.value.filter(allocation => (
  allocation.check_in_date <= todayDate.value && allocation.check_out_date > todayDate.value
)).length)

function getJakartaDateKey(value = new Date()) {
  const date = value instanceof Date ? value : new Date(value)
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Jakarta',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(date)
  const part = (type: 'year' | 'month' | 'day') => (
    parts.find(item => item.type === type)?.value ?? ''
  )

  return `${part('year')}-${part('month')}-${part('day')}`
}

function addOneDay(value: string) {
  const date = new Date(`${value}T00:00:00+07:00`)
  return getJakartaDateKey(new Date(date.getTime() + 24 * 60 * 60 * 1000))
}

function formatVisitDate(value: string) {
  return new Intl.DateTimeFormat(language.value === 'id' ? 'id-ID' : 'en-US', {
    dateStyle: 'medium',
    timeStyle: 'short',
    timeZone: 'Asia/Jakarta',
  }).format(new Date(value))
}

function formatStayDate(value: string) {
  return new Intl.DateTimeFormat(language.value === 'id' ? 'id-ID' : 'en-US', {
    dateStyle: 'medium',
    timeZone: 'Asia/Jakarta',
  }).format(new Date(`${value}T12:00:00+07:00`))
}

function roomTypeLabel(value: RoomType) {
  return value === 'vip' ? text('VIP', 'VIP') : text('Reguler', 'Regular')
}

function getRoomCapacity(room: MessRoom) {
  return room.capacity ?? 1
}

function getOccupiedCapacity(roomId: string, startDate: string, endDate: string) {
  if (!startDate || !endDate || endDate <= startDate) return 0
  return allocations.value.filter(allocation => (
    allocation.mess_room_id === roomId
    && allocation.status === 'reserved'
    && allocation.check_in_date < endDate
    && allocation.check_out_date > startDate
  )).length
}

function availableCapacity(room: MessRoom, startDate: string, endDate: string) {
  if (!startDate || !endDate || endDate <= startDate) return getRoomCapacity(room)
  return Math.max(0, getRoomCapacity(room) - getOccupiedCapacity(room.id, startDate, endDate))
}

function getErrorMessage(error: unknown) {
  const message = error instanceof Error
    ? error.message
    : typeof error === 'object' && error !== null && 'message' in error
      && typeof error.message === 'string'
      ? error.message
      : ''

  if (message.includes('mess_room_at_capacity')) {
    return text('Kapasitas kamar sudah penuh pada periode tersebut.', 'The room is at capacity for those dates.')
  }
  if (message.includes('guest_already_allocated')) {
    return text('Tamu ini sudah memiliki alokasi mess aktif.', 'This guest already has an active mess allocation.')
  }
  if (message.includes('guest_invitation_expired')) {
    return text('Undangan tamu sudah kedaluwarsa.', 'The guest invitation has expired.')
  }
  if (message.includes('guest_invitation_not_active')) {
    return text('Undangan tamu tidak lagi aktif.', 'The guest invitation is no longer active.')
  }
  if (message.includes('admin_fs_required')) {
    return text('Hanya Admin FS yang dapat mengelola alokasi mess.', 'Only Admin FS can manage mess allocations.')
  }
  return message || text('Terjadi kesalahan. Silakan coba kembali.', 'Something went wrong. Please try again.')
}

async function loadAllocations() {
  isLoading.value = true
  pageError.value = ''
  todayDate.value = getJakartaDateKey()

  try {
    const todayStart = new Date(`${todayDate.value}T00:00:00+07:00`).toISOString()
    const [roomResult, allocationResult, invitedResult, checkedInResult] = await Promise.all([
      supabase
        .from('mess_rooms')
        .select('id, room_name, plant_location, room_type, capacity')
        .order('room_type', { ascending: true })
        .order('plant_location', { ascending: true })
        .order('room_name', { ascending: true }),
      supabase
        .from('mess_room_allocations')
        .select('id, mess_room_id, guest_invitation_id, check_in_date, check_out_date, status')
        .eq('status', 'reserved')
        .gt('check_out_date', todayDate.value)
        .order('check_in_date', { ascending: true }),
      supabase
        .from('guest_invitations')
        .select('id, guest_name, guest_company, visit_date, status')
        .eq('status', 'invited')
        .gte('visit_date', todayStart)
        .order('visit_date', { ascending: true }),
      supabase
        .from('guest_invitations')
        .select('id, guest_name, guest_company, visit_date, status')
        .eq('status', 'checked_in')
        .order('visit_date', { ascending: false }),
    ])

    for (const result of [roomResult, allocationResult, invitedResult, checkedInResult]) {
      if (result.error) throw result.error
    }

    rooms.value = (roomResult.data ?? []) as MessRoom[]
    allocations.value = (allocationResult.data ?? []) as MessAllocation[]
    guests.value = [
      ...((invitedResult.data ?? []) as GuestOption[]),
      ...((checkedInResult.data ?? []) as GuestOption[]),
    ]

    const allocationGuestIds = [...new Set(allocations.value.map(allocation => allocation.guest_invitation_id))]
    if (allocationGuestIds.length > 0) {
      const { data, error } = await supabase
        .from('guest_invitations')
        .select('id, guest_name')
        .in('id', allocationGuestIds)
      if (error) throw error
      guestNames.value = Object.fromEntries((data ?? []).map(guest => [guest.id, guest.guest_name]))
    } else {
      guestNames.value = {}
    }
  } catch (error) {
    console.error('Unable to load Admin FS mess allocations', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

watch(selectedGuestId, (guestId) => {
  const guest = guests.value.find(item => item.id === guestId)
  if (!guest) return
  const visitDate = getJakartaDateKey(guest.visit_date)
  checkInDate.value = visitDate < todayDate.value ? todayDate.value : visitDate
  checkOutDate.value = addOneDay(checkInDate.value)
})

watch([checkInDate, checkOutDate], () => {
  const room = rooms.value.find(item => item.id === selectedRoomId.value)
  if (room && availableCapacity(room, checkInDate.value, checkOutDate.value) < 1) {
    selectedRoomId.value = ''
  }
})

async function createAllocation() {
  allocationError.value = ''
  successMessage.value = ''
  if (!selectedGuestId.value || !selectedRoomId.value || !checkInDate.value || !checkOutDate.value) {
    allocationError.value = text('Pilih tamu, kamar, dan periode menginap.', 'Choose a guest, room, and stay dates.')
    return
  }
  if (checkOutDate.value <= checkInDate.value) {
    allocationError.value = text('Tanggal check-out harus setelah tanggal check-in.', 'Check-out date must be after check-in date.')
    return
  }
  const room = rooms.value.find(item => item.id === selectedRoomId.value)
  if (!room || availableCapacity(room, checkInDate.value, checkOutDate.value) < 1) {
    allocationError.value = text('Kapasitas kamar sudah penuh pada periode tersebut.', 'The room is at capacity for those dates.')
    return
  }

  isAllocating.value = true
  try {
    const { error } = await supabase.rpc('allocate_guest_mess_room', {
      p_mess_room_id: selectedRoomId.value,
      p_guest_invitation_id: selectedGuestId.value,
      p_check_in_date: checkInDate.value,
      p_check_out_date: checkOutDate.value,
    })
    if (error) throw error

    successMessage.value = text('Alokasi kamar mess berhasil disimpan.', 'Mess room allocation saved.')
    selectedGuestId.value = ''
    selectedRoomId.value = ''
    checkInDate.value = ''
    checkOutDate.value = ''
    await loadAllocations()
  } catch (error) {
    console.error('Unable to create mess room allocation', error)
    allocationError.value = getErrorMessage(error)
  } finally {
    isAllocating.value = false
  }
}

function openCancelAllocation(allocation: MessAllocation) {
  allocationError.value = ''
  allocationToCancel.value = allocation
}

function handleCancelDialogOpenChange(isOpen: boolean) {
  if (!isOpen && !isCancelling.value) allocationToCancel.value = null
}

async function cancelAllocation() {
  const allocation = allocationToCancel.value
  if (!allocation) return

  isCancelling.value = true
  allocationError.value = ''
  try {
    const { error } = await supabase.rpc('cancel_guest_mess_room_allocation', {
      p_allocation_id: allocation.id,
    })
    if (error) throw error

    allocationToCancel.value = null
    successMessage.value = text('Alokasi kamar berhasil dibatalkan.', 'Room allocation cancelled.')
    await loadAllocations()
  } catch (error) {
    console.error('Unable to cancel mess room allocation', error)
    allocationError.value = getErrorMessage(error)
  } finally {
    isCancelling.value = false
  }
}

onMounted(() => {
  void loadAllocations()
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-4">
      <div>
        <p class="text-sm text-muted-foreground">{{ text('Layanan fasilitas', 'Facility services') }}</p>
        <h1 class="text-3xl font-semibold tracking-tight">{{ text('Alokasi kamar tamu', 'Guest room allocations') }}</h1>
      </div>
      <div class="flex gap-2">
        <Button variant="outline" :disabled="isLoading" @click="loadAllocations">
          <RefreshCw class="size-4" :class="isLoading ? 'animate-spin' : ''" />
          {{ text('Muat ulang', 'Refresh') }}
        </Button>
        <Button as-child variant="outline">
          <NuxtLink to="/dashboard/admin-fs/mess">
            <ArrowLeft class="size-4" />{{ text('Manajemen kamar', 'Room management') }}
          </NuxtLink>
        </Button>
      </div>
    </div>

    <p v-if="pageError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">
      {{ pageError }}
    </p>
    <p v-if="successMessage" role="status" class="rounded-xl border border-emerald-500/20 bg-emerald-500/10 px-4 py-3 text-sm text-emerald-700 dark:text-emerald-300">
      {{ successMessage }}
    </p>

    <section class="grid gap-4 sm:grid-cols-2">
      <Card>
        <CardHeader class="pb-2">
          <CardDescription class="flex items-center gap-2"><CalendarDays class="size-4" />{{ text('Alokasi aktif dan mendatang', 'Current and upcoming allocations') }}</CardDescription>
          <CardTitle class="text-3xl">{{ isLoading ? '—' : activeAllocationCount }}</CardTitle>
        </CardHeader>
        <CardContent class="pt-0"><p class="text-xs text-muted-foreground">{{ text('Periode menginap belum berakhir', 'Stay periods that have not ended') }}</p></CardContent>
      </Card>
      <Card>
        <CardHeader class="pb-2">
          <CardDescription class="flex items-center gap-2"><BedDouble class="size-4" />{{ text('Tempat tidur terisi hari ini', 'Beds occupied today') }}</CardDescription>
          <CardTitle class="text-3xl">{{ isLoading ? '—' : reservedCapacityToday }}</CardTitle>
        </CardHeader>
        <CardContent class="pt-0"><p class="text-xs text-muted-foreground">{{ text('Dari alokasi kamar aktif', 'From active room allocations') }}</p></CardContent>
      </Card>
    </section>

    <Card>
      <CardHeader>
        <CardTitle class="flex items-center gap-2"><Users class="size-5" />{{ text('Alokasikan kamar untuk tamu', 'Allocate a room to a guest') }}</CardTitle>
        <CardDescription>{{ text('Pilih undangan yang sudah ada dan periode menginap. Tanggal check-out tidak dihitung sebagai malam terisi.', 'Choose an existing invitation and stay dates. The check-out date is not counted as an occupied night.') }}</CardDescription>
      </CardHeader>
      <CardContent class="space-y-4">
        <p v-if="allocationError && !allocationToCancel" role="alert" class="rounded-lg border border-red-500/20 bg-red-500/10 px-3 py-2 text-sm text-red-700 dark:text-red-300">
          {{ allocationError }}
        </p>
        <div class="grid gap-4 md:grid-cols-2 xl:grid-cols-4">
          <div class="space-y-2">
            <Label>{{ text('Tamu / undangan', 'Guest / invitation') }}</Label>
            <Select v-model="selectedGuestId">
              <SelectTrigger><SelectValue :placeholder="text('Pilih tamu', 'Select a guest')" /></SelectTrigger>
              <SelectContent>
                <SelectItem v-for="guest in allocatableGuests" :key="guest.id" :value="guest.id">
                  {{ guest.guest_name }} · {{ formatVisitDate(guest.visit_date) }}
                </SelectItem>
              </SelectContent>
            </Select>
            <p v-if="allocatableGuests.length === 0" class="text-xs text-muted-foreground">
              {{ text('Tidak ada tamu aktif yang belum dialokasikan.', 'No active, unallocated guests.') }}
            </p>
          </div>
          <div class="space-y-2">
            <Label>{{ text('Kamar tersedia', 'Available room') }}</Label>
            <Select v-model="selectedRoomId">
              <SelectTrigger><SelectValue :placeholder="text('Pilih kamar', 'Select a room')" /></SelectTrigger>
              <SelectContent>
                <SelectItem v-for="room in availableRooms" :key="room.id" :value="room.id">
                  {{ room.room_name }} · {{ roomTypeLabel(room.room_type) }} · {{ availableCapacity(room, checkInDate, checkOutDate) }}/{{ getRoomCapacity(room) }}
                </SelectItem>
              </SelectContent>
            </Select>
            <p v-if="availableRooms.length === 0" class="text-xs text-muted-foreground">
              {{ text('Tidak ada kamar dengan kapasitas tersedia untuk periode ini.', 'No rooms have capacity for this stay.') }}
            </p>
          </div>
          <div class="space-y-2">
            <Label for="mess-stay-start">{{ text('Tanggal check-in mess', 'Mess check-in date') }}</Label>
            <Input id="mess-stay-start" v-model="checkInDate" type="date" :min="todayDate" required />
          </div>
          <div class="space-y-2">
            <Label for="mess-stay-end">{{ text('Tanggal check-out mess', 'Mess check-out date') }}</Label>
            <Input id="mess-stay-end" v-model="checkOutDate" type="date" :min="checkInDate || todayDate" required />
          </div>
        </div>
        <div class="flex flex-wrap items-center justify-between gap-3">
          <p v-if="selectedGuest" class="text-sm text-muted-foreground">
            {{ text(`Tamu: ${selectedGuest.guest_name} · jadwal kunjungan ${formatVisitDate(selectedGuest.visit_date)}`, `Guest: ${selectedGuest.guest_name} · scheduled visit ${formatVisitDate(selectedGuest.visit_date)}`) }}
          </p>
          <Button :disabled="isAllocating || isLoading || !selectedGuestId || !selectedRoomId" @click="createAllocation">
            {{ isAllocating ? text('Menyimpan alokasi...', 'Saving allocation...') : text('Simpan alokasi', 'Save allocation') }}
          </Button>
        </div>
      </CardContent>
    </Card>

    <Card>
      <CardHeader>
        <CardTitle>{{ text('Daftar alokasi', 'Allocation list') }}</CardTitle>
        <CardDescription>{{ text('Alokasi aktif dan mendatang; kapasitas kamar mengikuti tanggal menginap.', 'Current and upcoming allocations; room capacity follows each stay period.') }}</CardDescription>
      </CardHeader>
      <CardContent>
        <div class="overflow-x-auto">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>{{ text('Tamu', 'Guest') }}</TableHead>
                <TableHead>{{ text('Kamar', 'Room') }}</TableHead>
                <TableHead>{{ text('Periode menginap', 'Stay period') }}</TableHead>
                <TableHead>{{ text('Status', 'Status') }}</TableHead>
                <TableHead />
              </TableRow>
            </TableHeader>
            <TableBody>
              <TableRow v-if="isLoading"><TableCell colspan="5" class="h-20 text-center text-muted-foreground">{{ text('Memuat alokasi...', 'Loading allocations...') }}</TableCell></TableRow>
              <TableRow v-else-if="allocations.length === 0"><TableCell colspan="5" class="h-20 text-center text-muted-foreground">{{ text('Belum ada alokasi aktif.', 'No active allocations.') }}</TableCell></TableRow>
              <TableRow v-for="allocation in allocations" :key="allocation.id">
                <TableCell class="font-medium">{{ guestNames[allocation.guest_invitation_id] || text('Data tamu tidak tersedia', 'Guest unavailable') }}</TableCell>
                <TableCell>
                  <span class="block font-medium">{{ roomById[allocation.mess_room_id]?.room_name || '—' }}</span>
                  <span class="text-xs text-muted-foreground">{{ roomById[allocation.mess_room_id]?.plant_location || '—' }}</span>
                </TableCell>
                <TableCell>{{ formatStayDate(allocation.check_in_date) }} – {{ formatStayDate(allocation.check_out_date) }}</TableCell>
                <TableCell><Badge variant="outline">{{ text('Dialokasikan', 'Reserved') }}</Badge></TableCell>
                <TableCell>
                  <Button variant="destructive" size="sm" @click="openCancelAllocation(allocation)">
                    <X class="size-4" />{{ text('Batalkan', 'Cancel') }}
                  </Button>
                </TableCell>
              </TableRow>
            </TableBody>
          </Table>
        </div>
      </CardContent>
    </Card>

    <Dialog :open="allocationToCancel !== null" @update:open="handleCancelDialogOpenChange">
      <DialogContent>
        <DialogHeader>
          <DialogTitle>{{ text('Batalkan alokasi kamar?', 'Cancel room allocation?') }}</DialogTitle>
          <DialogDescription>
            {{ allocationToCancel
              ? text(
                  `Alokasi ${guestNames[allocationToCancel.guest_invitation_id] || 'tamu ini'} akan dihapus dari kapasitas kamar.`,
                  `The allocation for ${guestNames[allocationToCancel.guest_invitation_id] || 'this guest'} will be removed from room capacity.`,
                )
              : '' }}
          </DialogDescription>
        </DialogHeader>
        <p v-if="allocationError" role="alert" class="text-sm text-destructive">{{ allocationError }}</p>
        <DialogFooter>
          <Button variant="outline" :disabled="isCancelling" @click="handleCancelDialogOpenChange(false)">{{ text('Kembali', 'Keep allocation') }}</Button>
          <Button variant="destructive" :disabled="isCancelling" @click="cancelAllocation">
            {{ isCancelling ? text('Membatalkan...', 'Cancelling...') : text('Ya, batalkan', 'Yes, cancel') }}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  </div>
</template>
