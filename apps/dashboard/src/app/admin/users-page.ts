import { DatePipe } from '@angular/common';
import { Component, OnInit, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { finalize } from 'rxjs';
import { ApiService, ManagedUser, Page } from '../api.service';
import { AuthService, Role, authErrorMessage } from '../auth.service';
import { Pager } from '../shared/pager';
import { RolePipe, TranslatePipe } from '../i18n/translate.pipe';

const EMPTY_PAGE: Page<ManagedUser> = { count: 0, next: null, previous: null, results: [] };

@Component({
  selector: 'app-users-page',
  standalone: true,
  imports: [DatePipe, FormsModule, Pager, TranslatePipe, RolePipe],
  templateUrl: './users-page.html',
})
export class UsersPage implements OnInit {
  private readonly api = inject(ApiService);
  protected readonly auth = inject(AuthService);
  protected readonly roles: Role[] = ['farmer', 'agronomist', 'admin'];
  protected readonly page = signal(EMPTY_PAGE);
  protected readonly pageNumber = signal(1);
  protected readonly role = signal<Role | ''>('');
  protected readonly search = signal('');
  protected readonly savingId = signal<number | null>(null);
  protected readonly error = signal<string | null>(null);
  protected readonly isLoading = signal(true);

  ngOnInit(): void {
    this.load();
  }

  protected goTo(page: number): void {
    this.pageNumber.set(page);
    this.load();
  }

  protected update(user: ManagedUser, changes: Partial<Pick<ManagedUser, 'role' | 'is_active'>>): void {
    this.savingId.set(user.id);
    this.error.set(null);
    this.api
      .updateUser(user.id, changes)
      .pipe(finalize(() => this.savingId.set(null)))
      .subscribe({
        next: (updated) =>
          this.page.update((page) => ({
            ...page,
            results: page.results.map((item) => (item.id === updated.id ? updated : item)),
          })),
        error: (error: unknown) => {
          this.error.set(authErrorMessage(error));
          // Re-render the row from the server's state so the control snaps back.
          this.load();
        },
      });
  }

  private load(): void {
    this.isLoading.set(true);
    this.api
      .users({ page: this.pageNumber(), role: this.role(), search: this.search().trim() })
      .pipe(finalize(() => this.isLoading.set(false)))
      .subscribe({
        next: (page) => this.page.set(page),
        error: (error: unknown) => this.error.set(authErrorMessage(error)),
      });
  }
}
