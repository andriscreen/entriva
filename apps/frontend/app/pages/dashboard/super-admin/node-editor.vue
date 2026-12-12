<script setup lang="ts">
import { MapPin, Plus, RefreshCw, Save } from 'lucide-vue-next'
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
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'

definePageMeta({ layout: 'dashboard' })
const supabase = useSupabaseClient()
const { text } = useAppLanguage()
const { showSuccess } = useSuccessModal()

type NodeType = 'gate' | 'holding_yard' | 'dock' | 'mess' | 'meeting_room'
type MapNode = {
  id: string
  name: string
  plant_location: string
  node_type: NodeType
  x_coord: number
  y_coord: number
  is_active: boolean | null
}

const nodeTypes: Array<{ value: NodeType, id: string, en: string }> = [
  { value: 'gate', id: 'Gerbang', en: 'Gate' },
  { value: 'holding_yard', id: 'Holding yard', en: 'Holding yard' },
  { value: 'dock', id: 'Dock loading', en: 'Loading dock' },
  { value: 'mess', id: 'Area mess', en: 'Mess area' },
  { value: 'meeting_room', id: 'Ruang rapat', en: 'Meeting room' },
]

const nodes = ref<MapNode[]>([])
const selectedNode = ref<MapNode | null>(null)
const isLoading = ref(true)
const auditReady = ref(false)
const pageError = ref('')
const dialogError = ref('')
const selectedPlant = ref('all')
const selectedType = ref('all')
const isCreateDialogOpen = ref(false)
const isDetailDialogOpen = ref(false)
const isSavingNode = ref(false)
const isSavingPosition = ref(false)
const nodeNameDraft = ref('')
const nodeXDraft = ref('500')
const nodeYDraft = ref('300')
const nodeActiveDraft = ref(true)
const createNodeForm = reactive({
  name: '',
  plantLocation: '',
  nodeType: 'gate' as NodeType,
})
const canvasRef = ref<HTMLElement | null>(null)
const suppressNodeClick = ref(false)
const dragState = ref<{
  id: string
  initialX: number
  initialY: number
  startClientX: number
  startClientY: number
  moved: boolean
} | null>(null)

const plants = computed(() => [...new Set(
  nodes.value.map(node => node.plant_location.trim()).filter(Boolean),
)].sort((first, second) => first.localeCompare(second)))
const filteredNodes = computed(() => nodes.value.filter((node) => {
  const matchesPlant = selectedPlant.value === 'all' || node.plant_location === selectedPlant.value
  const matchesType = selectedType.value === 'all' || node.node_type === selectedType.value
  return matchesPlant && matchesType
}))
const activeNodeCount = computed(() => filteredNodes.value.filter(node => node.is_active === true).length)
const inactiveNodeCount = computed(() => filteredNodes.value.length - activeNodeCount.value)

onMounted(() => {
  void loadNodes()
})

function getErrorMessage(error: unknown) {
  if (typeof error === 'object' && error !== null && 'data' in error) {
    const data = error.data
    if (typeof data === 'object' && data !== null && 'statusMessage' in data
      && typeof data.statusMessage === 'string') {
      return data.statusMessage
    }
  }
  if (error instanceof Error) return error.message
  return text('Terjadi kesalahan yang tidak diketahui.', 'An unknown error occurred.')
}

function nodeTypeLabel(type: NodeType) {
  const nodeType = nodeTypes.find(item => item.value === type)
  return nodeType ? text(nodeType.id, nodeType.en) : type
}

async function loadNodes() {
  isLoading.value = true
  pageError.value = ''
  auditReady.value = false
  try {
    const [nodesResult, auditResult] = await Promise.all([
      supabase
        .from('map_nodes')
        .select('id, name, plant_location, node_type, x_coord, y_coord, is_active')
        .order('plant_location', { ascending: true })
        .order('name', { ascending: true }),
      supabase.from('audit_logs').select('id').limit(1),
    ])
    if (nodesResult.error) throw nodesResult.error
    if (auditResult.error) {
      throw new Error(text(
        'Audit trail belum siap. Terapkan migrasi 00018 sebelum mengelola node.',
        'Audit trail is not ready. Apply migration 00018 before managing nodes.',
      ))
    }
    nodes.value = nodesResult.data ?? []
    auditReady.value = true
    if (selectedPlant.value !== 'all' && !nodes.value.some(node => node.plant_location === selectedPlant.value)) {
      selectedPlant.value = 'all'
    }
  } catch (error) {
    console.error('Unable to load Digital Twin map nodes', error)
    pageError.value = getErrorMessage(error)
  } finally {
    isLoading.value = false
  }
}

