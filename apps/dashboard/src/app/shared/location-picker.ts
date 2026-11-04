import {
  Component,
  DestroyRef,
  ElementRef,
  afterNextRender,
  effect,
  inject,
  model,
  untracked,
  viewChild,
} from '@angular/core';
import * as L from 'leaflet';
import { translate } from '../i18n/i18n';
import { TranslatePipe } from '../i18n/translate.pipe';

export interface GeoPoint {
  latitude: number;
  longitude: number;
}

// Centred on Tunisia until a point is chosen.
const DEFAULT_VIEW: L.LatLngTuple = [34.5, 9.5];
const DEFAULT_ZOOM = 6;
const FIELD_ZOOM = 15;

// A CSS pin: Leaflet's default marker images do not survive the Angular build.
const PIN = L.divIcon({
  className: 'location-pin',
  html: '<span></span>',
  iconSize: [28, 28],
  iconAnchor: [14, 28],
});

/** Map where the farmer clicks or drags a pin to mark the field. Two-way binds `location`. */
@Component({
  selector: 'app-location-picker',
  standalone: true,
  imports: [TranslatePipe],
  template: `<div class="location-picker" #map role="application" [attr.aria-label]="'request.mapLabel' | t"></div>`,
})
export class LocationPicker {
  readonly location = model<GeoPoint | null>(null);

  private readonly mapElement = viewChild.required<ElementRef<HTMLElement>>('map');
  private map: L.Map | null = null;
  private marker: L.Marker | null = null;
  /** Set while the change comes from the map itself, which must not move the view. */
  private choosingOnMap = false;

  constructor() {
    afterNextRender(() => this.createMap());
    inject(DestroyRef).onDestroy(() => this.map?.remove());
    // Follow changes made outside the map, such as "Use my location" or "Remove".
    effect(() => {
      const point = this.location();
      untracked(() => {
        this.showPoint(point, !this.choosingOnMap);
        this.choosingOnMap = false;
      });
    });
  }

  private createMap(): void {
    this.map = L.map(this.mapElement().nativeElement, { scrollWheelZoom: false }).setView(DEFAULT_VIEW, DEFAULT_ZOOM);
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
      maxZoom: 19,
      attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors',
    }).addTo(this.map);
    this.map.on('click', (event: L.LeafletMouseEvent) => this.choose(event.latlng));
    this.showPoint(this.location(), true);
  }

  private choose(latlng: L.LatLng): void {
    const wrapped = latlng.wrap();
    this.choosingOnMap = true;
    // The API stores 6 decimal places (about 10 cm), so round here to match what is saved.
    this.location.set({
      latitude: Number(wrapped.lat.toFixed(6)),
      longitude: Number(wrapped.lng.toFixed(6)),
    });
  }

  /** Places the pin; for outside changes (GPS), also brings it into view at field zoom. */
  private showPoint(point: GeoPoint | null, recentre: boolean): void {
    if (!this.map) {
      return;
    }
    if (!point) {
      this.marker?.remove();
      this.marker = null;
      return;
    }
    const position: L.LatLngTuple = [point.latitude, point.longitude];
    if (this.marker) {
      this.marker.setLatLng(position);
    } else {
      this.marker = L.marker(position, { icon: PIN, draggable: true, keyboard: true, title: translate('request.pinTitle') })
        .on('dragend', () => this.choose(this.marker!.getLatLng()))
        .addTo(this.map);
    }
    if (recentre) {
      this.map.setView(position, Math.max(this.map.getZoom(), FIELD_ZOOM));
    }
  }
}
