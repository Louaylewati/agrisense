import { DatePipe, DecimalPipe } from '@angular/common';
import { Component, OnInit, inject, signal } from '@angular/core';
import { FormBuilder, ReactiveFormsModule } from '@angular/forms';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { finalize } from 'rxjs';
import {
  ApiService,
  Crop,
  Disease,
  Page,
  STATUS_LABELS,
  Submission,
  SubmissionStatus,
} from '../api.service';
import { authErrorMessage } from '../auth.service';
import { Pager } from '../shared/pager';
import { StatusBadge } from '../shared/status-badge';
import { NamePipe, TranslatePipe } from '../i18n/translate.pipe';

const EMPTY_PAGE: Page<Submission> = { count: 0, next: null, previous: null, results: [] };

@Component({
  selector: 'app-review-queue-page',
  standalone: true,
  imports: [DatePipe, DecimalPipe, ReactiveFormsModule, RouterLink, Pager, StatusBadge, TranslatePipe, NamePipe],
  templateUrl: './review-queue-page.html',
})
export class ReviewQueuePage implements OnInit {
  private readonly api = inject(ApiService);
  private readonly route = inject(ActivatedRoute);
  protected readonly crops = signal<Crop[]>([]);
  protected readonly diseases = signal<Disease[]>([]);
  protected readonly page = signal(EMPTY_PAGE);
  protected readonly pageNumber = signal(1);
  protected readonly error = signal<string | null>(null);
  protected readonly isLoading = signal(true);
  protected readonly statuses = Object.entries(STATUS_LABELS).map(([value, label]) => ({ value, label }));
  protected readonly filters = inject(FormBuilder).nonNullable.group({
    status: 'diagnosed' as SubmissionStatus | '',
    crop: null as number | null,
    predicted_class: '',
    ordering: 'submitted_at',
    search: '',
  });

  ngOnInit(): void {
    const status = this.route.snapshot.queryParamMap.get('status');
    if (status !== null && (status === '' || status in STATUS_LABELS)) {
      this.filters.controls.status.setValue(status as SubmissionStatus | '');
    }
    this.api.crops().subscribe({ next: (crops) => this.crops.set(crops) });
    this.api.diseases().subscribe({ next: (diseases) => this.diseases.set(diseases) });
    this.load();
  }

  protected load(): void {
    this.isLoading.set(true);
    this.error.set(null);
    this.api
      .submissions({ ...this.filters.getRawValue(), page: this.pageNumber() })
      .pipe(finalize(() => this.isLoading.set(false)))
      .subscribe({
        next: (page) => this.page.set(page),
        error: (error: unknown) => this.error.set(authErrorMessage(error)),
      });
  }

  protected applyFilters(): void {
    this.goTo(1);
  }

  protected goTo(page: number): void {
    this.pageNumber.set(page);
    this.load();
  }
}
