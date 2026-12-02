export type AppLanguage = 'id' | 'en'

const languageStorageKey = 'entriva-language'

export function useAppLanguage() {
  const language = useState<AppLanguage>('app-language', () => 'id')
  const clientSyncInitialized = useState('app-language-client-sync', () => false)

  if (import.meta.client && !clientSyncInitialized.value) {
    clientSyncInitialized.value = true
    watch(language, (value) => {
      localStorage.setItem(languageStorageKey, value)
    })
    onMounted(() => {
      const savedLanguage = localStorage.getItem(languageStorageKey)
      if (savedLanguage === 'id' || savedLanguage === 'en') language.value = savedLanguage
    })
  }

  function setLanguage(value: AppLanguage) {
    language.value = value
  }

  function text(indonesian: string, english: string) {
    return language.value === 'id' ? indonesian : english
  }

  return { language, setLanguage, text }
}
