/**
 * Data-viz colours. The three categorical slots pass the colour-blind and normal-vision
 * separation checks for every pair on a white surface (validated for the map, where any two
 * markers can sit side by side), so more labels than that fold into "Other". Slot 3 is under
 * 3:1 contrast on white, so every chart using these also shows a legend with counts and a table.
 */
export const CATEGORICAL = ['#2a78d6', '#eb6834', '#1baf7a'] as const;
export const OTHER = '#8a8f8b';
export const PENDING = '#b9bfbb';

/** One-hue sequential ramp (light to dark) for magnitudes such as confusion-matrix cells. */
export const SEQUENTIAL = ['#cde2fb', '#9ec5f4', '#6da7ec', '#3987e5', '#256abf', '#184f95'] as const;
/** Index in SEQUENTIAL from which cell text must switch to white. */
export const SEQUENTIAL_DARK_FROM = 3;

/**
 * Colour per label, keyed by the label's position in the stable disease list, so filtering
 * never repaints a label that stays on screen.
 */
export function labelColors(labels: readonly string[]): Map<string, string> {
  return new Map(labels.map((label, index) => [label, CATEGORICAL[index] ?? OTHER]));
}
