<script setup lang="ts">
import { ArrowRight, CalendarDays, Clock3, Plus, UserRoundPlus } from 'lucide-vue-next'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'

definePageMeta({ layout: 'dashboard' })
const { text } = useAppLanguage()

const guests = [
  { name: 'Rina Kusuma', purpose: 'Project review', date: 'Today, 10:00', status: 'Approved' },
  { name: 'Fajar Nugraha', purpose: 'Vendor meeting', date: 'Today, 13:30', status: 'Awaiting approval' },
  { name: 'Maya Lestari', purpose: 'Site visit', date: 'Tomorrow, 09:00', status: 'Approved' },
]
</script>

<template>
  <div class="space-y-6">
    <div class="flex flex-wrap items-end justify-between gap-4">
      <div><p class="text-sm text-muted-foreground">{{ text('Area kerja host', 'Host workspace') }}</p><h1 class="text-3xl font-semibold tracking-tight">{{ text('Undangan tamu', 'Guest invitations') }}</h1></div>
      <Button><Plus class="size-4" /> {{ text('Buat undangan', 'Create invitation') }}</Button>
    </div>

    <section class="grid gap-4 md:grid-cols-3" :aria-label="text('Ringkasan undangan', 'Invitation summary')">
      <Card><CardHeader><CardDescription>{{ text('Undangan bulan ini', 'Invitations this month') }}</CardDescription><CardTitle class="text-3xl">36</CardTitle></CardHeader><CardContent class="pt-0"><p class="text-xs text-muted-foreground">{{ text('5 dikirim minggu ini', '5 sent this week') }}</p></CardContent></Card>
      <Card><CardHeader><CardDescription>{{ text('Tamu yang akan datang', 'Guests arriving') }}</CardDescription><CardTitle class="text-3xl">2</CardTitle></CardHeader><CardContent class="pt-0"><p class="text-xs text-muted-foreground">{{ text('Tamu berikutnya tiba pukul 10.00', 'Next arrival at 10:00') }}</p></CardContent></Card>
      <Card><CardHeader><CardDescription>{{ text('Menunggu persetujuan', 'Awaiting approval') }}</CardDescription><CardTitle class="text-3xl">1</CardTitle></CardHeader><CardContent class="pt-0"><p class="text-xs text-amber-600">{{ text('Sedang ditinjau tim fasilitas', 'Facility team is reviewing') }}</p></CardContent></Card>
    </section>

    <Card>
      <CardHeader class="flex-row items-center justify-between space-y-0">
        <div><CardTitle>{{ text('Jadwal tamu Anda', 'Your guest schedule') }}</CardTitle><CardDescription class="mt-1">{{ text('Undangan mendatang dan status akses gerbangnya.', 'Upcoming invitations and their gate access status.') }}</CardDescription></div>
        <Button variant="outline"><CalendarDays class="size-4" /> {{ text('Jadwal lengkap', 'Full schedule') }}</Button>
      </CardHeader>
      <CardContent>
        <Table>
          <TableHeader><TableRow><TableHead>{{ text('Tamu', 'Guest') }}</TableHead><TableHead>{{ text('Tujuan kunjungan', 'Visit purpose') }}</TableHead><TableHead>{{ text('Waktu kunjungan', 'Visit time') }}</TableHead><TableHead>{{ text('Status', 'Status') }}</TableHead><TableHead /></TableRow></TableHeader>
          <TableBody>
            <TableRow v-for="guest in guests" :key="guest.name">
              <TableCell class="font-medium">{{ guest.name }}</TableCell><TableCell>{{ guest.purpose }}</TableCell>
              <TableCell><span class="flex items-center gap-2"><Clock3 class="size-3.5 text-muted-foreground" />{{ text(guest.date.startsWith('Today') ? guest.date.replace('Today', 'Hari ini').replace('10:00', '10.00').replace('13:30', '13.30') : guest.date.replace('Tomorrow', 'Besok').replace('09:00', '09.00'), guest.date) }}</span></TableCell>
              <TableCell><Badge :variant="guest.status === 'Approved' ? 'secondary' : 'outline'">{{ text(guest.status === 'Approved' ? 'Disetujui' : 'Menunggu persetujuan', guest.status) }}</Badge></TableCell>
              <TableCell><Button variant="ghost" size="icon" :aria-label="text(`Lihat undangan ${guest.name}`, `View ${guest.name} invitation`)"><ArrowRight class="size-4" /></Button></TableCell>
            </TableRow>
          </TableBody>
        </Table>
      </CardContent>
    </Card>

    <Card class="border-dashed">
      <CardContent class="flex flex-wrap items-center justify-between gap-4 p-5">
        <div class="flex items-center gap-3">
          <span class="flex size-10 items-center justify-center rounded-xl bg-primary/10 text-primary"><UserRoundPlus class="size-5" /></span>
          <div><p class="font-medium">{{ text('Menunggu tamu baru?', 'Expecting a new guest?') }}</p><p class="text-sm text-muted-foreground">{{ text('Kirim undangan sebelum tamu tiba di gerbang.', 'Send an invitation before they arrive at the gate.') }}</p></div>
        </div>
        <Button variant="outline"><Plus class="size-4" /> {{ text('Undangan baru', 'New invitation') }}</Button>
      </CardContent>
    </Card>
  </div>
</template>
