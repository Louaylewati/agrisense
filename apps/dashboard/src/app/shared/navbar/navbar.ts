import { Component, inject, signal } from '@angular/core';
import { Router, RouterLink, RouterLinkActive } from '@angular/router';
import { finalize } from 'rxjs';
import { AuthService, authErrorMessage } from '../../auth.service';
import { RolePipe, TranslatePipe } from '../../i18n/translate.pipe';
import { LanguageSwitch } from '../language-switch';

@Component({
  selector: 'app-navbar',
  standalone: true,
  imports: [RouterLink, RouterLinkActive, TranslatePipe, RolePipe, LanguageSwitch],
  templateUrl: './navbar.html',
})
export class Navbar {
  protected readonly auth = inject(AuthService);
  private readonly router = inject(Router);
  protected readonly isSubmitting = signal(false);
  protected readonly feedback = signal<string | null>(null);

  protected logout(): void {
    if (this.isSubmitting()) {
      return;
    }
    this.isSubmitting.set(true);
    this.feedback.set(null);
    this.auth
      .logout()
      .pipe(finalize(() => this.isSubmitting.set(false)))
      .subscribe({
        next: () => void this.router.navigateByUrl('/login'),
        error: (error: unknown) => this.feedback.set(authErrorMessage(error)),
      });
  }
}
