/** `YYYY-MM-DD` for the day `days` before today, for date filter defaults. */
export function isoDaysAgo(days: number): string {
  const date = new Date();
  date.setDate(date.getDate() - days);
  return date.toISOString().slice(0, 10);
}
