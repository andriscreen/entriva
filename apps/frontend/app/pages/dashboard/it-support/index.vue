<script setup lang="ts">
import { Mail, MessageSquareText, RefreshCw, Wifi } from 'lucide-vue-next'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'

definePageMeta({ layout: 'dashboard' })
const supabase = useSupabaseClient()
const { language, text } = useAppLanguage()

const isLoading = ref(true)
const pageError = ref('')
const lastCheckedAt = ref<Date | null>(null)
const voucherStats = ref({
  total: 0,
  available: 0,
  claimed: 0,
  unclassified: 0,
})

function getErrorMessage(error: unknown) {
  if (error instanceof Error) return error.message
  if (typeof error === 'object' && error !== null && 'message' in error
    && typeof error.message === 'string') {
    return error.message
  }
  return text('Terjadi kesalahan. Silakan coba kembali.', 'Something went wrong. Please try again.')
}

async function loadStatus() {
  isLoading.value = true
  pageError.value = ''

  try {
    const [totalResult, availableResult, claimedResult] = await Promise.all([
      supabase.from('wifi_vouchers').select('id', { count: 'exact', head: true }),
      supabase.from('wifi_vouchers').select('id', { count: 'exact', head: true }).eq('is_used', false),
      supabase.from('wifi_vouchers').select('id', { count: 'exact', head: true }).eq('is_used', true),
    ])
    if (totalResult.error) throw totalResult.error
    if (availableResult.error) throw availableResult.error
    if (claimedResult.error) throw claimedResult.error

    const total = totalResult.count ?? 0
    const available = availableResult.count ?? 0
    const claimed = claimedResult.count ?? 0
    voucherStats.value = {
      total,
      available,
      claimed,
      unclassified: Math.max(0, total - available - claimed),
    }
    lastCheckedAt.value = new Date()
  } catch (error) {
    console.error('Unable to load IT Support status', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

const lastCheckedLabel = computed(() => {
  if (!lastCheckedAt.value) return text('Belum diperiksa', 'Not checked yet')
  return new Intl.DateTimeFormat(language.value === 'en' ? 'en-US' : 'id-ID', {
    dateStyle: 'medium',
    timeStyle: 'short',
  }).format(lastCheckedAt.value)
})

onMounted(() => {
  void loadStatus()
})
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-4">
      <div>
        <p class="text-sm text-muted-foreground">{{ text('Infrastruktur dan akses', 'Infrastructure and access') }}</p>
        <h1 class="text-3xl font-semibold tracking-tight">{{ text('Status sistem IT', 'IT system status') }}</h1>
      </div>
      <Button variant="outline" :disabled="isLoading" @click="loadStatus">
        <RefreshCw class="size-4" :class="isLoading ? 'animate-spin' : ''" />
        {{ text('Perbarui status', 'Refresh status') }}
      </Button>
    </div>

    <p v-if="pageError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">
      {{ pageError }}
    </p>

    <section class="grid gap-4 md:grid-cols-3" :aria-label="text('Status integrasi', 'Integration status')">
      <Card>
        <CardHeader class="flex-row items-start justify-between space-y-0">
          <div>
            <CardDescription>OpenWA</CardDescription>
            <CardTitle class="mt-2 text-lg">{{ text('Belum diintegrasikan', 'Not integrated') }}</CardTitle>
          </div>
          <MessageSquareText class="size-5 text-muted-foreground" />
        </CardHeader>
        <CardContent class="pt-0">
          <Badge variant="outline">{{ text('Health check belum tersedia', 'Health check unavailable') }}</Badge>
        </CardContent>
      </Card>

      <Card>
        <CardHeader class="flex-row items-start justify-between space-y-0">
          <div>
            <CardDescription>{{ text('MikroTik RADIUS', 'MikroTik RADIUS') }}</CardDescription>
            <CardTitle class="mt-2 text-lg">{{ text('Belum diintegrasikan', 'Not integrated') }}</CardTitle>
          </div>
          <Wifi class="size-5 text-muted-foreground" />
        </CardHeader>
        <CardContent class="pt-0">
          <Badge variant="outline">{{ text('Status router belum diperiksa', 'Router status not checked') }}</Badge>
        </CardContent>
      </Card>

      <Card>
        <CardHeader class="flex-row items-start justify-between space-y-0">
          <div>
            <CardDescription>{{ text('Pengiriman email', 'Email delivery') }}</CardDescription>
            <CardTitle class="mt-2 text-lg">{{ text('Ditunda', 'Deferred') }}</CardTitle>
          </div>
          <Mail class="size-5 text-muted-foreground" />
        </CardHeader>
        <CardContent class="pt-0">
          <Badge variant="outline">{{ text('Penyedia email belum dipilih', 'Email provider not selected') }}</Badge>
        </CardContent>
      </Card>
    </section>

    <Card>
      <CardHeader>
        <CardTitle>{{ text('Pool voucher Wi-Fi', 'WiFi voucher pool') }}</CardTitle>
        <CardDescription>
          {{ text('Jumlah dari data voucher di aplikasi; ini bukan pemeriksaan koneksi MikroTik.', 'Counts from the app voucher records; this is not a MikroTik connectivity check.') }}
        </CardDescription>
      </CardHeader>
      <CardContent>
        <div class="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          <div class="rounded-xl border p-4">
            <p class="text-sm text-muted-foreground">{{ text('Total kode', 'Total codes') }}</p>
            <p class="mt-2 text-3xl font-semibold">{{ isLoading ? '—' : voucherStats.total }}</p>
          </div>
          <div class="rounded-xl border p-4">
            <p class="text-sm text-muted-foreground">{{ text('Tersedia', 'Available') }}</p>
            <p class="mt-2 text-3xl font-semibold">{{ isLoading ? '—' : voucherStats.available }}</p>
          </div>
          <div class="rounded-xl border p-4">
            <p class="text-sm text-muted-foreground">{{ text('Terklaim / digunakan', 'Claimed / used') }}</p>
            <p class="mt-2 text-3xl font-semibold">{{ isLoading ? '—' : voucherStats.claimed }}</p>
          </div>
          <div class="rounded-xl border p-4">
            <p class="text-sm text-muted-foreground">{{ text('Status belum ditentukan', 'Unclassified status') }}</p>
            <p class="mt-2 text-3xl font-semibold">{{ isLoading ? '—' : voucherStats.unclassified }}</p>
          </div>
        </div>
        <p class="mt-4 text-xs text-muted-foreground">
          {{ text(`Terakhir diperbarui: ${lastCheckedLabel}`, `Last refreshed: ${lastCheckedLabel}`) }}
        </p>
      </CardContent>
    </Card>
  </div>
</template>
