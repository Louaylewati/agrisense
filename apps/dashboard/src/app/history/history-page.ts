import { DatePipe } from '@angular/common';
import { Component, OnInit, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { finalize } from 'rxjs';
import { ApiService, Page, STATUS_LABELS, Submission, SubmissionStatus } from '../api.service';
import { authErrorMessage } from '../auth.service';
import { DiagnosisSummary } from '../shared/diagnosis-summary';
import { Pager } from '../shared/pager';
import { StatusBadge } from '../shared/status-badge';
import { NamePipe, TranslatePipe } from '../i18n/translate.pipe';

const EMPTY_PAGE: Page<Submission> = { count: 0, next: null, previous: null, results: [] };

@Component({
  selector: 'app-history-page',
  standalone: true,
  imports: [DatePipe, RouterLink, DiagnosisSummary, Pager, StatusBadge, TranslatePipe, NamePipe],
  templateUrl: './history-page.html',
})
export class HistoryPage implements OnInit {
  private readonly api = inject(ApiService);
  protected readonly page = signal(EMPTY_PAGE);
  protected readonly pageNumber = signal(1);
  protected readonly status = signal<SubmissionStatus | ''>('');
  protected readonly error = signal<string | null>(null);
  protected readonly isLoading = signal(true);
  protected readonly statuses = Object.entries(STATUS_LABELS).map(([value, label]) => ({ value, label }));

  ngOnInit(): void {
    this.load();
  }

  protected load(): void {
    this.isLoading.set(true);
    this.error.set(null);
    this.api
      .submissions({ page: this.pageNumber(), status: this.status() })
      .pipe(finalize(() => this.isLoading.set(false)))
      .subscribe({
        next: (page) => this.page.set(page),
        error: (error: unknown) => this.error.set(authErrorMessage(error)),
      });
  }

  protected filterStatus(event: Event): void {
    this.status.set((event.target as HTMLSelectElement).value as SubmissionStatus | '');
    this.goTo(1);
  }

  protected goTo(page: number): void {
    this.pageNumber.set(page);
    this.load();
  }
}
