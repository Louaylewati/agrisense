import { DecimalPipe } from '@angular/common';
import { Component, DestroyRef, OnInit, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { FormBuilder, ReactiveFormsModule, Validators } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { finalize } from 'rxjs';
import { ApiService, Crop, Region, Submission } from '../api.service';
import { authErrorMessage } from '../auth.service';
import { DiagnosisSummary } from '../shared/diagnosis-summary';
import { GeoPoint, LocationPicker } from '../shared/location-picker';
import { StatusBadge } from '../shared/status-badge';
import { NamePipe, TranslatePipe } from '../i18n/translate.pipe';
import { translate } from '../i18n/i18n';

const ALLOWED_TYPES = ['image/jpeg', 'image/png', 'image/webp'];
const MAX_BYTES = 5 * 1024 * 1024;

@Component({
  selector: 'app-request-page',
  standalone: true,
  imports: [ReactiveFormsModule, RouterLink, DecimalPipe, DiagnosisSummary, LocationPicker, StatusBadge, TranslatePipe, NamePipe],
  templateUrl: './request-page.html',
})
export class RequestPage implements OnInit {
  private readonly api = inject(ApiService);
  private readonly formBuilder = inject(FormBuilder);
  private readonly destroyRef = inject(DestroyRef);
  protected readonly crops = signal<Crop[]>([]);
  protected readonly regions = signal<Region[]>([]);
  protected readonly error = signal<string | null>(null);
  protected readonly result = signal<Submission | null>(null);
  protected readonly isSubmitting = signal(false);
  protected readonly isLocating = signal(false);
  protected readonly selectedFile = signal<File | null>(null);
  protected readonly preview = signal<string | null>(null);
  protected readonly location = signal<GeoPoint | null>(null);
  protected readonly form = this.formBuilder.group({
    crop: this.formBuilder.control<number | null>(null, Validators.required),
    region: this.formBuilder.control<number | null>(null),
    description: this.formBuilder.nonNullable.control('', Validators.maxLength(5000)),
  });

  constructor() {
    this.destroyRef.onDestroy(() => this.setPreview(null));
  }

  ngOnInit(): void {
    this.api.crops().subscribe({
      next: (crops) => this.crops.set(crops),
      error: (error: unknown) => this.error.set(authErrorMessage(error)),
    });
    this.api.regions().subscribe({ next: (regions) => this.regions.set(regions) });
  }

  protected selectImage(event: Event): void {
    const input = event.target as HTMLInputElement;
    const file = input.files?.[0] ?? null;
    this.error.set(null);
    if (file && (!ALLOWED_TYPES.includes(file.type) || file.size > MAX_BYTES)) {
      this.error.set(translate('request.invalidImage'));
      input.value = '';
      this.selectedFile.set(null);
      this.setPreview(null);
      return;
    }
    this.selectedFile.set(file);
    this.setPreview(file);
  }

  protected locate(): void {
    if (!('geolocation' in navigator)) {
      this.error.set(translate('request.noGeolocation'));
      return;
    }
    this.isLocating.set(true);
    navigator.geolocation.getCurrentPosition(
      ({ coords }) => {
        this.location.set({ latitude: coords.latitude, longitude: coords.longitude });
        this.isLocating.set(false);
      },
      () => {
        this.error.set(translate('request.locationDenied'));
        this.isLocating.set(false);
      },
      { enableHighAccuracy: true, timeout: 10000 },
    );
  }

  protected submitRequest(fileInput: HTMLInputElement): void {
    const image = this.selectedFile();
    const { crop, region, description } = this.form.getRawValue();
    if (this.form.invalid || !image || crop === null || this.isSubmitting()) {
      this.form.markAllAsTouched();
      return;
    }
    this.error.set(null);
    this.result.set(null);
    this.isSubmitting.set(true);
    const point = this.location();
    this.api
      .submit({
        crop,
        region,
        description: description.trim(),
        image,
        latitude: point?.latitude ?? null,
        longitude: point?.longitude ?? null,
      })
      .pipe(finalize(() => this.isSubmitting.set(false)))
      .subscribe({
        next: (submission) => {
          this.result.set(submission);
          this.api
            .watchDiagnosis(submission)
            .pipe(takeUntilDestroyed(this.destroyRef))
            .subscribe((latest) => this.result.set(latest));
          this.form.reset({ crop, region, description: '' });
          fileInput.value = '';
          this.selectedFile.set(null);
          this.setPreview(null);
        },
        error: (error: unknown) => this.error.set(authErrorMessage(error)),
      });
  }

  private setPreview(file: File | null): void {
    const previous = this.preview();
    if (previous) {
      URL.revokeObjectURL(previous);
    }
    this.preview.set(file ? URL.createObjectURL(file) : null);
  }
}
