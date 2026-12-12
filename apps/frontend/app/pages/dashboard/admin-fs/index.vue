<script setup lang="ts">
import { BedDouble, CalendarDays, CheckCircle2, Clock3, RefreshCw, Users } from 'lucide-vue-next'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'

definePageMeta({ layout: 'dashboard' })
const supabase = useSupabaseClient()
const { language, text } = useAppLanguage()

type GuestStatus = 'invited' | 'checked_in' | 'completed' | 'cancelled'
type TodayVisitor = {
  id: string
  guest_name: string
  guest_company: string | null
  host_id: string | null
  meeting_room: string | null
  visit_date: string
  status: GuestStatus
}

const isLoading = ref(true)
const pageError = ref('')
const invitedCount = ref(0)
const checkedInCount = ref(0)
const completedCount = ref(0)
const todayVisitors = ref<TodayVisitor[]>([])
const hostNames = ref<Record<string, string>>({})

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

function statusLabel(status: GuestStatus) {
  const labels: Record<GuestStatus, [string, string]> = {
    invited: ['Menunggu kedatangan', 'Awaiting arrival'],
    checked_in: ['Tamu sudah tiba', 'Guest arrived'],
    completed: ['Selesai', 'Completed'],
    cancelled: ['Dibatalkan', 'Cancelled'],
  }
  return text(...labels[status])
}

function getStatusVariant(status: GuestStatus) {
  if (status === 'completed') return 'secondary'
  if (status === 'cancelled') return 'destructive'
  return 'outline'
}

function getErrorMessage(error: unknown) {
  if (error instanceof Error) return error.message
  if (typeof error === 'object' && error !== null && 'message' in error
    && typeof error.message === 'string') {
    return error.message
  }
  return text('Ringkasan tamu gagal dimuat.', 'Visitor overview could not be loaded.')
}