function openCreateDialog() {
  createNodeForm.name = ''
  createNodeForm.plantLocation = selectedPlant.value === 'all' ? '' : selectedPlant.value
  createNodeForm.nodeType = 'gate'
  dialogError.value = ''
  isCreateDialogOpen.value = true
}

function handleCreateDialogOpenChange(open: boolean) {
  if (!open && isSavingNode.value) return
  isCreateDialogOpen.value = open
  if (!open) dialogError.value = ''
}

async function createNode() {
  if (!auditReady.value) return
  const name = createNodeForm.name.trim()
  const plantLocation = createNodeForm.plantLocation.trim()
  if (!name || name.length > 120 || !plantLocation || plantLocation.length > 80) {
    dialogError.value = text('Nama node dan plant wajib diisi; batasnya 120 dan 80 karakter.', 'Node name and plant are required; maximum lengths are 120 and 80 characters.')
    return
  }
  if (nodes.value.some(node => (
    node.plant_location.toLowerCase() === plantLocation.toLowerCase()
      && node.name.toLowerCase() === name.toLowerCase()
  ))) {
    dialogError.value = text('Nama node sudah digunakan di plant tersebut.', 'A node with that name already exists at this plant.')
    return
  }

  isSavingNode.value = true
  dialogError.value = ''
  try {
    const { data, error } = await supabase
      .from('map_nodes')
      .insert({
        name,
        plant_location: plantLocation,
        node_type: createNodeForm.nodeType,
        x_coord: 500,
        y_coord: 300,
        is_active: true,
      })
      .select('id, name, plant_location, node_type, x_coord, y_coord, is_active')
      .single()
    if (error) throw error

    nodes.value = [...nodes.value, data].sort((first, second) => (
      first.plant_location.localeCompare(second.plant_location)
        || first.name.localeCompare(second.name)
    ))
    selectedPlant.value = plantLocation
    isCreateDialogOpen.value = false
    showSuccess(text(`Node ${name} berhasil ditambahkan.`, `Node ${name} was added successfully.`))
  } catch (error) {
    console.error('Unable to create map node', error)
    dialogError.value = getErrorMessage(error)
  } finally {
    isSavingNode.value = false
  }
}

function openNodeDetails(node: MapNode) {
  selectedNode.value = node
  nodeNameDraft.value = node.name
  nodeXDraft.value = String(node.x_coord)
  nodeYDraft.value = String(node.y_coord)
  nodeActiveDraft.value = node.is_active === true
  dialogError.value = ''
  isDetailDialogOpen.value = true
}

function handleDetailDialogOpenChange(open: boolean) {
  if (!open && isSavingNode.value) return
  isDetailDialogOpen.value = open
  if (!open) {
    selectedNode.value = null
    dialogError.value = ''
  }
}

