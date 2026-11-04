import { DecimalPipe } from '@angular/common';
import {
  Component,
  DestroyRef,
  ElementRef,
  OnInit,
  afterNextRender,
  computed,
  inject,
  signal,
  viewChild,
} from '@angular/core';
import { FormBuilder, ReactiveFormsModule } from '@angular/forms';
import { Router } from '@angular/router';
import * as L from 'leaflet';
import { finalize } from 'rxjs';
import {
  ApiService,
  Crop,
  Disease,
  MapData,
  MapPoint,
  Region,
  STATUS_LABELS,
  SubmissionStatus,
} from '../api.service';
import { authErrorMessage } from '../auth.service';
import { isoDaysAgo } from '../shared/dates';
import { OTHER, PENDING, labelColors } from '../shared/palette';
import { LOCALE, translate, translateName } from '../i18n/i18n';
import { NamePipe, TranslatePipe } from '../i18n/translate.pipe';

// Group keys; the legend and table show them translated.
const NOT_DIAGNOSED = '__not_diagnosed__';
const OTHER_LABEL = '__other__';
// Centred on Tunisia until there are points to fit the view to.
const DEFAULT_VIEW: L.LatLngTuple = [34.5, 9.5];

interface LegendItem {
  /** Group key: a disease name, OTHER_LABEL or NOT_DIAGNOSED. */
  label: string;
  /** What the reader sees, in the current language. */
  name: string;
  color: string;
  hollow: boolean;
  count: number;
}

@Component({
  selector: 'app-map-page',
  standalone: true,
  imports: [DecimalPipe, ReactiveFormsModule, TranslatePipe, NamePipe],
  templateUrl: './map-page.html',
})
export class MapPage implements OnInit {
  private readonly api = inject(ApiService);
  private readonly router = inject(Router);
  private readonly mapElement = viewChild.required<ElementRef<HTMLElement>>('map');
  private map: L.Map | null = null;
  private markers = L.layerGroup();

  protected readonly data = signal<MapData | null>(null);
  protected readonly crops = signal<Crop[]>([]);
  protected readonly regions = signal<Region[]>([]);
  protected readonly diseases = signal<Disease[]>([]);
  protected readonly error = signal<string | null>(null);
  protected readonly isLoading = signal(true);
  protected readonly statuses = Object.entries(STATUS_LABELS) as [SubmissionStatus, string][];
  protected readonly filters = inject(FormBuilder).nonNullable.group({
    submitted_after: isoDaysAgo(89),
    submitted_before: isoDaysAgo(0),
    crop: null as number | null,
    region: null as number | null,
    status: '' as SubmissionStatus | '',
  });

  /** Colours follow the disease list order, not what happens to be on screen. */
  private readonly colors = computed(() => labelColors(this.diseases().map((d) => d.name)));

  protected readonly legend = computed<LegendItem[]>(() => {
    const counts = new Map<string, number>();
    for (const point of this.data()?.points ?? []) {
      const group = this.groupOf(point);
      counts.set(group, (counts.get(group) ?? 0) + 1);
    }
    const items: LegendItem[] = [...this.colors()]
      .filter(([, color]) => color !== OTHER)
      .map(([label, color]) => ({
        label,
        name: translateName(label),
        color,
        hollow: false,
        count: counts.get(label) ?? 0,
      }));
    if (counts.has(OTHER_LABEL)) {
      items.push({
        label: OTHER_LABEL,
        name: translate('map.other'),
        color: OTHER,
        hollow: false,
        count: counts.get(OTHER_LABEL)!,
      });
    }
    items.push({
      label: NOT_DIAGNOSED,
      name: translate('map.notDiagnosed'),
      color: PENDING,
      hollow: true,
      count: counts.get(NOT_DIAGNOSED) ?? 0,
    });
    return items;
  });

