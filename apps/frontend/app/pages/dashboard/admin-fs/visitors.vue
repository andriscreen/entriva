<script setup lang="ts">
import { ChevronLeft, ChevronRight, RefreshCw, Users } from 'lucide-vue-next'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { Input } from '@/components/ui/input'
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'
import {
  getEffectiveGuestInvitationStatus,
  type GuestInvitationDisplayStatus,
} from '@/utils/guestInvitations'

definePageMeta({ layout: 'dashboard' })
const supabase = useSupabaseClient()
const { language, text } = useAppLanguage()

type GuestStatus = 'invited' | 'checked_in' | 'completed' | 'cancelled'
type VisitorFilter = 'all' | GuestInvitationDisplayStatus
type Visitor = {
  id: string
  guest_name: string
  guest_company: string | null
  guest_email: string | null
  host_id: string | null
  meeting_room: string | null
  purpose: string
  visit_date: string
  checked_in_at: string | null
  checked_out_at: string | null
  status: GuestStatus
}

const pageSize = 25
const visitorFilters: VisitorFilter[] = ['all', 'invited', 'checked_in', 'completed', 'cancelled', 'expired']
const page = ref(0)
const statusFilter = ref<VisitorFilter>('all')
const searchInput = ref('')
const searchTerm = ref('')
const visitors = ref<Visitor[]>([])
const hostNames = ref<Record<string, string>>({})
const totalCount = ref(0)
const isLoading = ref(true)
const pageError = ref('')

const pageCount = computed(() => Math.max(1, Math.ceil(totalCount.value / pageSize)))

