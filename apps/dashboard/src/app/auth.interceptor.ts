import { HttpInterceptorFn } from '@angular/common/http';
import { inject } from '@angular/core';
import { Router } from '@angular/router';
import { catchError, switchMap, throwError } from 'rxjs';
import { AUTH_API, AuthService, isUnauthorized } from './auth.service';

/**
 * Access cookies live for 10 minutes. When an API call comes back 401, refresh the
 * session once and replay the call; if refreshing fails, send the user to sign in.
 */
export const authInterceptor: HttpInterceptorFn = (request, next) => {
  if (request.url.startsWith(AUTH_API)) {
    return next(request);
  }

  const auth = inject(AuthService);
  const router = inject(Router);
  return next(request).pipe(
    catchError((error: unknown) => {
      if (!isUnauthorized(error)) {
        return throwError(() => error);
      }
      return auth.refresh().pipe(
        catchError((refreshError: unknown) => {
          void router.navigate(['/login'], { queryParams: { returnUrl: router.url } });
          return throwError(() => refreshError);
        }),
        switchMap(() => next(request)),
      );
    }),
  );
};