async function saveNodeDetails() {
  const node = selectedNode.value
  if (!node || !auditReady.value) return
  const name = nodeNameDraft.value.trim()
  const x = Number(nodeXDraft.value)
  const y = Number(nodeYDraft.value)
  if (!name || name.length > 120) {
    dialogError.value = text('Nama node wajib diisi dan maksimal 120 karakter.', 'Node name is required and must be at most 120 characters.')
    return
  }
  if (!Number.isInteger(x) || x < 0 || x > 1000 || !Number.isInteger(y) || y < 0 || y > 600) {
    dialogError.value = text('Koordinat harus berupa bilangan bulat: X 0–1000 dan Y 0–600.', 'Coordinates must be whole numbers: X 0–1000 and Y 0–600.')
    return
  }
  if (nodes.value.some(existing => (
    existing.id !== node.id
      && existing.plant_location.toLowerCase() === node.plant_location.toLowerCase()
      && existing.name.toLowerCase() === name.toLowerCase()
  ))) {
    dialogError.value = text('Nama node sudah digunakan di plant tersebut.', 'A node with that name already exists at this plant.')
    return
  }

  isSavingNode.value = true
  dialogError.value = ''
  try {
    if (node.node_type === 'dock' && node.is_active === true && !nodeActiveDraft.value) {
      const [assignedResult, currentResult] = await Promise.all([
        supabase
          .from('logistics_queues')
          .select('id')
          .eq('assigned_dock_id', node.id)
          .in('status', ['called_to_dock', 'unloading'])
          .limit(1),
        supabase
          .from('logistics_queues')
          .select('id')
          .eq('current_node_id', node.id)
          .in('status', ['called_to_dock', 'unloading'])
          .limit(1),
      ])
      if (assignedResult.error) throw assignedResult.error
      if (currentResult.error) throw currentResult.error
      if ((assignedResult.data?.length ?? 0) > 0 || (currentResult.data?.length ?? 0) > 0) {
        dialogError.value = text(
          'Dock tidak dapat dinonaktifkan selama masih digunakan truk aktif.',
          'A dock cannot be deactivated while an active truck is assigned to it.',
        )
        return
      }
    }

    const { data, error } = await supabase
      .from('map_nodes')
      .update({
        name,
        x_coord: x,
        y_coord: y,
        is_active: nodeActiveDraft.value,
      })
      .eq('id', node.id)
      .select('id, name, plant_location, node_type, x_coord, y_coord, is_active')
      .maybeSingle()
    if (error) throw error
    if (!data) throw new Error(text('Node tidak ditemukan. Muat ulang data dan coba lagi.', 'Node not found. Refresh and try again.'))

    nodes.value = nodes.value.map(existing => existing.id === data.id ? data : existing)
    selectedNode.value = data
    showSuccess(text('Perubahan node berhasil disimpan.', 'Node changes saved successfully.'))
  } catch (error) {
    console.error('Unable to update map node', error)
    dialogError.value = getErrorMessage(error)
  } finally {
    isSavingNode.value = false
  }
}

function nodePositionStyle(node: MapNode) {
  return {
    left: `${Math.min(100, Math.max(0, node.x_coord / 10))}%`,
    top: `${Math.min(100, Math.max(0, node.y_coord / 6))}%`,
  }
}

function startNodeDrag(event: PointerEvent, node: MapNode) {
  if (!auditReady.value || isSavingPosition.value || node.is_active !== true) return
  if (!(event.currentTarget instanceof HTMLElement)) return

  event.preventDefault()
  suppressNodeClick.value = false
  event.currentTarget.setPointerCapture(event.pointerId)
  dragState.value = {
    id: node.id,
    initialX: node.x_coord,
    initialY: node.y_coord,
    startClientX: event.clientX,
    startClientY: event.clientY,
    moved: false,
  }
}

function moveNode(event: PointerEvent) {
  const drag = dragState.value
  const canvas = canvasRef.value
  if (!drag || !canvas) return

  const rect = canvas.getBoundingClientRect()
  if (rect.width <= 0 || rect.height <= 0) return
  const x = Math.round(Math.min(1000, Math.max(0, ((event.clientX - rect.left) / rect.width) * 1000)))
  const y = Math.round(Math.min(600, Math.max(0, ((event.clientY - rect.top) / rect.height) * 600)))
  const moved = drag.moved
    || Math.abs(event.clientX - drag.startClientX) > 2
    || Math.abs(event.clientY - drag.startClientY) > 2
  dragState.value = { ...drag, moved }
  if (!moved) return

  nodes.value = nodes.value.map(node => node.id === drag.id ? { ...node, x_coord: x, y_coord: y } : node)
}

