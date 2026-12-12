<script setup lang="ts">
import { ClipboardList, RefreshCw } from 'lucide-vue-next'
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
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'

definePageMeta({ layout: 'dashboard' })
const supabase = useSupabaseClient()
const { language, text } = useAppLanguage()

type AuditLog = {
  id: string
  actor_id: string | null
  actor_role: string
  action: string
  entity_table: string
  entity_id: string | null
  old_values: Record<string, unknown> | null
  new_values: Record<string, unknown> | null
  created_at: string
}

const logs = ref<AuditLog[]>([])
const actorNames = ref<Record<string, string>>({})
const selectedLog = ref<AuditLog | null>(null)
const isLoading = ref(true)
const pageError = ref('')
const actionFilter = ref('all')
const entityFilter = ref('all')
const isDetailDialogOpen = ref(false)

const filteredLogs = computed(() => logs.value.filter((log) => {
  const actionMatches = actionFilter.value === 'all' || log.action === actionFilter.value
  const entityMatches = entityFilter.value === 'all' || log.entity_table === entityFilter.value
  return actionMatches && entityMatches
}))
const actionOptions = computed(() => [...new Set(logs.value.map(log => log.action))].sort())
const entityOptions = computed(() => [...new Set(logs.value.map(log => log.entity_table))].sort())

onMounted(() => {
  void loadAuditLogs()
})

function getErrorMessage(error: unknown) {
  if (typeof error === 'object' && error !== null && 'message' in error
    && typeof error.message === 'string') {
    return error.message
  }
  return text('Audit trail gagal dimuat.', 'Audit trail failed to load.')
}

