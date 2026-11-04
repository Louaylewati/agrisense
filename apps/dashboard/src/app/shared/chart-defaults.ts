import { Chart, registerables } from 'chart.js';
import { DIR, LOCALE } from '../i18n/i18n';

// Imported by the pages that draw charts, so Chart.js stays out of the initial bundle.
// Registering here (ng2-charts registers the same set again, harmlessly) creates the plugin
// defaults that are set below.
Chart.register(...registerables);
Chart.defaults.font.family = getComputedStyle(document.documentElement).getPropertyValue('--font-sans').trim() || undefined;
Chart.defaults.locale = LOCALE;
Chart.defaults.plugins.tooltip.rtl = DIR === 'rtl';
Chart.defaults.plugins.tooltip.textDirection = DIR;
