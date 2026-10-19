import { DatePipe } from '@angular/common';
import { Component, OnInit, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { finalize } from 'rxjs';
import { ApiService, AuditEntry, Page } from '../api.service';
import { authErrorMessage } from '../auth.service';
import { Pager } from '../shared/pager';

const EMPTY_PAGE: Page<AuditEntry> = { count: 0, next: null, previous: null, results: [] };

@Component({
  selector: 'app-audit-log-page',
  standalone: true,
  imports: [DatePipe, FormsModule, Pager],
  templateUrl: './audit-log-page.html',
})
export class AuditLogPage implements OnInit {
  private readonly api = inject(ApiService);
  protected readonly page = signal(EMPTY_PAGE);
  protected readonly pageNumber = signal(1);
  protected readonly model = signal('');
  protected readonly search = signal('');
  protected readonly error = signal<string | null>(null);
  protected readonly isLoading = signal(true);

  ngOnInit(): void {
    this.load();
  }

  protected goTo(page: number): void {
    this.pageNumber.set(page);
    this.load();
  }

  protected changeList(entry: AuditEntry): { field: string; from: string; to: string }[] {
    return Object.entries(entry.changes ?? {}).map(([field, [from, to]]) => ({
      field,
      from: from === 'None' ? '∅' : from,
      to: to === 'None' ? '∅' : to,
    }));
  }

  private load(): void {
    this.isLoading.set(true);
    this.error.set(null);
    this.api
      .auditLog({
        page: this.pageNumber(),
        content_type__model: this.model(),
        search: this.search().trim(),
      })
      .pipe(finalize(() => this.isLoading.set(false)))
      .subscribe({
        next: (page) => this.page.set(page),
        error: (error: unknown) => this.error.set(authErrorMessage(error)),
      });
  }
}
