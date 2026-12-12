<script setup lang="ts">
import { Activity, Building2, Database, RefreshCw, Truck, Users } from 'lucide-vue-next'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'

definePageMeta({ layout: 'dashboard', path: '/dashboard/super-admin' })
const supabase = useSupabaseClient()
const { text } = useAppLanguage()

type PlantSummary = {
  name: string
  activeNodes: number
  truckRegistrations: number
}

const isLoading = ref(true)
const pageError = ref('')
const databaseConnected = ref(false)
const lastCheckedAt = ref<Date | null>(null)
const plantSummaries = ref<PlantSummary[]>([])
const metrics = ref({
  users: 0,
  truckRegistrations: 0,
  guestVisits: 0,
  activeNodes: 0,
})

function getJakartaDayBounds() {
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Asia/Jakarta',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(new Date())
  const year = parts.find(part => part.type === 'year')?.value
  const month = parts.find(part => part.type === 'month')?.value
  const day = parts.find(part => part.type === 'day')?.value
  if (!year || !month || !day) throw new Error('Unable to determine current Jakarta date.')

  const start = new Date(`${year}-${month}-${day}T00:00:00+07:00`)
  return {
    start: start.toISOString(),
    end: new Date(start.getTime() + 24 * 60 * 60 * 1000).toISOString(),
  }
}

function getErrorMessage(error: unknown) {
  if (error instanceof Error) return error.message
  if (typeof error === 'object' && error !== null && 'message' in error
    && typeof error.message === 'string') {
    return error.message
  }
  return text('Ringkasan Super Admin gagal dimuat.', 'Super Admin overview failed to load.')
}

