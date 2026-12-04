const KARACHI_TZ = 'Asia/Karachi';

/**
 * Converts a Date or date-like value into a YYYY-MM-DD key in Asia/Karachi.
 * Plain YYYY-MM-DD strings are returned unchanged to avoid UTC shift.
 */
export const toKarachiDateKey = (input = new Date()) => {
  if (typeof input === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(input.trim())) {
    return input.trim();
  }
  const date = input instanceof Date ? input : new Date(input);
  if (Number.isNaN(date.getTime())) return '';
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: KARACHI_TZ,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(date);
};

/** Returns today's YYYY-MM-DD key in Asia/Karachi. */
export const getKarachiTodayKey = () => toKarachiDateKey(new Date());

/** Adds (or subtracts) calendar days to a YYYY-MM-DD key safely in UTC noon. */
export const addDaysToDateKey = (dateKey, days) => {
  const [y, m, d] = dateKey.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d + days, 12, 0, 0));
  return dt.toISOString().slice(0, 10);
};

/** Returns 0 for Monday .. 6 for Sunday for a YYYY-MM-DD key. */
export const getKarachiDayIndex = (dateKey = getKarachiTodayKey()) => {
  const [y, m, d] = dateKey.split('-').map(Number);
  const day = new Date(Date.UTC(y, m - 1, d, 12, 0, 0)).getUTCDay();
  return day === 0 ? 6 : day - 1;
};

/** Returns the Monday YYYY-MM-DD key for the week containing dateKey. */
export const getKarachiWeekStartKey = (dateKey = getKarachiTodayKey()) => {
  return addDaysToDateKey(dateKey, -getKarachiDayIndex(dateKey));
};

/** Formats a YYYY-MM-DD key or timestamp in Asia/Karachi without day shift. */
export const formatKarachiDateLabel = (
  input,
  options = { weekday: 'short', month: 'short', day: 'numeric' }
) => {
  if (!input) return '';
  const date =
    typeof input === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(input.trim())
      ? new Date(`${input.trim()}T12:00:00+05:00`)
      : new Date(input);
  if (Number.isNaN(date.getTime())) return '';
  return new Intl.DateTimeFormat('en-US', {
    timeZone: KARACHI_TZ,
    ...options,
  }).format(date);
};