function getTodayBoundsInJakarta() {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Jakarta',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(new Date())
  const part = (type: 'year' | 'month' | 'day') => (
    parts.find(item => item.type === type)?.value ?? ''
  )
  const dateKey = `${part('year')}-${part('month')}-${part('day')}`
  const start = new Date(`${dateKey}T00:00:00+07:00`)

  return {
    start: start.toISOString(),
    end: new Date(start.getTime() + 24 * 60 * 60 * 1000).toISOString(),
  }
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

function statusVariant(status: GuestInvitationDisplayStatus) {
  if (status === 'expired' || status === 'cancelled') return 'destructive'
  if (status === 'checked_in' || status === 'completed') return 'secondary'
  return 'outline'
}

function getErrorMessage(error: unknown) {
  if (error instanceof Error) return error.message
  if (typeof error === 'object' && error !== null && 'message' in error
    && typeof error.message === 'string') {
    return error.message
  }
  return text('Daftar tamu gagal dimuat.', 'The visitor list could not be loaded.')
}

function filterLabel(status: VisitorFilter) {
  const labels: Record<VisitorFilter, [string, string]> = {
    all: ['Semua status', 'All statuses'],
    invited: ['Menunggu kedatangan', 'Awaiting arrival'],
    checked_in: ['Tamu sudah tiba', 'Guest arrived'],
    completed: ['Selesai', 'Completed'],
    cancelled: ['Dibatalkan', 'Cancelled'],
    expired: ['Kedaluwarsa', 'Expired'],
  }
  return text(...labels[status])
}

async function loadVisitors() {
  isLoading.value = true
  pageError.value = ''

  try {
    const { start } = getTodayBoundsInJakarta()
    let query = supabase
      .from('guest_invitations')
      .select(
        'id, guest_name, guest_company, guest_email, host_id, meeting_room, purpose, visit_date, checked_in_at, checked_out_at, status',
        { count: 'exact' },
      )
      .order('visit_date', { ascending: false })

    if (statusFilter.value === 'expired') {
      query = query.eq('status', 'invited').lt('visit_date', start)
    } else if (statusFilter.value === 'invited') {
      query = query.eq('status', 'invited').gte('visit_date', start)
    } else if (statusFilter.value !== 'all') {
      query = query.eq('status', statusFilter.value)
    }

    if (searchTerm.value) {
      query = query.ilike('guest_name', `%${searchTerm.value}%`)
    }

    const from = page.value * pageSize
    const { data, error, count } = await query.range(from, from + pageSize - 1)
    if (error) throw error

    visitors.value = (data ?? []) as Visitor[]
    totalCount.value = count ?? 0

    const hostIds = [...new Set(visitors.value
      .map(visitor => visitor.host_id)
      .filter((hostId): hostId is string => Boolean(hostId)))]
    if (hostIds.length > 0) {
      const { data: profiles, error: profileError } = await supabase
        .from('profiles')
        .select('id, full_name')
        .in('id', hostIds)
      if (profileError) throw profileError
      hostNames.value = Object.fromEntries((profiles ?? []).map(profile => [profile.id, profile.full_name]))
    } else {
      hostNames.value = {}
    }
  } catch (error) {
    console.error('Unable to load Admin FS visitor monitor', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

function applyFilters() {
  page.value = 0
  searchTerm.value = searchInput.value.trim()
  void loadVisitors()
}

function changePage(nextPage: number) {
  if (nextPage < 0 || nextPage >= pageCount.value) return
  page.value = nextPage
  void loadVisitors()
}

onMounted(() => {
  void loadVisitors()
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-4">
      <div>
        <p class="text-sm text-muted-foreground">{{ text('Layanan fasilitas', 'Facility services') }}</p>
        <h1 class="text-3xl font-semibold tracking-tight">{{ text('Monitor tamu', 'Visitor monitor') }}</h1>
      </div>
      <Button variant="outline" :disabled="isLoading" @click="loadVisitors">
        <RefreshCw class="size-4" :class="isLoading ? 'animate-spin' : ''" />
        {{ text('Muat ulang', 'Refresh') }}
      </Button>
    </div>

    <p v-if="pageError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">
      {{ pageError }}
    </p>

    <Card>
      <CardHeader>
        <CardTitle class="flex items-center gap-2"><Users class="size-5" />{{ text('Log kunjungan seluruh host', 'All-host visitor log') }}</CardTitle>
        <CardDescription>{{ text('Pantau jadwal, host, status gerbang, dan waktu check-in/check-out tamu.', 'Monitor schedules, hosts, gate status, and guest check-in/check-out times.') }}</CardDescription>
      </CardHeader>
      <CardContent class="space-y-4">
        <div class="flex flex-col gap-3 sm:flex-row">
          <Input
            v-model="searchInput"
            :placeholder="text('Cari nama tamu...', 'Search guest name...')"
            class="sm:max-w-xs"
            @keydown.enter="applyFilters"
          />
          <Select v-model="statusFilter">
            <SelectTrigger class="sm:max-w-xs">
              <SelectValue :placeholder="text('Semua status', 'All statuses')" />
            </SelectTrigger>
            <SelectContent>
              <SelectItem v-for="status in visitorFilters" :key="status" :value="status">
                {{ filterLabel(status) }}
              </SelectItem>
            </SelectContent>
          </Select>
          <Button variant="outline" @click="applyFilters">{{ text('Terapkan', 'Apply') }}</Button>
        </div>

        <p class="rounded-lg border bg-muted/30 px-3 py-2 text-sm text-muted-foreground">
          {{ text('Ruang rapat yang tampil adalah pilihan host. Pemesanan resmi ruang rapat dilakukan melalui Paraspace.', 'Meeting rooms shown here are the host’s requested choices. Official room bookings are made through Paraspace.') }}
        </p>

        <div class="overflow-x-auto">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>{{ text('Tamu', 'Visitor') }}</TableHead>
                <TableHead>{{ text('Host', 'Host') }}</TableHead>
                <TableHead>{{ text('Ruang rapat', 'Meeting room') }}</TableHead>
                <TableHead>{{ text('Jadwal', 'Schedule') }}</TableHead>
                <TableHead>{{ text('Check-in', 'Check-in') }}</TableHead>
                <TableHead>{{ text('Check-out', 'Check-out') }}</TableHead>
                <TableHead>{{ text('Status', 'Status') }}</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              <TableRow v-if="isLoading">
                <TableCell colspan="7" class="h-24 text-center text-muted-foreground">{{ text('Memuat daftar tamu...', 'Loading visitors...') }}</TableCell>
              </TableRow>
              <TableRow v-else-if="visitors.length === 0">
                <TableCell colspan="7" class="h-24 text-center text-muted-foreground">{{ text('Tidak ada data tamu untuk filter ini.', 'No visitors match these filters.') }}</TableCell>
              </TableRow>
              <TableRow v-for="visitor in visitors" :key="visitor.id">
                <TableCell>
                  <span class="block font-medium">{{ visitor.guest_name }}</span>
                  <span class="block text-xs text-muted-foreground">{{ visitor.guest_company || '—' }}</span>
                  <span v-if="visitor.guest_email" class="block text-xs text-muted-foreground">{{ visitor.guest_email }}</span>
                  <span class="block max-w-xs truncate text-xs text-muted-foreground">{{ visitor.purpose }}</span>
                </TableCell>
                <TableCell>{{ visitor.host_id ? hostNames[visitor.host_id] || '—' : '—' }}</TableCell>
                <TableCell>{{ visitor.meeting_room || '—' }}</TableCell>
                <TableCell>{{ formatVisitDate(visitor.visit_date) }}</TableCell>
                <TableCell>{{ visitor.checked_in_at ? formatVisitDate(visitor.checked_in_at) : '—' }}</TableCell>
                <TableCell>{{ visitor.checked_out_at ? formatVisitDate(visitor.checked_out_at) : '—' }}</TableCell>
                <TableCell>
                  <Badge :variant="statusVariant(getEffectiveGuestInvitationStatus(visitor.status, visitor.visit_date))">
                    {{ statusLabel(getEffectiveGuestInvitationStatus(visitor.status, visitor.visit_date)) }}
                  </Badge>
                </TableCell>
              </TableRow>
            </TableBody>
          </Table>
        </div>

        <div class="flex flex-wrap items-center justify-between gap-3">
          <p class="text-sm text-muted-foreground">
            {{ text(
              totalCount === 0 ? 'Tidak ada hasil' : `Menampilkan ${page * pageSize + 1}–${Math.min((page + 1) * pageSize, totalCount)} dari ${totalCount} tamu`,
              totalCount === 0 ? 'No results' : `Showing ${page * pageSize + 1}–${Math.min((page + 1) * pageSize, totalCount)} of ${totalCount} visitors`,
            ) }}
          </p>
          <div class="flex items-center gap-2">
            <Button variant="outline" size="sm" :disabled="isLoading || page === 0" @click="changePage(page - 1)">
              <ChevronLeft class="size-4" />{{ text('Sebelumnya', 'Previous') }}
            </Button>
            <span class="text-sm text-muted-foreground">{{ page + 1 }} / {{ pageCount }}</span>
            <Button variant="outline" size="sm" :disabled="isLoading || page + 1 >= pageCount" @click="changePage(page + 1)">
              {{ text('Berikutnya', 'Next') }}<ChevronRight class="size-4" />
            </Button>
          </div>
        </div>
      </CardContent>
    </Card>
  </div>
</template>