async function finishNodeDrag() {
  const drag = dragState.value
  dragState.value = null
  suppressNodeClick.value = Boolean(drag?.moved)
  if (!drag?.moved) return

  const node = nodes.value.find(existing => existing.id === drag.id)
  if (!node || (node.x_coord === drag.initialX && node.y_coord === drag.initialY)) return

  isSavingPosition.value = true
  pageError.value = ''
  try {
    const { data, error } = await supabase
      .from('map_nodes')
      .update({ x_coord: node.x_coord, y_coord: node.y_coord })
      .eq('id', node.id)
      .select('id')
      .maybeSingle()
    if (error) throw error
    if (!data) throw new Error(text('Node tidak ditemukan saat menyimpan posisi.', 'Node was not found while saving its position.'))
  } catch (error) {
    console.error('Unable to save map node position', error)
    nodes.value = nodes.value.map(existing => existing.id === drag.id
      ? { ...existing, x_coord: drag.initialX, y_coord: drag.initialY }
      : existing)
    pageError.value = getErrorMessage(error)
  } finally {
    isSavingPosition.value = false
  }
}

function handleNodeClick(node: MapNode) {
  if (suppressNodeClick.value) {
    suppressNodeClick.value = false
    return
  }
  openNodeDetails(node)
}
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-4">
      <div>
        <p class="text-sm text-muted-foreground">{{ text('Administrasi sistem', 'System administration') }}</p>
        <h1 class="text-3xl font-semibold tracking-tight">{{ text('Editor node Digital Twin', 'Digital Twin node editor') }}</h1>
      </div>
      <div class="flex gap-2">
        <Button variant="outline" :disabled="isLoading || isSavingNode || isSavingPosition" @click="loadNodes">
          <RefreshCw class="size-4" :class="isLoading ? 'animate-spin' : ''" />{{ text('Muat ulang', 'Refresh') }}
        </Button>
        <Button :disabled="!auditReady" @click="openCreateDialog"><Plus class="size-4" />{{ text('Tambah node', 'Add node') }}</Button>
      </div>
    </div>

    <p v-if="pageError" role="alert" class="rounded-xl border border-red-500/20 bg-red-500/10 px-4 py-3 text-sm text-red-700 dark:text-red-300">{{ pageError }}</p>

    <Card>
      <CardHeader>
        <CardTitle>{{ text('Peta koordinat', 'Coordinate map') }}</CardTitle>
        <CardDescription>{{ text('Seret node aktif untuk mengubah posisinya. Koordinat X berkisar 0–1000 dan Y 0–600; perubahan disimpan saat dilepas.', 'Drag active nodes to change their positions. X ranges from 0–1000 and Y from 0–600; changes save on release.') }}</CardDescription>
      </CardHeader>
      <CardContent class="space-y-4">
        <div class="grid gap-3 sm:grid-cols-2">
          <Select v-model="selectedPlant">
            <SelectTrigger><SelectValue :placeholder="text('Semua plant', 'All plants')" /></SelectTrigger>
            <SelectContent>
              <SelectItem value="all">{{ text('Semua plant', 'All plants') }}</SelectItem>
              <SelectItem v-for="plant in plants" :key="plant" :value="plant">{{ plant }}</SelectItem>
            </SelectContent>
          </Select>
          <Select v-model="selectedType">
            <SelectTrigger><SelectValue :placeholder="text('Semua tipe node', 'All node types')" /></SelectTrigger>
            <SelectContent>
              <SelectItem value="all">{{ text('Semua tipe node', 'All node types') }}</SelectItem>
              <SelectItem v-for="type in nodeTypes" :key="type.value" :value="type.value">{{ text(type.id, type.en) }}</SelectItem>
            </SelectContent>
          </Select>
        </div>
        <div class="flex flex-wrap gap-2 text-sm text-muted-foreground">
          <Badge variant="secondary">{{ activeNodeCount }} {{ text('aktif', 'active') }}</Badge>
          <Badge variant="outline">{{ inactiveNodeCount }} {{ text('nonaktif', 'inactive') }}</Badge>
        </div>
        <div
          ref="canvasRef"
          class="relative aspect-[5/3] min-h-80 touch-none overflow-hidden rounded-xl border bg-muted/20"
          :style="{ backgroundImage: 'linear-gradient(to right, hsl(var(--border) / 0.5) 1px, transparent 1px), linear-gradient(to bottom, hsl(var(--border) / 0.5) 1px, transparent 1px)', backgroundSize: '10% 16.6667%' }"
          @pointermove="moveNode"
          @pointerup="finishNodeDrag"
          @pointercancel="finishNodeDrag"
        >
          <div v-if="isLoading" class="absolute inset-0 grid place-items-center text-sm text-muted-foreground">{{ text('Memuat node...', 'Loading nodes...') }}</div>
          <div v-else-if="filteredNodes.length === 0" class="absolute inset-0 grid place-items-center text-sm text-muted-foreground">{{ text('Tidak ada node untuk filter ini.', 'No nodes match these filters.') }}</div>
          <button
            v-for="node in filteredNodes"
            :key="node.id"
            type="button"
            class="absolute z-10 flex -translate-x-1/2 -translate-y-1/2 flex-col items-center gap-1 rounded-lg px-2 py-1 text-center text-xs focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
            :class="node.is_active ? 'cursor-grab text-foreground active:cursor-grabbing' : 'cursor-pointer text-muted-foreground opacity-60'"
            :style="nodePositionStyle(node)"
            :aria-label="`${node.name}, ${nodeTypeLabel(node.node_type)}, X ${node.x_coord}, Y ${node.y_coord}`"
            @pointerdown="startNodeDrag($event, node)"
            @click="handleNodeClick(node)"
          >
            <span class="grid size-9 place-items-center rounded-full border bg-background shadow-md">
              <MapPin class="size-4" :class="node.is_active ? 'text-primary' : 'text-muted-foreground'" />
            </span>
            <span class="max-w-32 rounded bg-background/90 px-1.5 py-0.5 font-medium shadow-sm">{{ node.name }}</span>
          </button>
        </div>
        <p class="text-xs text-muted-foreground">{{ text('Klik node untuk detail. Node nonaktif tetap terlihat, tetapi tidak dapat diseret.', 'Select a node for details. Inactive nodes remain visible but cannot be dragged.') }}</p>
      </CardContent>
    </Card>

    <Card>
      <CardHeader>
        <CardTitle>{{ text('Inventaris node', 'Node inventory') }}</CardTitle>
        <CardDescription>{{ text('Node tidak dihapus agar relasi antrean, undangan, dan kapasitas ruang tetap aman; nonaktifkan jika sudah tidak digunakan.', 'Nodes are preserved to protect queue, invitation, and room references; deactivate nodes that are no longer in use.') }}</CardDescription>
      </CardHeader>
      <CardContent>
        <div class="overflow-x-auto">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>{{ text('Nama', 'Name') }}</TableHead>
                <TableHead>Plant</TableHead>
                <TableHead>{{ text('Tipe', 'Type') }}</TableHead>
                <TableHead>X / Y</TableHead>
                <TableHead>{{ text('Status', 'Status') }}</TableHead>
                <TableHead />
              </TableRow>
            </TableHeader>
            <TableBody>
              <TableRow v-if="isLoading"><TableCell colspan="6" class="h-20 text-center text-muted-foreground">{{ text('Memuat inventaris...', 'Loading inventory...') }}</TableCell></TableRow>
              <TableRow v-else-if="filteredNodes.length === 0"><TableCell colspan="6" class="h-20 text-center text-muted-foreground">{{ text('Tidak ada node untuk filter ini.', 'No nodes match these filters.') }}</TableCell></TableRow>
              <TableRow v-for="node in filteredNodes" :key="node.id">
                <TableCell class="font-medium">{{ node.name }}</TableCell>
                <TableCell>{{ node.plant_location }}</TableCell>
                <TableCell>{{ nodeTypeLabel(node.node_type) }}</TableCell>
                <TableCell class="font-mono text-xs">{{ node.x_coord }}, {{ node.y_coord }}</TableCell>
                <TableCell><Badge :variant="node.is_active ? 'secondary' : 'outline'">{{ node.is_active ? text('Aktif', 'Active') : text('Nonaktif', 'Inactive') }}</Badge></TableCell>
                <TableCell><Button variant="outline" size="sm" @click="openNodeDetails(node)">{{ text('Detail', 'Details') }}</Button></TableCell>
              </TableRow>
            </TableBody>
          </Table>
        </div>
      </CardContent>
    </Card>

    <Dialog :open="isCreateDialogOpen" @update:open="handleCreateDialogOpenChange">
      <DialogContent class="sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>{{ text('Tambah node peta', 'Add map node') }}</DialogTitle>
          <DialogDescription>{{ text('Tipe node tidak dapat diubah setelah dibuat agar relasi operasional tetap konsisten.', 'Node type cannot be changed after creation so operational references remain consistent.') }}</DialogDescription>
        </DialogHeader>
        <form class="space-y-4" @submit.prevent="createNode">
          <div class="space-y-2">
            <Label for="new-node-name">{{ text('Nama node', 'Node name') }}</Label>
            <Input id="new-node-name" v-model="createNodeForm.name" maxlength="120" required />
          </div>
          <div class="space-y-2">
            <Label for="new-node-plant">Plant</Label>
            <Input id="new-node-plant" v-model="createNodeForm.plantLocation" maxlength="80" list="super-admin-plants" required />
            <datalist id="super-admin-plants"><option v-for="plant in plants" :key="plant" :value="plant" /></datalist>
          </div>
          <div class="space-y-2">
            <Label>{{ text('Tipe node', 'Node type') }}</Label>
            <Select v-model="createNodeForm.nodeType">
              <SelectTrigger><SelectValue /></SelectTrigger>
              <SelectContent>
                <SelectItem v-for="type in nodeTypes" :key="type.value" :value="type.value">{{ text(type.id, type.en) }}</SelectItem>
              </SelectContent>
            </Select>
          </div>
          <p v-if="dialogError && isCreateDialogOpen" role="alert" class="text-sm text-destructive">{{ dialogError }}</p>
          <DialogFooter>
            <Button type="button" variant="outline" :disabled="isSavingNode" @click="handleCreateDialogOpenChange(false)">{{ text('Batal', 'Cancel') }}</Button>
            <Button type="submit" :disabled="isSavingNode">{{ isSavingNode ? text('Menyimpan...', 'Saving...') : text('Tambah node', 'Add node') }}</Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>

    <Dialog :open="isDetailDialogOpen" @update:open="handleDetailDialogOpenChange">
      <DialogContent class="sm:max-w-lg">
        <DialogHeader>
          <DialogTitle>{{ selectedNode?.name ?? text('Detail node', 'Node details') }}</DialogTitle>
          <DialogDescription>{{ selectedNode ? `${selectedNode.plant_location} · ${nodeTypeLabel(selectedNode.node_type)}` : '' }}</DialogDescription>
        </DialogHeader>
        <form v-if="selectedNode" class="space-y-4" @submit.prevent="saveNodeDetails">
          <div class="space-y-2">
            <Label for="node-name">{{ text('Nama node', 'Node name') }}</Label>
            <Input id="node-name" v-model="nodeNameDraft" maxlength="120" required />
          </div>
          <div class="grid gap-4 sm:grid-cols-2">
            <div class="space-y-2">
              <Label for="node-coordinate-x">X (0–1000)</Label>
              <Input id="node-coordinate-x" v-model="nodeXDraft" type="number" min="0" max="1000" step="1" required />
            </div>
            <div class="space-y-2">
              <Label for="node-coordinate-y">Y (0–600)</Label>
              <Input id="node-coordinate-y" v-model="nodeYDraft" type="number" min="0" max="600" step="1" required />
            </div>
          </div>
          <label class="flex items-center gap-2 text-sm">
            <input v-model="nodeActiveDraft" type="checkbox" class="size-4 rounded border-input accent-primary" />
            {{ text('Node aktif', 'Node active') }}
          </label>
          <p class="text-xs text-muted-foreground">{{ text('Plant dan tipe dikunci karena node mungkin sudah dipakai oleh antrean, undangan, atau inventaris ruang.', 'Plant and type are locked because the node may already be referenced by queues, invitations, or room inventory.') }}</p>
          <p v-if="dialogError && isDetailDialogOpen" role="alert" class="text-sm text-destructive">{{ dialogError }}</p>
          <DialogFooter>
            <Button type="button" variant="outline" :disabled="isSavingNode" @click="handleDetailDialogOpenChange(false)">{{ text('Tutup', 'Close') }}</Button>
            <Button type="submit" :disabled="isSavingNode || !auditReady">{{ isSavingNode ? text('Menyimpan...', 'Saving...') : text('Simpan perubahan', 'Save changes') }}<Save class="size-4" /></Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  </div>
</template>
