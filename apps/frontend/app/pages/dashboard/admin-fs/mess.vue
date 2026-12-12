<script setup lang="ts">
import { ArrowUpRight, BedDouble, Check, Pencil, Plus, RefreshCw, Users } from 'lucide-vue-next'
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
const { text } = useAppLanguage()

type RoomType = 'vip' | 'regular'
type MessRoom = {
  id: string
  room_name: string
  plant_location: string
  room_type: RoomType
  capacity: number | null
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
const isLoading = ref(true)
const pageError = ref('')
const roomError = ref('')
const successMessage = ref('')
const isSavingRoom = ref(false)
const todayDate = ref('')

const roomFormOpen = ref(false)
const editingRoomId = ref('')
const roomName = ref('')
const plantLocation = ref('')
const roomType = ref<RoomType>('regular')
const roomCapacity = ref('1')

const isEditingRoom = computed(() => Boolean(editingRoomId.value))
const totalCapacity = computed(() => rooms.value.reduce((sum, room) => sum + (room.capacity ?? 1), 0))
const occupiedToday = computed(() => allocations.value.filter(allocation => (
  allocation.check_in_date <= todayDate.value && allocation.check_out_date > todayDate.value
)).length)
const availableBedsToday = computed(() => Math.max(0, totalCapacity.value - occupiedToday.value))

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

function getMaxRoomOccupancy(roomId: string) {
  const startDates = [...new Set(allocations.value
    .filter(allocation => allocation.mess_room_id === roomId)
    .map(allocation => allocation.check_in_date))]
  return Math.max(
    0,
    ...startDates.map(date => getOccupiedCapacity(roomId, date, addOneDay(date))),
  )
}

function getErrorMessage(error: unknown) {
  const message = error instanceof Error
    ? error.message
    : typeof error === 'object' && error !== null && 'message' in error
      && typeof error.message === 'string'
      ? error.message
      : ''

  return message || text('Terjadi kesalahan. Silakan coba kembali.', 'Something went wrong. Please try again.')
}

async function loadMessData() {
  isLoading.value = true
  pageError.value = ''
  todayDate.value = getJakartaDateKey()

  try {
    const [roomResult, allocationResult] = await Promise.all([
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
    ])

    for (const result of [roomResult, allocationResult]) {
      if (result.error) throw result.error
    }

    rooms.value = (roomResult.data ?? []) as MessRoom[]
    allocations.value = (allocationResult.data ?? []) as MessAllocation[]
  } catch (error) {
    console.error('Unable to load Admin FS mess allocation data', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

function openNewRoomForm() {
  editingRoomId.value = ''
  roomName.value = ''
  plantLocation.value = rooms.value[0]?.plant_location ?? ''
  roomType.value = 'regular'
  roomCapacity.value = '1'
  roomError.value = ''
  roomFormOpen.value = true
}

function openRoomEditor(room: MessRoom) {
  editingRoomId.value = room.id
  roomName.value = room.room_name
  plantLocation.value = room.plant_location
  roomType.value = room.room_type
  roomCapacity.value = String(getRoomCapacity(room))
  roomError.value = ''
  roomFormOpen.value = true
}

function closeRoomForm() {
  roomFormOpen.value = false
  editingRoomId.value = ''
}

function handleRoomDialogOpenChange(isOpen: boolean) {
  if (isSavingRoom.value) return
  if (isOpen) {
    roomFormOpen.value = true
  } else {
    closeRoomForm()
  }
}

async function saveRoom() {
  const name = roomName.value.trim()
  const capacity = Number(roomCapacity.value)
  if (!name || !plantLocation.value.trim() || !Number.isInteger(capacity) || capacity < 1) {
    roomError.value = text('Isi nama, lokasi, dan kapasitas kamar yang valid.', 'Enter a room name, location, and valid capacity.')
    return
  }

  if (editingRoomId.value && capacity < getMaxRoomOccupancy(editingRoomId.value)) {
    roomError.value = text(
      'Kapasitas tidak dapat lebih kecil dari jumlah alokasi yang sudah ada.',
      'Capacity cannot be lower than existing allocations.',
    )
    return
  }

  isSavingRoom.value = true
  roomError.value = ''
  successMessage.value = ''
  try {
    const values = {
      room_name: name,
      plant_location: plantLocation.value.trim(),
      room_type: roomType.value,
      capacity,
    }
    const result = editingRoomId.value
      ? await supabase.from('mess_rooms').update(values).eq('id', editingRoomId.value)
      : await supabase.from('mess_rooms').insert({ ...values, is_occupied: false })
    if (result.error) throw result.error

    successMessage.value = text(
      editingRoomId.value ? 'Perubahan kamar berhasil disimpan.' : 'Kamar mess berhasil ditambahkan.',
      editingRoomId.value ? 'Room changes saved.' : 'Mess room added.',
    )
    closeRoomForm()
    await loadMessData()
  } catch (error) {
    console.error('Unable to save mess room', error)
    roomError.value = getErrorMessage(error)
  } finally {
    isSavingRoom.value = false
  }
}

onMounted(() => {
  void loadMessData()
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-4">
      <div>
        <p class="text-sm text-muted-foreground">{{ text('Layanan fasilitas', 'Facility services') }}</p>
        <h1 class="text-3xl font-semibold tracking-tight">{{ text('Manajemen kamar mess', 'Mess room management') }}</h1>
      </div>
      <div class="flex gap-2">
        <Button variant="outline" :disabled="isLoading" @click="loadMessData">
          <RefreshCw class="size-4" :class="isLoading ? 'animate-spin' : ''" />
          {{ text('Muat ulang', 'Refresh') }}
        </Button>
        <Button as-child variant="outline">
          <NuxtLink to="/dashboard/admin-fs/mess-allocations">
            <ArrowUpRight class="size-4" />{{ text('Alokasi tamu', 'Guest allocations') }}
          </NuxtLink>
        </Button>
        <Button @click="openNewRoomForm">
          <Plus class="size-4" />{{ text('Tambah kamar', 'Add room') }}
        </Button>
      </div>
    </div>

    <p v-if="pageError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">
      {{ pageError }}
    </p>
    <p v-if="successMessage" role="status" class="rounded-xl border border-emerald-500/20 bg-emerald-500/10 px-4 py-3 text-sm text-emerald-700 dark:text-emerald-300">
      {{ successMessage }}
    </p>

    <section class="grid gap-4 sm:grid-cols-3">
      <Card>
        <CardHeader class="pb-2"><CardDescription class="flex items-center gap-2"><BedDouble class="size-4" />{{ text('Total kamar', 'Total rooms') }}</CardDescription><CardTitle class="text-3xl">{{ isLoading ? '—' : rooms.length }}</CardTitle></CardHeader>
        <CardContent class="pt-0"><p class="text-xs text-muted-foreground">{{ text('VIP dan reguler', 'VIP and regular') }}</p></CardContent>
      </Card>
      <Card>
        <CardHeader class="pb-2"><CardDescription class="flex items-center gap-2"><Users class="size-4" />{{ text('Tempat tidur terisi hari ini', 'Beds occupied today') }}</CardDescription><CardTitle class="text-3xl">{{ isLoading ? '—' : occupiedToday }}</CardTitle></CardHeader>
        <CardContent class="pt-0"><p class="text-xs text-muted-foreground">{{ text('Berdasarkan alokasi yang aktif', 'Based on active allocations') }}</p></CardContent>
      </Card>
      <Card>
        <CardHeader class="pb-2"><CardDescription class="flex items-center gap-2"><Check class="size-4" />{{ text('Kapasitas tersedia hari ini', 'Capacity available today') }}</CardDescription><CardTitle class="text-3xl">{{ isLoading ? '—' : availableBedsToday }}</CardTitle></CardHeader>
        <CardContent class="pt-0"><p class="text-xs text-muted-foreground">{{ text('Tempat tidur', 'Beds') }}</p></CardContent>
      </Card>
    </section>

    <Dialog :open="roomFormOpen" @update:open="handleRoomDialogOpenChange">
      <DialogContent class="sm:max-w-xl">
        <DialogHeader>
          <DialogTitle>{{ isEditingRoom ? text('Ubah data kamar', 'Edit room') : text('Tambah kamar mess', 'Add mess room') }}</DialogTitle>
          <DialogDescription>{{ text('Atur kategori dan kapasitas tempat tidur kamar.', 'Set the room category and bed capacity.') }}</DialogDescription>
        </DialogHeader>
        <form class="grid gap-4 sm:grid-cols-2" @submit.prevent="saveRoom">
          <div class="space-y-2">
            <Label for="mess-room-name">{{ text('Nama kamar', 'Room name') }}</Label>
            <Input id="mess-room-name" v-model="roomName" required />
          </div>
          <div class="space-y-2">
            <Label for="mess-room-location">{{ text('Lokasi plant', 'Plant location') }}</Label>
            <Input id="mess-room-location" v-model="plantLocation" required />
          </div>
          <div class="space-y-2">
            <Label>{{ text('Tipe kamar', 'Room type') }}</Label>
            <Select v-model="roomType">
              <SelectTrigger><SelectValue /></SelectTrigger>
              <SelectContent>
                <SelectItem value="regular">{{ text('Reguler', 'Regular') }}</SelectItem>
                <SelectItem value="vip">VIP</SelectItem>
              </SelectContent>
            </Select>
          </div>
          <div class="space-y-2">
            <Label for="mess-room-capacity">{{ text('Kapasitas tempat tidur', 'Bed capacity') }}</Label>
            <Input id="mess-room-capacity" v-model="roomCapacity" type="number" min="1" step="1" required />
          </div>
          <p v-if="roomError" role="alert" class="sm:col-span-2 text-sm text-destructive">{{ roomError }}</p>
          <DialogFooter class="sm:col-span-2">
            <Button type="button" variant="outline" :disabled="isSavingRoom" @click="closeRoomForm">
              {{ text('Batal', 'Cancel') }}
            </Button>
            <Button type="submit" :disabled="isSavingRoom">
              {{ isSavingRoom ? text('Menyimpan...', 'Saving...') : text('Simpan kamar', 'Save room') }}
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>

    <Card>
      <CardHeader>
        <CardTitle class="flex items-center gap-2"><BedDouble class="size-5" />{{ text('Inventaris kamar', 'Room inventory') }}</CardTitle>
        <CardDescription>{{ text('Kapasitas yang terisi hari ini dihitung dari periode alokasi aktif.', 'Today’s occupancy is calculated from active allocation dates.') }}</CardDescription>
      </CardHeader>
      <CardContent>
        <div class="overflow-x-auto">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>{{ text('Kamar', 'Room') }}</TableHead>
                <TableHead>{{ text('Plant', 'Plant') }}</TableHead>
                <TableHead>{{ text('Kategori', 'Category') }}</TableHead>
                <TableHead>{{ text('Terisi hari ini', 'Occupied today') }}</TableHead>
                <TableHead>{{ text('Kapasitas', 'Capacity') }}</TableHead>
                <TableHead />
              </TableRow>
            </TableHeader>
            <TableBody>
              <TableRow v-if="isLoading"><TableCell colspan="6" class="h-20 text-center text-muted-foreground">{{ text('Memuat inventaris...', 'Loading inventory...') }}</TableCell></TableRow>
              <TableRow v-else-if="rooms.length === 0"><TableCell colspan="6" class="h-20 text-center text-muted-foreground">{{ text('Belum ada kamar mess.', 'No mess rooms found.') }}</TableCell></TableRow>
              <TableRow v-for="room in rooms" :key="room.id">
                <TableCell class="font-medium">{{ room.room_name }}</TableCell>
                <TableCell>{{ room.plant_location }}</TableCell>
                <TableCell><Badge :variant="room.room_type === 'vip' ? 'secondary' : 'outline'">{{ roomTypeLabel(room.room_type) }}</Badge></TableCell>
                <TableCell>{{ getOccupiedCapacity(room.id, todayDate, addOneDay(todayDate)) }}</TableCell>
                <TableCell>{{ getRoomCapacity(room) }}</TableCell>
                <TableCell>
                  <Button variant="outline" size="sm" @click="openRoomEditor(room)">
                    <Pencil class="size-4" />{{ text('Ubah', 'Edit') }}
                  </Button>
                </TableCell>
              </TableRow>
            </TableBody>
          </Table>
        </div>
      </CardContent>
    </Card>

  </div>
</template>
