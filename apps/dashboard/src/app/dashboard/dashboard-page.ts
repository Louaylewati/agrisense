import { DecimalPipe } from '@angular/common';
import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { FormBuilder, ReactiveFormsModule } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { ChartConfiguration, ChartData } from 'chart.js';
import { BaseChartDirective, provideCharts, withDefaultRegisterables } from 'ng2-charts';
import { finalize } from 'rxjs';
import { ApiService, Crop, Region, STATUS_LABELS, Stats, SubmissionStatus } from '../api.service';
import { authErrorMessage } from '../auth.service';
import { StatusBadge } from '../shared/status-badge';

const FOREST = '#173f32';
const LEAF = '#347556';
const LIME = '#c2d8a5';

function isoDaysAgo(days: number): string {
  const date = new Date();
  date.setDate(date.getDate() - days);
  return date.toISOString().slice(0, 10);
}

@Component({
  selector: 'app-dashboard-page',
  standalone: true,
  imports: [DecimalPipe, ReactiveFormsModule, RouterLink, BaseChartDirective, StatusBadge],
  templateUrl: './dashboard-page.html',
  providers: [provideCharts(withDefaultRegisterables())],
})
export class DashboardPage implements OnInit {
  private readonly api = inject(ApiService);
  protected readonly stats = signal<Stats | null>(null);
  protected readonly crops = signal<Crop[]>([]);
  protected readonly regions = signal<Region[]>([]);
  protected readonly error = signal<string | null>(null);
  protected readonly isLoading = signal(true);
  protected readonly isExporting = signal(false);
  protected readonly statuses = (Object.keys(STATUS_LABELS) as SubmissionStatus[]).map((value) => ({ value }));
  protected readonly filters = inject(FormBuilder).nonNullable.group({
    submitted_after: isoDaysAgo(29),
    submitted_before: isoDaysAgo(0),
    crop: null as number | null,
    region: null as number | null,
  });

  protected readonly lineOptions: ChartConfiguration<'line'>['options'] = {
    responsive: true,
    maintainAspectRatio: false,
    plugins: { legend: { display: false } },
    scales: { y: { beginAtZero: true, ticks: { precision: 0 } }, x: { grid: { display: false } } },
  };

  protected readonly barOptions: ChartConfiguration<'bar'>['options'] = {
    responsive: true,
    maintainAspectRatio: false,
    indexAxis: 'y',
    plugins: { legend: { display: false } },
    scales: { x: { beginAtZero: true, ticks: { precision: 0 } }, y: { grid: { display: false } } },
  };

  protected readonly trendChart = computed<ChartData<'line'>>(() => {
    const trend = this.stats()?.trend ?? [];
    return {
      labels: trend.map((point) => point.date.slice(5)),
      datasets: [
        {
          data: trend.map((point) => point.count),
          label: 'Submissions',
          borderColor: LEAF,
          backgroundColor: 'rgb(52 117 86 / 12%)',
          pointBackgroundColor: FOREST,
          pointRadius: 2,
          fill: true,
          tension: 0.3,
        },
      ],
    };
  });

  protected readonly labelChart = computed<ChartData<'bar'>>(() => {
    const labels = this.stats()?.by_label ?? [];
    return {
      labels: labels.map((item) => item.label),
      datasets: [{ data: labels.map((item) => item.count), label: 'Diagnoses', backgroundColor: LEAF, borderRadius: 4 }],
    };
  });

  protected readonly cropChart = computed<ChartData<'bar'>>(() => {
    const crops = this.stats()?.by_crop ?? [];
    return {
      labels: crops.map((item) => item.name),
      datasets: [{ data: crops.map((item) => item.count), label: 'Submissions', backgroundColor: LIME, borderColor: LEAF, borderWidth: 1, borderRadius: 4 }],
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
      .stats(this.filters.getRawValue())
      .pipe(finalize(() => this.isLoading.set(false)))
      .subscribe({
        next: (stats) => this.stats.set(stats),
        error: (error: unknown) => this.error.set(authErrorMessage(error)),
      });
  }

  protected exportTrainingSet(): void {
    this.isExporting.set(true);
    this.api
      .trainingSet()
      .pipe(finalize(() => this.isExporting.set(false)))
      .subscribe({
        next: (csv) => {
          const url = URL.createObjectURL(csv);
          const link = document.createElement('a');
          link.href = url;
          link.download = 'agrisense-training-set.csv';
          link.click();
          URL.revokeObjectURL(url);
        },
        error: (error: unknown) => this.error.set(authErrorMessage(error)),
      });
  }
}
