import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { Injectable, inject, signal } from '@angular/core';
import {
  Observable,
  catchError,
  finalize,
  firstValueFrom,
  map,
  of,
  shareReplay,
  switchMap,
  tap,
  throwError,
} from 'rxjs';
import { translate } from './i18n/i18n';

export const AUTH_API = '/api/auth';

export type Role = 'farmer' | 'agronomist' | 'admin';

export interface AuthUser {
  id: number;
  username: string;
  email: string;
  first_name: string;
  role: Role;
}

export interface LoginCredentials {
  identifier: string;
  password: string;
}

/** A bootstrap account the login page offers in local development (DEBUG only). */
export interface DevAccount extends LoginCredentials {
  role: 'admin' | 'farmer';
}

export interface RegistrationDetails {
  username: string;
  email: string;
  first_name: string;
  role: 'farmer' | 'agronomist';
  password: string;
}

/** Where each role lands after signing in. */
export function homeFor(user: AuthUser | null): string {
  if (!user) {
    return '/login';
  }
  return user.role === 'farmer' ? '/request' : '/dashboard';
}

@Injectable({ providedIn: 'root' })
export class AuthService {
  private readonly http = inject(HttpClient);

  readonly user = signal<AuthUser | null>(null);
  readonly ready = signal(false);
  readonly initializationError = signal<string | null>(null);

  private initialization: Promise<void> | null = null;
  private pendingRefresh: Observable<AuthUser> | null = null;

  initialize(): Promise<void> {
    this.initialization ??= firstValueFrom(
      this.fetchCsrfCookie().pipe(
        switchMap(() => this.loadSession()),
        catchError((error: unknown) => {
          this.initializationError.set(authErrorMessage(error));
          return of(null);
        }),
        tap((user) => this.user.set(user)),
        finalize(() => this.ready.set(true)),
        map(() => undefined),
      ),
    );
    return this.initialization;
  }

  login(credentials: LoginCredentials): Observable<AuthUser> {
    return this.withCsrf(() => this.http.post<AuthUser>(`${AUTH_API}/login/`, credentials)).pipe(
      tap((user) => this.user.set(user)),
    );
  }

  register(details: RegistrationDetails): Observable<AuthUser> {
    return this.withCsrf(() => this.http.post<AuthUser>(`${AUTH_API}/register/`, details)).pipe(
      tap((user) => this.user.set(user)),
    );
  }

  /** The bootstrap admin's credentials; the API only answers in local development. */
  devCredentials(): Observable<DevAccount[]> {
    return this.http.get<DevAccount[]>(`${AUTH_API}/dev-credentials/`).pipe(catchError(() => of([])));
  }

  logout(): Observable<void> {
    return this.withCsrf(() => this.http.post<void>(`${AUTH_API}/logout/`, {})).pipe(
      tap(() => this.user.set(null)),
    );
  }

  /**
   * Rotates the refresh cookie and issues a new access cookie. Concurrent callers
   * share one request, because the old refresh token is blacklisted after first use.
   */
  refresh(): Observable<AuthUser> {
    this.pendingRefresh ??= this.http.post<AuthUser>(`${AUTH_API}/refresh/`, {}).pipe(
      tap({
        next: (user) => this.user.set(user),
        error: () => this.user.set(null),
      }),
      finalize(() => (this.pendingRefresh = null)),
      shareReplay(1),
    );
    return this.pendingRefresh;
  }

  private loadSession(): Observable<AuthUser | null> {
    return this.http.get<AuthUser>(`${AUTH_API}/me/`).pipe(
      catchError((error: unknown) =>
        isUnauthorized(error)
          ? this.refresh().pipe(
              catchError((refreshError: unknown) =>
                isUnauthorized(refreshError) ? of(null) : throwError(() => refreshError),
              ),
            )
          : throwError(() => error),
      ),
    );
  }

  private withCsrf<T>(request: () => Observable<T>): Observable<T> {
    return hasCookie('csrftoken')
      ? request()
      : this.fetchCsrfCookie().pipe(switchMap(request));
  }

  private fetchCsrfCookie(): Observable<{ detail: string }> {
    return this.http.get<{ detail: string }>(`${AUTH_API}/csrf/`);
  }
}

function hasCookie(name: string): boolean {
  return document.cookie.split(';').some((part) => part.trim().startsWith(`${name}=`));
}

export function authErrorMessage(error: unknown): string {
  if (error instanceof HttpErrorResponse) {
    if (error.status === 0) {
      return translate('error.offline');
    }

    const body: unknown = error.error;
    if (typeof body === 'object' && body !== null) {
      const detail = Reflect.get(body, 'detail');
      if (typeof detail === 'string') {
        return detail;
      }

      for (const value of Object.values(body)) {
        if (typeof value === 'string') {
          return value;
        }
        if (Array.isArray(value) && typeof value[0] === 'string') {
          return value[0];
        }
      }
    }
  }

  if (error instanceof Error) {
    return error.message;
  }

  return translate('error.generic');
}

export function isUnauthorized(error: unknown): boolean {
  return error instanceof HttpErrorResponse && error.status === 401;
}