  /** The table view: located cases per region and label, busiest region first. */
  protected readonly regionTable = computed(() => {
    const legend = this.legend();
    const groups = legend.map((item) => item.label);
    const rows = new Map<string, Map<string, number>>();
    for (const point of this.data()?.points ?? []) {
      const region = point.region_name ?? translate('map.noRegion');
      const row = rows.get(region) ?? new Map<string, number>();
      const group = this.groupOf(point);
      row.set(group, (row.get(group) ?? 0) + 1);
      rows.set(region, row);
    }
    return {
      headers: legend.map((item) => item.name),
      rows: [...rows]
        .map(([region, row]) => ({
          region,
          counts: groups.map((group) => row.get(group) ?? 0),
          total: [...row.values()].reduce((sum, count) => sum + count, 0),
        }))
        .sort((a, b) => b.total - a.total || a.region.localeCompare(b.region, LOCALE)),
    };
  });

  constructor() {
    afterNextRender(() => this.createMap());
    inject(DestroyRef).onDestroy(() => this.map?.remove());
  }

  ngOnInit(): void {
    this.api.crops().subscribe({ next: (crops) => this.crops.set(crops) });
    this.api.regions().subscribe({ next: (regions) => this.regions.set(regions) });
    this.api.diseases().subscribe({
      next: (diseases) => {
        this.diseases.set(diseases);
        this.drawPoints();
      },
    });
    this.load();
  }

  protected load(): void {
    this.isLoading.set(true);
    this.error.set(null);
    this.api
      .mapPoints(this.filters.getRawValue())
      .pipe(finalize(() => this.isLoading.set(false)))
      .subscribe({
        next: (data) => {
          this.data.set(data);
          this.drawPoints(true);
        },
        error: (error: unknown) => this.error.set(authErrorMessage(error)),
      });
  }

  private groupOf(point: MapPoint): string {
    if (point.label === null) {
      return NOT_DIAGNOSED;
    }
    const color = this.colors().get(point.label);
    return color && color !== OTHER ? point.label : OTHER_LABEL;
  }

  private createMap(): void {
    this.map = L.map(this.mapElement().nativeElement, { scrollWheelZoom: false }).setView(DEFAULT_VIEW, 6);
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
      maxZoom: 18,
      attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors',
    }).addTo(this.map);
    this.markers.addTo(this.map);
    this.drawPoints(true);
  }

  private drawPoints(fit = false): void {
    if (!this.map) {
      return;
    }
    this.markers.clearLayers();
    const points = this.data()?.points ?? [];
    for (const point of points) {
      const group = this.groupOf(point);
      const pending = group === NOT_DIAGNOSED;
      const color = pending ? PENDING : (this.colors().get(group) ?? OTHER);
      L.circleMarker([point.latitude, point.longitude], {
        radius: 7,
        // A white ring keeps overlapping markers apart; pending ones are hollow so they read
        // differently without relying on colour.
        color: pending ? color : '#ffffff',
        weight: 2,
        fillColor: pending ? '#ffffff' : color,
        fillOpacity: 1,
      })
        .bindTooltip(this.tooltip(point, group), { direction: 'top', offset: [0, -6] })
        .on('click', () => this.router.navigate(['/submissions', point.id]))
        .addTo(this.markers);
    }
    if (fit && points.length) {
      this.map.fitBounds(L.latLngBounds(points.map((p) => [p.latitude, p.longitude])), {
        padding: [32, 32],
        maxZoom: 12,
      });
    }
  }

  private tooltip(point: MapPoint, group: string): HTMLElement {
    // Built with textContent: labels and names come from users.
    const box = document.createElement('div');
    box.className = 'map-tooltip';
    const title = document.createElement('strong');
    title.textContent = translateName(point.label) || translate('map.notDiagnosed');
    const detail = document.createElement('span');
    const confidence =
      point.confidence === null ? '' : ` · ${translate('map.confidence', { value: Math.round(point.confidence * 100) })}`;
    detail.textContent = `${point.verified ? translate('map.verified') : point.label ? translate('map.modelPrediction') : STATUS_LABELS[point.status]}${confidence}`;
    const where = document.createElement('span');
    where.textContent = `${translateName(point.crop_name)} · ${point.region_name ?? translate('map.noRegion')} · ${new Date(point.submitted_at).toLocaleDateString(LOCALE)}`;
    const hint = document.createElement('small');
    hint.textContent = translate('map.openHint', { id: point.id });
    box.append(title, detail, where, hint);
    return box;
  }
}