async function loadOverview() {
  isLoading.value = true
  pageError.value = ''

  try {
    const { start, end } = getTodayBoundsInJakarta()
    const countForStatus = (status: GuestStatus) => supabase
      .from('guest_invitations')
      .select('id', { count: 'exact', head: true })
      .gte('visit_date', start)
      .lt('visit_date', end)
      .eq('status', status)

    const [invitedResult, checkedInResult, completedResult, visitorResult] = await Promise.all([
      countForStatus('invited'),
      countForStatus('checked_in'),
      countForStatus('completed'),
      supabase
        .from('guest_invitations')
        .select('id, guest_name, guest_company, host_id, meeting_room, visit_date, status')
        .gte('visit_date', start)
        .lt('visit_date', end)
        .neq('status', 'cancelled')
        .order('visit_date', { ascending: true })
        .limit(8),
    ])

    for (const result of [invitedResult, checkedInResult, completedResult, visitorResult]) {
      if (result.error) throw result.error
    }

    invitedCount.value = invitedResult.count ?? 0
    checkedInCount.value = checkedInResult.count ?? 0
    completedCount.value = completedResult.count ?? 0
    todayVisitors.value = (visitorResult.data ?? []) as TodayVisitor[]

    const hostIds = [...new Set(todayVisitors.value
      .map(visitor => visitor.host_id)
      .filter((hostId): hostId is string => Boolean(hostId)))]
    if (hostIds.length > 0) {
      const { data, error } = await supabase
        .from('profiles')
        .select('id, full_name')
        .in('id', hostIds)
      if (error) throw error
      hostNames.value = Object.fromEntries((data ?? []).map(profile => [profile.id, profile.full_name]))
    } else {
      hostNames.value = {}
    }
  } catch (error) {
    console.error('Unable to load Admin FS overview', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

onMounted(() => {
  void loadOverview()
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-4">
      <div>
        <p class="text-sm text-muted-foreground">{{ text('Layanan fasilitas', 'Facility services') }}</p>
        <h1 class="text-3xl font-semibold tracking-tight">{{ text('Ringkasan Admin FS', 'Admin FS overview') }}</h1>
      </div>
      <Button variant="outline" :disabled="isLoading" @click="loadOverview">
        <RefreshCw class="size-4" :class="isLoading ? 'animate-spin' : ''" />
        {{ text('Muat ulang', 'Refresh') }}
      </Button>
    </div>

    <p v-if="pageError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">
      {{ pageError }}
    </p>

    <section class="grid gap-4 md:grid-cols-3" :aria-label="text('Status tamu hari ini', 'Today’s visitor status')">
      <Card>
        <CardHeader class="pb-2">
          <CardDescription class="flex items-center gap-2"><CalendarDays class="size-4" />{{ text('Undangan hari ini', 'Invited today') }}</CardDescription>
          <CardTitle class="text-3xl">{{ isLoading ? '—' : invitedCount }}</CardTitle>
        </CardHeader>
        <CardContent class="pt-0"><p class="text-xs text-muted-foreground">{{ text('Menunggu kedatangan', 'Awaiting arrival') }}</p></CardContent>
      </Card>
      <Card>
        <CardHeader class="pb-2">
          <CardDescription class="flex items-center gap-2"><Users class="size-4" />{{ text('Sudah check-in', 'Checked in') }}</CardDescription>
          <CardTitle class="text-3xl">{{ isLoading ? '—' : checkedInCount }}</CardTitle>
        </CardHeader>
        <CardContent class="pt-0"><p class="text-xs text-muted-foreground">{{ text('Tamu yang sudah tiba di gerbang', 'Guests who have arrived at the gate') }}</p></CardContent>
      </Card>
      <Card>
        <CardHeader class="pb-2">
          <CardDescription class="flex items-center gap-2"><CheckCircle2 class="size-4" />{{ text('Kunjungan selesai', 'Completed visits') }}</CardDescription>
          <CardTitle class="text-3xl">{{ isLoading ? '—' : completedCount }}</CardTitle>
        </CardHeader>
        <CardContent class="pt-0"><p class="text-xs text-muted-foreground">{{ text('Sudah check-out', 'Checked out') }}</p></CardContent>
      </Card>
    </section>

    <Card>
      <CardHeader class="flex flex-row flex-wrap items-start justify-between gap-3">
        <div>
          <CardTitle class="flex items-center gap-2"><Clock3 class="size-5" />{{ text('Jadwal tamu hari ini', 'Today’s visitors') }}</CardTitle>
          <CardDescription>{{ text('Data undangan seluruh host Paragonian.', 'Invitations from all Paragonian hosts.') }}</CardDescription>
        </div>
        <Button as-child variant="outline">
          <NuxtLink to="/dashboard/admin-fs/visitors">{{ text('Buka monitor tamu', 'Open visitor monitor') }}</NuxtLink>
        </Button>
      </CardHeader>
      <CardContent>
        <Table>
          <TableHeader>
            <TableRow>
              <TableHead>{{ text('Tamu', 'Visitor') }}</TableHead>
              <TableHead>{{ text('Host', 'Host') }}</TableHead>
              <TableHead>{{ text('Ruang rapat', 'Meeting room') }}</TableHead>
              <TableHead>{{ text('Jadwal', 'Schedule') }}</TableHead>
              <TableHead>{{ text('Status', 'Status') }}</TableHead>
            </TableRow>
          </TableHeader>
          <TableBody>
            <TableRow v-if="isLoading">
              <TableCell colspan="5" class="h-24 text-center text-muted-foreground">{{ text('Memuat data tamu...', 'Loading visitors...') }}</TableCell>
            </TableRow>
            <TableRow v-else-if="todayVisitors.length === 0">
              <TableCell colspan="5" class="h-24 text-center text-muted-foreground">{{ text('Tidak ada tamu terjadwal hari ini.', 'No visitors are scheduled today.') }}</TableCell>
            </TableRow>
            <TableRow v-for="visitor in todayVisitors" :key="visitor.id">
              <TableCell>
                <span class="block font-medium">{{ visitor.guest_name }}</span>
                <span class="text-xs text-muted-foreground">{{ visitor.guest_company || '—' }}</span>
              </TableCell>
              <TableCell>{{ visitor.host_id ? hostNames[visitor.host_id] || '—' : '—' }}</TableCell>
              <TableCell>{{ visitor.meeting_room || '—' }}</TableCell>
              <TableCell>{{ formatVisitDate(visitor.visit_date) }}</TableCell>
              <TableCell><Badge :variant="getStatusVariant(visitor.status)">{{ statusLabel(visitor.status) }}</Badge></TableCell>
            </TableRow>
          </TableBody>
        </Table>
      </CardContent>
    </Card>

    <section class="grid gap-4 md:grid-cols-2">
      <Card>
        <CardHeader>
          <CardTitle class="flex items-center gap-2"><Users class="size-5" />{{ text('Monitor semua kunjungan', 'Monitor all visits') }}</CardTitle>
          <CardDescription>{{ text('Pantau tamu dari seluruh host dan status gerbang.', 'Track visitors from all hosts and gate statuses.') }}</CardDescription>
        </CardHeader>
        <CardContent>
          <Button as-child variant="outline"><NuxtLink to="/dashboard/admin-fs/visitors">{{ text('Lihat daftar tamu', 'View visitor log') }}</NuxtLink></Button>
        </CardContent>
      </Card>
      <Card>
        <CardHeader>
          <CardTitle class="flex items-center gap-2"><BedDouble class="size-5" />{{ text('Alokasi kamar mess', 'Mess room allocation') }}</CardTitle>
          <CardDescription>{{ text('Atur kamar VIP/reguler dan kapasitas inap tamu.', 'Manage VIP/regular rooms and guest capacity.') }}</CardDescription>
        </CardHeader>
        <CardContent>
          <Button as-child variant="outline"><NuxtLink to="/dashboard/admin-fs/mess">{{ text('Kelola kamar mess', 'Manage mess rooms') }}</NuxtLink></Button>
        </CardContent>
      </Card>
    </section>
  </div>
</template>
