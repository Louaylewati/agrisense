import { Component, inject, signal } from '@angular/core';
import { toSignal } from '@angular/core/rxjs-interop';
import { FormBuilder, ReactiveFormsModule, Validators } from '@angular/forms';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { finalize } from 'rxjs';
import { RolePipe, TranslatePipe } from '../../i18n/translate.pipe';
import { LanguageSwitch } from '../../shared/language-switch';
import { AuthService, DevAccount, authErrorMessage, homeFor } from '../../auth.service';

@Component({
  selector: 'app-login-page',
  standalone: true,
  imports: [ReactiveFormsModule, RouterLink, TranslatePipe, RolePipe, LanguageSwitch],
  templateUrl: './login-page.html',
})
export class LoginPage {
  private readonly formBuilder = inject(FormBuilder).nonNullable;
  protected readonly auth = inject(AuthService);
  private readonly router = inject(Router);
  private readonly route = inject(ActivatedRoute);
  protected readonly feedback = signal<string | null>(null);
  protected readonly isSubmitting = signal(false);
  protected readonly form = this.formBuilder.group({
    identifier: ['', Validators.required],
    password: ['', Validators.required],
  });
  protected readonly devAccounts = toSignal(this.auth.devCredentials(), { initialValue: [] });

  protected useDevAccount({ identifier, password }: DevAccount): void {
    this.form.setValue({ identifier, password });
    this.feedback.set(null);
  }

  protected submit(): void {
    if (this.form.invalid || this.isSubmitting()) {
      this.form.markAllAsTouched();
      return;
    }
    this.feedback.set(null);
    this.isSubmitting.set(true);
    this.auth
      .login(this.form.getRawValue())
      .pipe(finalize(() => this.isSubmitting.set(false)))
      .subscribe({
        next: (user) => {
          const returnUrl = this.route.snapshot.queryParamMap.get('returnUrl');
          // Only follow in-app paths, never an absolute URL handed in through the query string.
          const target = returnUrl?.startsWith('/') && !returnUrl.startsWith('//') ? returnUrl : homeFor(user);
          void this.router.navigateByUrl(target);
        },
        error: (error: unknown) => this.feedback.set(authErrorMessage(error)),
      });
  }
}