async function loadOverview() {
  isLoading.value = true
  pageError.value = ''
  databaseConnected.value = false

  try {
    const { start, end } = getJakartaDayBounds()
    const [
      userCountResult,
      queueCountResult,
      guestCountResult,
      activeNodeCountResult,
      nodeResult,
      profilePlantResult,
    ] = await Promise.all([
      supabase.from('profiles').select('id', { count: 'exact', head: true }),
      supabase
        .from('logistics_queues')
        .select('id', { count: 'exact', head: true })
        .gte('created_at', start)
        .lt('created_at', end),
      supabase
        .from('guest_invitations')
        .select('id', { count: 'exact', head: true })
        .gte('checked_in_at', start)
        .lt('checked_in_at', end),
      supabase
        .from('map_nodes')
        .select('id', { count: 'exact', head: true })
        .eq('is_active', true),
      supabase
        .from('map_nodes')
        .select('id, plant_location, is_active'),
      supabase
        .from('profiles')
        .select('plant_location'),
    ])

    const queryResults = [
      userCountResult,
      queueCountResult,
      guestCountResult,
      activeNodeCountResult,
      nodeResult,
      profilePlantResult,
    ]
    const failedResult = queryResults.find(result => result.error)
    if (failedResult?.error) throw failedResult.error

    const nodes = nodeResult.data ?? []
    const plants = [...new Set([
      ...nodes.map(node => node.plant_location),
      ...(profilePlantResult.data ?? []).map(profile => profile.plant_location),
    ].filter((location): location is string => (
      typeof location === 'string' && location.trim().length > 0
    )).map(location => location.trim()))].sort((first, second) => first.localeCompare(second))

    const plantTraffic = await Promise.all(plants.map(async (plant) => {
      const { count, error } = await supabase
        .from('logistics_queues')
        .select('id', { count: 'exact', head: true })
        .eq('plant_location', plant)
        .gte('created_at', start)
        .lt('created_at', end)
      if (error) throw error
      return {
        name: plant,
        activeNodes: nodes.filter(node => (
          node.plant_location === plant && node.is_active === true
        )).length,
        truckRegistrations: count ?? 0,
      }
    }))

    metrics.value = {
      users: userCountResult.count ?? 0,
      truckRegistrations: queueCountResult.count ?? 0,
      guestVisits: guestCountResult.count ?? 0,
      activeNodes: activeNodeCountResult.count ?? 0,
    }
    plantSummaries.value = plantTraffic
    databaseConnected.value = true
    lastCheckedAt.value = new Date()
  } catch (error) {
    console.error('Unable to load Super Admin overview', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

const lastCheckedLabel = computed(() => {
  if (!lastCheckedAt.value) return text('Belum diperiksa', 'Not checked yet')
  return new Intl.DateTimeFormat('id-ID', { dateStyle: 'medium', timeStyle: 'short' })
    .format(lastCheckedAt.value)
})

onMounted(() => {
  void loadOverview()
})
</script>

<template>
  <div class="space-y-6">
    <Card>
      <CardContent class="flex flex-wrap items-center justify-between gap-5 bg-gradient-to-r from-primary/10 via-card to-card p-6">
        <div>
          <p class="text-xs uppercase tracking-[0.2em] text-primary">{{ text('Administrasi sistem', 'System administration') }}</p>
          <h1 class="mt-2 text-3xl font-semibold tracking-tight">{{ text('Ringkasan Super Admin', 'Super Admin overview') }}</h1>
          <p class="mt-2 text-sm text-muted-foreground">{{ text('Statistik lintas plant berdasarkan data operasional aktual.', 'Cross-plant statistics from current operational data.') }}</p>
        </div>
        <Button variant="outline" :disabled="isLoading" @click="loadOverview">
          <RefreshCw class="size-4" :class="isLoading ? 'animate-spin' : ''" />
          {{ text('Muat ulang', 'Refresh') }}
        </Button>
      </CardContent>
    </Card>

    <p v-if="pageError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">
      {{ pageError }}
    </p>

    <section class="grid gap-4 sm:grid-cols-2 xl:grid-cols-4" :aria-label="text('Statistik sistem', 'System statistics')">
      <Card>
        <CardHeader class="flex-row items-start justify-between space-y-0">
          <div><CardDescription>{{ text('Akun terdaftar', 'Registered accounts') }}</CardDescription><CardTitle class="mt-2 text-3xl">{{ isLoading ? '—' : metrics.users }}</CardTitle></div>
          <Users class="size-5 text-primary" />
        </CardHeader>
      </Card>
      <Card>
        <CardHeader class="flex-row items-start justify-between space-y-0">
          <div><CardDescription>{{ text('Registrasi truk hari ini', 'Truck registrations today') }}</CardDescription><CardTitle class="mt-2 text-3xl">{{ isLoading ? '—' : metrics.truckRegistrations }}</CardTitle></div>
          <Truck class="size-5 text-primary" />
        </CardHeader>
      </Card>
      <Card>
        <CardHeader class="flex-row items-start justify-between space-y-0">
          <div><CardDescription>{{ text('Tamu check-in hari ini', 'Guest check-ins today') }}</CardDescription><CardTitle class="mt-2 text-3xl">{{ isLoading ? '—' : metrics.guestVisits }}</CardTitle></div>
          <Building2 class="size-5 text-primary" />
        </CardHeader>
      </Card>
      <Card>
        <CardHeader class="flex-row items-start justify-between space-y-0">
          <div><CardDescription>{{ text('Node aktif', 'Active map nodes') }}</CardDescription><CardTitle class="mt-2 text-3xl">{{ isLoading ? '—' : metrics.activeNodes }}</CardTitle></div>
          <Activity class="size-5 text-primary" />
        </CardHeader>
      </Card>
    </section>

    <Card>
      <CardHeader class="flex-row items-start justify-between space-y-0">
        <div>
          <CardTitle class="flex items-center gap-2"><Database class="size-5" />{{ text('Konektivitas sistem', 'System connectivity') }}</CardTitle>
          <CardDescription class="mt-1">{{ text('Status database berasal dari request nyata; integrasi yang belum dihubungkan tidak ditampilkan seolah aktif.', 'Database status comes from live requests; unconfigured integrations are not shown as operational.') }}</CardDescription>
        </div>
      </CardHeader>
      <CardContent class="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        <div class="flex items-center justify-between rounded-lg border p-3">
          <span class="text-sm font-medium">Supabase</span>
          <Badge :variant="databaseConnected ? 'secondary' : 'outline'">
            {{ isLoading ? text('Memeriksa', 'Checking') : databaseConnected ? text('Terhubung', 'Connected') : text('Tidak tersedia', 'Unavailable') }}
          </Badge>
        </div>
        <div class="flex items-center justify-between rounded-lg border p-3">
          <span class="text-sm font-medium">OpenWA</span>
          <Badge variant="outline">{{ text('Belum terhubung', 'Not connected') }}</Badge>
        </div>
        <div class="flex items-center justify-between rounded-lg border p-3">
          <span class="text-sm font-medium">MikroTik / RADIUS</span>
          <Badge variant="outline">{{ text('Belum terhubung', 'Not connected') }}</Badge>
        </div>
        <div class="flex items-center justify-between rounded-lg border p-3">
          <span class="text-sm font-medium">{{ text('Pengiriman email', 'Email delivery') }}</span>
          <Badge variant="outline">{{ text('Ditunda', 'Deferred') }}</Badge>
        </div>
      </CardContent>
      <CardContent class="pt-0 text-xs text-muted-foreground">
        {{ text(`Terakhir diperiksa: ${lastCheckedLabel}`, `Last checked: ${lastCheckedLabel}`) }}
      </CardContent>
    </Card>

    <Card>
      <CardHeader>
        <CardTitle>{{ text('Aktivitas per plant', 'Activity by plant') }}</CardTitle>
        <CardDescription>{{ text('Daftar plant diturunkan dari profil dan node yang tercatat; registrasi truk dihitung dari waktu pembuatan antrean.', 'Plants are derived from profiles and recorded nodes; truck registrations use queue creation time.') }}</CardDescription>
      </CardHeader>
      <CardContent>
        <div class="overflow-x-auto">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Plant</TableHead>
                <TableHead>{{ text('Node aktif', 'Active nodes') }}</TableHead>
                <TableHead>{{ text('Registrasi truk hari ini', 'Truck registrations today') }}</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              <TableRow v-if="isLoading"><TableCell colspan="3" class="h-20 text-center text-muted-foreground">{{ text('Memuat ringkasan plant...', 'Loading plant summary...') }}</TableCell></TableRow>
              <TableRow v-else-if="plantSummaries.length === 0"><TableCell colspan="3" class="h-20 text-center text-muted-foreground">{{ text('Belum ada data plant.', 'No plant data found.') }}</TableCell></TableRow>
              <TableRow v-for="plant in plantSummaries" :key="plant.name">
                <TableCell class="font-medium">{{ plant.name }}</TableCell>
                <TableCell>{{ plant.activeNodes }}</TableCell>
                <TableCell>{{ plant.truckRegistrations }}</TableCell>
              </TableRow>
            </TableBody>
          </Table>
        </div>
      </CardContent>
    </Card>
  </div>
</template>
