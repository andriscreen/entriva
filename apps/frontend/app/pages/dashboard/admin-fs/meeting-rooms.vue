<script setup lang="ts">
import { Eye, Pencil, RefreshCw, Users } from 'lucide-vue-next'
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
const supabase = useSupabaseClient()
const { text } = useAppLanguage()

type MeetingRoom = {
  id: string
  name: string
  plant_location: string
  is_active: boolean
  capacity: number | null
}

const meetingRooms = ref<MeetingRoom[]>([])
const isLoading = ref(true)
const selectedRoom = ref<MeetingRoom | null>(null)
const isRoomDialogOpen = ref(false)
const isEditingCapacity = ref(false)
const capacityDraft = ref<string | number>('')
const isSavingCapacity = ref(false)
const pageError = ref('')
const saveError = ref('')
const dialogSuccess = ref('')

function getErrorMessage(error: unknown) {
  if (error instanceof Error) return error.message
  if (typeof error === 'object' && error !== null && 'message' in error
    && typeof error.message === 'string') {
    return error.message
  }
  return text('Terjadi kesalahan. Silakan coba kembali.', 'Something went wrong. Please try again.')
}

async function loadMeetingRooms() {
  isLoading.value = true
  pageError.value = ''

  try {
    const [nodesResult, metadataResult] = await Promise.all([
      supabase
        .from('map_nodes')
        .select('id, name, plant_location, is_active')
        .eq('node_type', 'meeting_room')
        .order('plant_location', { ascending: true })
        .order('name', { ascending: true }),
      supabase
        .from('meeting_rooms')
        .select('map_node_id, capacity'),
    ])
    if (nodesResult.error) throw nodesResult.error
    if (metadataResult.error) throw metadataResult.error

    const capacityByNodeId = new Map(
      (metadataResult.data ?? []).map(room => [room.map_node_id, room.capacity]),
    )
    meetingRooms.value = (nodesResult.data ?? []).map(node => ({
      ...node,
      capacity: capacityByNodeId.get(node.id) ?? null,
    }))
  } catch (error) {
    console.error('Unable to load Admin FS meeting rooms', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

function openRoomDetails(room: MeetingRoom) {
  selectedRoom.value = room
  capacityDraft.value = room.capacity === null ? '' : String(room.capacity)
  isEditingCapacity.value = false
  saveError.value = ''
  dialogSuccess.value = ''
  isRoomDialogOpen.value = true
}

function handleRoomDialogOpenChange(open: boolean) {
  isRoomDialogOpen.value = open
  if (!open) {
    selectedRoom.value = null
    isEditingCapacity.value = false
    saveError.value = ''
    dialogSuccess.value = ''
  }
}

function startEditingCapacity() {
  if (!selectedRoom.value) return
  capacityDraft.value = selectedRoom.value.capacity === null
    ? ''
    : String(selectedRoom.value.capacity)
  isEditingCapacity.value = true
  saveError.value = ''
  dialogSuccess.value = ''
}

function cancelEditingCapacity() {
  if (selectedRoom.value) {
    capacityDraft.value = selectedRoom.value.capacity === null
      ? ''
      : String(selectedRoom.value.capacity)
  }
  isEditingCapacity.value = false
  saveError.value = ''
}

async function saveCapacity() {
  const room = selectedRoom.value
  if (!room) return

  const rawCapacity = String(capacityDraft.value ?? '').trim()
  const capacity = rawCapacity === '' ? null : Number(rawCapacity)
  if (capacity !== null && (!Number.isInteger(capacity) || capacity < 1)) {
    saveError.value = text('Kapasitas harus berupa bilangan bulat minimal 1, atau kosong jika belum diketahui.', 'Capacity must be a whole number of at least 1, or left blank if unknown.')
    return
  }

  isSavingCapacity.value = true
  saveError.value = ''
  dialogSuccess.value = ''
  try {
    const { error } = await supabase
      .from('meeting_rooms')
      .upsert(
        { map_node_id: room.id, capacity },
        { onConflict: 'map_node_id' },
      )
    if (error) throw error

    const updatedRoom = { ...room, capacity }
    meetingRooms.value = meetingRooms.value.map(current => (
      current.id === room.id ? updatedRoom : current
    ))
    selectedRoom.value = updatedRoom
    capacityDraft.value = capacity === null ? '' : String(capacity)
    isEditingCapacity.value = false
    dialogSuccess.value = text(
      `Kapasitas ${room.name} berhasil disimpan.`,
      `Capacity for ${room.name} was saved.`,
    )
  } catch (error) {
    console.error('Unable to save meeting room capacity', error)
    saveError.value = getErrorMessage(error)
  } finally {
    isSavingCapacity.value = false
  }
}

onMounted(() => {
  void loadMeetingRooms()
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-4">
      <div>
        <p class="text-sm text-muted-foreground">{{ text('Layanan fasilitas', 'Facility services') }}</p>
        <h1 class="text-3xl font-semibold tracking-tight">{{ text('Kapasitas ruang rapat', 'Meeting room capacity') }}</h1>
      </div>
      <Button variant="outline" :disabled="isLoading" @click="loadMeetingRooms">
        <RefreshCw class="size-4" :class="isLoading ? 'animate-spin' : ''" />
        {{ text('Muat ulang', 'Refresh') }}
      </Button>
    </div>

    <p v-if="pageError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">
      {{ pageError }}
    </p>
    <Card>
      <CardHeader>
        <CardTitle class="flex items-center gap-2"><Users class="size-5" />{{ text('Informasi ruang rapat', 'Meeting room information') }}</CardTitle>
        <CardDescription>{{ text('Nama dan lokasi berasal dari Digital Twin. Buka Detail untuk melihat informasi lengkap atau mengubah kapasitas.', 'Names and locations come from the Digital Twin. Open Details to review information or edit capacity.') }}</CardDescription>
      </CardHeader>
      <CardContent class="space-y-4">
        <p class="rounded-lg border bg-muted/30 px-3 py-2 text-sm text-muted-foreground">
          {{ text('Kapasitas ini hanya informasi ruang. Booking resmi dan ketersediaan tetap dikelola di Paraspace.', 'This capacity is informational. Official bookings and availability remain managed in Paraspace.') }}
        </p>
        <div class="overflow-x-auto">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>{{ text('Ruang rapat', 'Meeting room') }}</TableHead>
                <TableHead>{{ text('Lokasi plant', 'Plant location') }}</TableHead>
                <TableHead>{{ text('Status node', 'Node status') }}</TableHead>
                <TableHead>{{ text('Kapasitas (orang)', 'Capacity (people)') }}</TableHead>
                <TableHead>{{ text('Aksi', 'Action') }}</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              <TableRow v-if="isLoading">
                <TableCell colspan="5" class="h-24 text-center text-muted-foreground">{{ text('Memuat ruang rapat...', 'Loading meeting rooms...') }}</TableCell>
              </TableRow>
              <TableRow v-else-if="meetingRooms.length === 0">
                <TableCell colspan="5" class="h-24 text-center text-muted-foreground">{{ text('Belum ada node ruang rapat. Tambahkan node bertipe meeting_room di Digital Twin.', 'No meeting room nodes found. Add a meeting_room node in the Digital Twin.') }}</TableCell>
              </TableRow>
              <TableRow v-for="room in meetingRooms" :key="room.id">
                <TableCell class="font-medium">{{ room.name }}</TableCell>
                <TableCell>{{ room.plant_location }}</TableCell>
                <TableCell>
                  <Badge :variant="room.is_active ? 'secondary' : 'outline'">
                    {{ room.is_active ? text('Aktif', 'Active') : text('Nonaktif', 'Inactive') }}
                  </Badge>
                </TableCell>
                <TableCell>
                  {{ room.capacity === null ? text('Belum diatur', 'Not set') : text(`${room.capacity} orang`, `${room.capacity} people`) }}
                </TableCell>
                <TableCell>
                  <Button
                    variant="outline"
                    size="sm"
                    @click="openRoomDetails(room)"
                  >
                    <Eye class="size-4" />{{ text('Detail', 'Details') }}
                  </Button>
                </TableCell>
              </TableRow>
            </TableBody>
          </Table>
        </div>
      </CardContent>
    </Card>

    <Dialog :open="isRoomDialogOpen" @update:open="handleRoomDialogOpenChange">
      <DialogContent class="sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>{{ selectedRoom?.name ?? text('Detail ruang rapat', 'Meeting room details') }}</DialogTitle>
          <DialogDescription>
            {{ text('Detail ruang dari Digital Twin dan kapasitas tempat duduk.', 'Room details from the Digital Twin and its seating capacity.') }}
          </DialogDescription>
        </DialogHeader>

        <template v-if="selectedRoom">
          <div v-if="!isEditingCapacity" class="grid gap-4 sm:grid-cols-2">
            <div class="space-y-1">
              <p class="text-sm text-muted-foreground">{{ text('Ruang rapat', 'Meeting room') }}</p>
              <p class="font-medium">{{ selectedRoom.name }}</p>
            </div>
            <div class="space-y-1">
              <p class="text-sm text-muted-foreground">{{ text('Lokasi plant', 'Plant location') }}</p>
              <p class="font-medium">{{ selectedRoom.plant_location }}</p>
            </div>
            <div class="space-y-1">
              <p class="text-sm text-muted-foreground">{{ text('Status node', 'Node status') }}</p>
              <Badge :variant="selectedRoom.is_active ? 'secondary' : 'outline'">
                {{ selectedRoom.is_active ? text('Aktif', 'Active') : text('Nonaktif', 'Inactive') }}
              </Badge>
            </div>
            <div class="space-y-1">
              <p class="text-sm text-muted-foreground">{{ text('Kapasitas', 'Capacity') }}</p>
              <p class="font-medium">
                {{ selectedRoom.capacity === null ? text('Belum diatur', 'Not set') : text(`${selectedRoom.capacity} orang`, `${selectedRoom.capacity} people`) }}
              </p>
            </div>
            <p class="rounded-lg border bg-muted/30 px-3 py-2 text-sm text-muted-foreground sm:col-span-2">
              {{ text('Kapasitas hanya informasi. Booking resmi dan ketersediaan tetap dikelola di Paraspace.', 'Capacity is informational. Official bookings and availability remain managed in Paraspace.') }}
            </p>
          </div>

          <form v-else class="space-y-4" @submit.prevent="saveCapacity">
            <div class="space-y-2">
              <Label for="meeting-room-capacity">{{ text('Kapasitas tempat duduk (orang)', 'Seating capacity (people)') }}</Label>
              <Input
                id="meeting-room-capacity"
                v-model="capacityDraft"
                type="number"
                min="1"
                step="1"
                :placeholder="text('Belum diatur', 'Not set')"
              />
              <p class="text-xs text-muted-foreground">
                {{ text('Masukkan bilangan bulat minimal 1. Kosongkan jika kapasitas belum diketahui.', 'Enter a whole number of at least 1. Leave blank if the capacity is unknown.') }}
              </p>
            </div>
            <p v-if="saveError" role="alert" class="text-sm text-destructive">{{ saveError }}</p>
            <p v-if="dialogSuccess" role="status" class="text-sm text-emerald-700 dark:text-emerald-300">{{ dialogSuccess }}</p>
            <DialogFooter>
              <Button type="button" variant="outline" :disabled="isSavingCapacity" @click="cancelEditingCapacity">
                {{ text('Batal', 'Cancel') }}
              </Button>
              <Button type="submit" :disabled="isSavingCapacity">
                {{ isSavingCapacity ? text('Menyimpan...', 'Saving...') : text('Simpan kapasitas', 'Save capacity') }}
              </Button>
            </DialogFooter>
          </form>

          <p v-if="!isEditingCapacity && dialogSuccess" role="status" class="text-sm text-emerald-700 dark:text-emerald-300">
            {{ dialogSuccess }}
          </p>
          <DialogFooter v-if="!isEditingCapacity">
            <Button variant="outline" @click="handleRoomDialogOpenChange(false)">
              {{ text('Tutup', 'Close') }}
            </Button>
            <Button @click="startEditingCapacity">
              <Pencil class="size-4" />{{ text('Ubah kapasitas', 'Edit capacity') }}
            </Button>
          </DialogFooter>
        </template>
      </DialogContent>
    </Dialog>
  </div>
</template>
