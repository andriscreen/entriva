<script setup lang="ts">
import { Globe2 } from 'lucide-vue-next'

const { language, setLanguage } = useAppLanguage()
</script>

<template>
  <div
    class="inline-flex h-9 items-center gap-0.5 rounded-xl border border-slate-200 bg-white p-1 shadow-sm dark:border-white/10 dark:bg-white/[0.04]"
    role="group"
    :aria-label="language === 'id' ? 'Pilih bahasa' : 'Choose language'"
  >
    <Globe2 class="ml-1 size-3.5 text-slate-500" aria-hidden="true" />
    <button
      type="button"
      class="h-7 min-w-8 rounded-lg px-1.5 text-[11px] font-semibold transition-colors"
      :class="language === 'id' ? 'bg-[#FACC15] text-[#171717]' : 'text-slate-500 hover:bg-slate-100 dark:hover:bg-white/10'"
      :aria-pressed="language === 'id'"
      @click="setLanguage('id')"
    >
      ID
    </button>
    <button
      type="button"
      class="h-7 min-w-8 rounded-lg px-1.5 text-[11px] font-semibold transition-colors"
      :class="language === 'en' ? 'bg-[#FACC15] text-[#171717]' : 'text-slate-500 hover:bg-slate-100 dark:hover:bg-white/10'"
      :aria-pressed="language === 'en'"
      @click="setLanguage('en')"
    >
      EN
    </button>
  </div>
</template>
