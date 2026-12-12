export type GuestInvitationStatus = 'invited' | 'checked_in' | 'completed' | 'cancelled'
export type GuestInvitationDisplayStatus = GuestInvitationStatus | 'expired'

function getJakartaDateKey(value: Date | string) {
  const date = value instanceof Date ? value : new Date(value)
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Jakarta',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(date)
  const getPart = (type: 'year' | 'month' | 'day') => (
    parts.find(part => part.type === type)?.value ?? ''
  )

  return `${getPart('year')}-${getPart('month')}-${getPart('day')}`
}

export function isVisitDateTodayOrFuture(visitDate: string, now = new Date()) {
  return getJakartaDateKey(visitDate) >= getJakartaDateKey(now)
}

export function getEffectiveGuestInvitationStatus(
  status: GuestInvitationStatus,
  visitDate: string,
  now = new Date(),
): GuestInvitationDisplayStatus {
  if (status === 'invited' && !isVisitDateTodayOrFuture(visitDate, now)) {
    return 'expired'
  }

  return status
}
