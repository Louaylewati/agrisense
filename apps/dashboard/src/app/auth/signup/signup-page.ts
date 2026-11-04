import { Component, inject, signal } from '@angular/core';
import {
  AbstractControl,
  FormBuilder,
  ReactiveFormsModule,
  ValidationErrors,
  Validators,
} from '@angular/forms';
import { Router, RouterLink } from '@angular/router';
import { finalize } from 'rxjs';
import { TranslatePipe } from '../../i18n/translate.pipe';
import { LanguageSwitch } from '../../shared/language-switch';
import { AuthService, authErrorMessage, homeFor } from '../../auth.service';

function matchingPasswords(control: AbstractControl): ValidationErrors | null {
  return control.get('password')?.value === control.get('confirmPassword')?.value
    ? null
    : { passwordMismatch: true };
}

@Component({
  selector: 'app-signup-page',
  standalone: true,
  imports: [ReactiveFormsModule, RouterLink, TranslatePipe, LanguageSwitch],
  templateUrl: './signup-page.html',
})
export class SignupPage {
  private readonly formBuilder = inject(FormBuilder).nonNullable;
  private readonly auth = inject(AuthService);
  private readonly router = inject(Router);
  protected readonly feedback = signal<string | null>(null);
  protected readonly isSubmitting = signal(false);
  protected readonly form = this.formBuilder.group(
    {
      first_name: ['', [Validators.required, Validators.maxLength(150)]],
      username: ['', [Validators.required, Validators.maxLength(150)]],
      email: ['', [Validators.required, Validators.email]],
      role: ['farmer' as 'farmer' | 'agronomist', Validators.required],
      password: ['', [Validators.required, Validators.minLength(12)]],
      confirmPassword: ['', Validators.required],
    },
    { validators: matchingPasswords },
  );

  protected submit(): void {
    if (this.form.invalid || this.isSubmitting()) {
      this.form.markAllAsTouched();
      return;
    }
    const { first_name, username, email, role, password } = this.form.getRawValue();
    this.feedback.set(null);
    this.isSubmitting.set(true);
    this.auth
      .register({ first_name: first_name.trim(), username, email, role, password })
      .pipe(finalize(() => this.isSubmitting.set(false)))
      .subscribe({
        next: (user) => void this.router.navigateByUrl(homeFor(user)),
        error: (error: unknown) => this.feedback.set(authErrorMessage(error)),
      });
  }
}
