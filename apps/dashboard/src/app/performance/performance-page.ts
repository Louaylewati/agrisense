import { DecimalPipe, PercentPipe } from '@angular/common';
import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { FormBuilder, ReactiveFormsModule } from '@angular/forms';
import { ChartConfiguration, ChartData } from 'chart.js';
import '../shared/chart-defaults';
import { BaseChartDirective, provideCharts, withDefaultRegisterables } from 'ng2-charts';
import { finalize } from 'rxjs';
import { ApiService, Crop, ModelPerformance, Region } from '../api.service';
import { authErrorMessage } from '../auth.service';
import { isoDaysAgo } from '../shared/dates';
import { SEQUENTIAL, SEQUENTIAL_DARK_FROM } from '../shared/palette';
import { LOCALE, translate, translateName } from '../i18n/i18n';
import { NamePipe, TranslatePipe } from '../i18n/translate.pipe';

const LEAF = '#347556';

// The API's confidence bands (core/views.py CONFIDENCE_BANDS), labelled in the current language.
const BAND_KEYS = {
  'Below 60%': 'perf.bandLow',
  '60–80%': 'perf.bandMid',
  '80% and above': 'perf.bandHigh',
} as const;
const FOREST = '#173f32';

interface MatrixCell {
  count: number;
  share: number;
  background: string;
  dark: boolean;
  title: string;
}

/**
 * Tooltip text with the number of reviews behind each point ("Agreement 75% · 8 reviewed"),
 * so a 100% from a single case is not over-read.
 */
function agreementLabel(reviewed: (index: number) => number) {
  return (item: { parsed: { y: number | null }; dataIndex: number }) => {
    const value = item.parsed.y;
    const count = reviewed(item.dataIndex);
    return value === null
      ? translate('perf.tooltipNone')
      : translate('perf.tooltip', { value: Math.round(value * 100), count });
  };
}

const PERCENT = new Intl.NumberFormat(LOCALE, { style: 'percent', maximumFractionDigits: 0 });

const PERCENT_SCALES = {
  // Formatted here: Chart.js's own `format` adds fraction digits for 0.25 steps and clashes with
  // maximumFractionDigits (RangeError).
  y: { min: 0, max: 1, ticks: { stepSize: 0.25, callback: (value: string | number) => PERCENT.format(Number(value)) } },
  x: { grid: { display: false } },
};

@Component({
  selector: 'app-performance-page',
  standalone: true,
  imports: [DecimalPipe, PercentPipe, ReactiveFormsModule, BaseChartDirective, TranslatePipe, NamePipe],
  templateUrl: './performance-page.html',
  providers: [provideCharts(withDefaultRegisterables())],
})
export class PerformancePage implements OnInit {
  private readonly api = inject(ApiService);
  protected readonly data = signal<ModelPerformance | null>(null);
  protected readonly crops = signal<Crop[]>([]);
  protected readonly regions = signal<Region[]>([]);
  protected readonly error = signal<string | null>(null);
  protected readonly isLoading = signal(true);
  protected readonly filters = inject(FormBuilder).nonNullable.group({
    submitted_after: isoDaysAgo(364),
    submitted_before: isoDaysAgo(0),
    crop: null as number | null,
    region: null as number | null,
  });

  /** Each cell is shaded by its share of the row: the diagonal is the recall for that label. */
  protected readonly matrix = computed(() => {
    const data = this.data();
    if (!data) {
      return [];
    }
    return data.matrix.map((row, verified) => {
      const total = row.reduce((sum, count) => sum + count, 0);
      return {
        label: data.classes[verified],
        total,
        cells: row.map<MatrixCell>((count, predicted) => {
          const share = total ? count / total : 0;
          const step = count ? Math.min(SEQUENTIAL.length - 1, Math.floor(share * SEQUENTIAL.length)) : -1;
          return {
            count,
            share,
            background: step < 0 ? 'transparent' : SEQUENTIAL[step],
            dark: step >= SEQUENTIAL_DARK_FROM,
            title: translate('perf.cellTitle', {
              count,
              total,
              verified: translateName(data.classes[verified]),
              predicted: translateName(data.classes[predicted]),
            }),
          };
        }),
      };
    });
  });

  protected readonly lineOptions: ChartConfiguration<'line'>['options'] = {
    responsive: true,
    maintainAspectRatio: false,
    plugins: {
      legend: { display: false },
      tooltip: { callbacks: { label: agreementLabel((index) => this.data()?.weekly[index]?.reviewed ?? 0) } },
    },
    scales: PERCENT_SCALES,
  };

  protected readonly barOptions: ChartConfiguration<'bar'>['options'] = {
    responsive: true,
    maintainAspectRatio: false,
    plugins: {
      legend: { display: false },
      tooltip: { callbacks: { label: agreementLabel((index) => this.data()?.by_confidence[index]?.reviewed ?? 0) } },
    },
    scales: PERCENT_SCALES,
  };

  protected readonly weeklyChart = computed<ChartData<'line'>>(() => {
    const weekly = this.data()?.weekly ?? [];
    return {
      labels: weekly.map((week) => translate('perf.weekOf', { date: week.week_start.slice(5) })),
      datasets: [
        {
          data: weekly.map((week) => week.agreement),
          label: translate('perf.agreement'),
          borderColor: LEAF,
          borderWidth: 2,
          pointBackgroundColor: FOREST,
          pointRadius: 4,
          pointHitRadius: 12,
        },
      ],
    };
  });

  protected readonly confidenceChart = computed<ChartData<'bar'>>(() => {
    const bands = this.data()?.by_confidence ?? [];
    return {
      labels: bands.map((band) =>
        band.band in BAND_KEYS ? translate(BAND_KEYS[band.band as keyof typeof BAND_KEYS]) : band.band,
      ),
      datasets: [
        { data: bands.map((band) => band.agreement), label: translate('perf.agreement'), backgroundColor: LEAF, borderRadius: 4, maxBarThickness: 56 },
      ],
    };
  });

  ngOnInit(): void {
    this.api.crops().subscribe({ next: (crops) => this.crops.set(crops) });
    this.api.regions().subscribe({ next: (regions) => this.regions.set(regions) });
    this.load();
  }

  protected load(): void {
    this.isLoading.set(true);
    this.error.set(null);
    this.api
      .modelPerformance(this.filters.getRawValue())
      .pipe(finalize(() => this.isLoading.set(false)))
      .subscribe({
        next: (data) => this.data.set(data),
        error: (error: unknown) => this.error.set(authErrorMessage(error)),
      });
  }
}