async function loadAuditLogs() {
  isLoading.value = true
  pageError.value = ''
  try {
    const { data, error } = await supabase
      .from('audit_logs')
      .select('id, actor_id, actor_role, action, entity_table, entity_id, old_values, new_values, created_at')
      .order('created_at', { ascending: false })
      .limit(100)
    if (error) throw error

    logs.value = data ?? []
    const actorIds = [...new Set(logs.value
      .map(log => log.actor_id)
      .filter((id): id is string => Boolean(id)))]
    if (actorIds.length > 0) {
      const { data: profiles, error: profileError } = await supabase
        .from('profiles')
        .select('id, full_name, email')
        .in('id', actorIds)
      if (profileError) throw profileError
      actorNames.value = Object.fromEntries((profiles ?? []).map(profile => [
        profile.id,
        profile.full_name || profile.email,
      ]))
    } else {
      actorNames.value = {}
    }
  } catch (error) {
    console.error('Unable to load Super Admin audit logs', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

function actorLabel(log: AuditLog) {
  return log.actor_id
    ? actorNames.value[log.actor_id] ?? log.actor_id
    : log.actor_role === 'anon'
      ? text('Kiosk / anonim', 'Kiosk / anonymous')
      : text('Sistem', 'System')
}

function actionLabel(action: string) {
  const translations: Record<string, [string, string]> = {
    insert: ['Dibuat', 'Created'],
    update: ['Diubah', 'Updated'],
    delete: ['Dihapus', 'Deleted'],
    update_role_and_plant: ['Perubahan role / plant', 'Role / plant changed'],
    password_reset: ['Reset kata sandi', 'Password reset'],
    activate: ['Akun diaktifkan', 'Account activated'],
    deactivate: ['Akun dinonaktifkan', 'Account deactivated'],
  }
  const value = translations[action]
  return value ? text(value[0], value[1]) : action.replaceAll('_', ' ')
}

function formatTimestamp(value: string) {
  return new Intl.DateTimeFormat(language.value === 'en' ? 'en-US' : 'id-ID', {
    dateStyle: 'medium',
    timeStyle: 'short',
  }).format(new Date(value))
}

function openLogDetails(log: AuditLog) {
  selectedLog.value = log
  isDetailDialogOpen.value = true
}

function handleDetailDialogOpenChange(open: boolean) {
  isDetailDialogOpen.value = open
  if (!open) selectedLog.value = null
}
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-4">
      <div>
        <p class="text-sm text-muted-foreground">{{ text('Keamanan dan tata kelola', 'Security and governance') }}</p>
        <h1 class="text-3xl font-semibold tracking-tight">{{ text('Audit trail', 'Audit trail') }}</h1>
      </div>
      <Button variant="outline" :disabled="isLoading" @click="loadAuditLogs">
        <RefreshCw class="size-4" :class="isLoading ? 'animate-spin' : ''" />{{ text('Muat ulang', 'Refresh') }}
      </Button>
    </div>

    <p v-if="pageError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">{{ pageError }}</p>

    <Card>
      <CardHeader>
        <CardTitle class="flex items-center gap-2"><ClipboardList class="size-5" />{{ text('Aktivitas sistem', 'System activity') }}</CardTitle>
        <CardDescription>{{ text('Menampilkan 100 peristiwa terbaru. Perubahan kritis dicatat tanpa menyimpan QR tamu, nomor telepon, atau kode voucher.', 'Showing the latest 100 events. Critical changes are recorded without guest QR codes, phone numbers, or voucher codes.') }}</CardDescription>
      </CardHeader>
      <CardContent class="space-y-4">
        <div class="grid gap-3 sm:grid-cols-2">
          <Select v-model="actionFilter">
            <SelectTrigger><SelectValue :placeholder="text('Semua aksi', 'All actions')" /></SelectTrigger>
            <SelectContent>
              <SelectItem value="all">{{ text('Semua aksi', 'All actions') }}</SelectItem>
              <SelectItem v-for="action in actionOptions" :key="action" :value="action">{{ actionLabel(action) }}</SelectItem>
            </SelectContent>
          </Select>
          <Select v-model="entityFilter">
            <SelectTrigger><SelectValue :placeholder="text('Semua jenis data', 'All data types')" /></SelectTrigger>
            <SelectContent>
              <SelectItem value="all">{{ text('Semua jenis data', 'All data types') }}</SelectItem>
              <SelectItem v-for="entity in entityOptions" :key="entity" :value="entity">{{ entity }}</SelectItem>
            </SelectContent>
          </Select>
        </div>

        <div class="overflow-x-auto">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>{{ text('Waktu', 'Time') }}</TableHead>
                <TableHead>{{ text('Aktor', 'Actor') }}</TableHead>
                <TableHead>{{ text('Aksi', 'Action') }}</TableHead>
                <TableHead>{{ text('Jenis data', 'Data type') }}</TableHead>
                <TableHead>{{ text('ID data', 'Record ID') }}</TableHead>
                <TableHead />
              </TableRow>
            </TableHeader>
            <TableBody>
              <TableRow v-if="isLoading"><TableCell colspan="6" class="h-20 text-center text-muted-foreground">{{ text('Memuat audit trail...', 'Loading audit trail...') }}</TableCell></TableRow>
              <TableRow v-else-if="filteredLogs.length === 0"><TableCell colspan="6" class="h-20 text-center text-muted-foreground">{{ text('Belum ada aktivitas tercatat untuk filter ini.', 'No recorded activity matches these filters.') }}</TableCell></TableRow>
              <TableRow v-for="log in filteredLogs" :key="log.id">
                <TableCell class="whitespace-nowrap text-xs">{{ formatTimestamp(log.created_at) }}</TableCell>
                <TableCell>
                  <p class="text-sm font-medium">{{ actorLabel(log) }}</p>
                  <p class="text-xs text-muted-foreground">{{ log.actor_role }}</p>
                </TableCell>
                <TableCell><Badge variant="outline">{{ actionLabel(log.action) }}</Badge></TableCell>
                <TableCell class="font-mono text-xs">{{ log.entity_table }}</TableCell>
                <TableCell class="max-w-36 truncate font-mono text-xs">{{ log.entity_id || '—' }}</TableCell>
                <TableCell><Button size="sm" variant="ghost" @click="openLogDetails(log)">{{ text('Detail', 'Details') }}</Button></TableCell>
              </TableRow>
            </TableBody>
          </Table>
        </div>
      </CardContent>
    </Card>

    <Dialog :open="isDetailDialogOpen" @update:open="handleDetailDialogOpenChange">
      <DialogContent class="max-h-[90vh] overflow-y-auto sm:max-w-2xl">
        <DialogHeader>
          <DialogTitle>{{ selectedLog ? actionLabel(selectedLog.action) : text('Detail audit', 'Audit details') }}</DialogTitle>
          <DialogDescription v-if="selectedLog">
            {{ formatTimestamp(selectedLog.created_at) }} · {{ actorLabel(selectedLog) }} · {{ selectedLog.entity_table }}
          </DialogDescription>
        </DialogHeader>
        <div v-if="selectedLog" class="space-y-4">
          <div class="grid gap-3 sm:grid-cols-2">
            <div class="rounded-lg border p-3"><p class="text-xs text-muted-foreground">{{ text('ID data', 'Record ID') }}</p><p class="mt-1 break-all font-mono text-xs">{{ selectedLog.entity_id || '—' }}</p></div>
            <div class="rounded-lg border p-3"><p class="text-xs text-muted-foreground">{{ text('Role aktor', 'Actor role') }}</p><p class="mt-1 text-sm">{{ selectedLog.actor_role }}</p></div>
          </div>
          <div class="grid gap-4 sm:grid-cols-2">
            <section class="space-y-2">
              <h3 class="text-sm font-medium">{{ text('Sebelum', 'Before') }}</h3>
              <pre class="max-h-64 overflow-auto rounded-lg border bg-muted/30 p-3 text-xs">{{ JSON.stringify(selectedLog.old_values, null, 2) ?? '—' }}</pre>
            </section>
            <section class="space-y-2">
              <h3 class="text-sm font-medium">{{ text('Sesudah', 'After') }}</h3>
              <pre class="max-h-64 overflow-auto rounded-lg border bg-muted/30 p-3 text-xs">{{ JSON.stringify(selectedLog.new_values, null, 2) ?? '—' }}</pre>
            </section>
          </div>
        </div>
        <DialogFooter><Button variant="outline" @click="handleDetailDialogOpenChange(false)">{{ text('Tutup', 'Close') }}</Button></DialogFooter>
      </DialogContent>
    </Dialog>
  </div>
</template>
