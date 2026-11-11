import { inject } from '@angular/core';
import { CanActivateFn, Router, Routes } from '@angular/router';
import { AuthService, Role, homeFor } from './auth.service';
import { AppLayout } from './layout/app-layout';
import { LoginPage } from './auth/login/login-page';
import { SignupPage } from './auth/signup/signup-page';
import { MessageKey, translate } from './i18n/i18n';

const pageTitle = (key: MessageKey) => `${translate(key)} · AgriSense`;

// Guards inject before awaiting: inject() only works synchronously inside the guard call.
const authenticated: CanActivateFn = async (_route, state) => {
  const auth = inject(AuthService);
  const router = inject(Router);
  await auth.initialize();
  return auth.user()
    ? true
    : router.createUrlTree(['/login'], { queryParams: { returnUrl: state.url } });
};

function roles(...allowed: Role[]): CanActivateFn {
  return async () => {
    const auth = inject(AuthService);
    const router = inject(Router);
    await auth.initialize();
    const user = auth.user();
    return user && allowed.includes(user.role) ? true : router.parseUrl(homeFor(user));
  };
}

const guestOnly: CanActivateFn = async () => {
  const auth = inject(AuthService);
  const router = inject(Router);
  await auth.initialize();
  return auth.user() ? router.parseUrl(homeFor(auth.user())) : true;
};

const landing: CanActivateFn = async () => {
  const auth = inject(AuthService);
  const router = inject(Router);
  await auth.initialize();
  return router.parseUrl(homeFor(auth.user()));
};

export const routes: Routes = [
  { path: '', pathMatch: 'full', canActivate: [landing], children: [] },
  { path: 'login', component: LoginPage, canActivate: [guestOnly], title: pageTitle('auth.signIn') },
  { path: 'signup', component: SignupPage, canActivate: [guestOnly], title: pageTitle('title.signup') },
  {
    path: '',
    component: AppLayout,
    canActivate: [authenticated],
    children: [
      { path: 'profile', loadComponent: () => import('./profile/profile-page').then((m) => m.ProfilePage), title: pageTitle('nav.profile') },
      {
        path: 'request',
        loadComponent: () => import('./request/request-page').then((m) => m.RequestPage),
        canActivate: [roles('farmer')],
        title: pageTitle('nav.request'),
      },
      {
        path: 'history',
        loadComponent: () => import('./history/history-page').then((m) => m.HistoryPage),
        canActivate: [roles('farmer')],
        title: pageTitle('nav.history'),
      },
      {
        path: 'dashboard',
        loadComponent: () => import('./dashboard/dashboard-page').then((m) => m.DashboardPage),
        canActivate: [roles('agronomist', 'admin')],
        title: pageTitle('nav.dashboard'),
      },
      {
        path: 'review',
        loadComponent: () => import('./review/review-queue-page').then((m) => m.ReviewQueuePage),
        canActivate: [roles('agronomist', 'admin')],
        title: pageTitle('nav.review'),
      },
      {
        path: 'map',
        loadComponent: () => import('./map/map-page').then((m) => m.MapPage),
        canActivate: [roles('agronomist', 'admin')],
        title: pageTitle('nav.map'),
      },
      {
        path: 'model',
        loadComponent: () => import('./performance/performance-page').then((m) => m.PerformancePage),
        canActivate: [roles('agronomist', 'admin')],
        title: pageTitle('perf.title'),
      },
      {
        path: 'submissions/:id',
        loadComponent: () => import('./submission/submission-detail-page').then((m) => m.SubmissionDetailPage),
        title: pageTitle('title.submission'),
      },
      {
        path: 'users',
        loadComponent: () => import('./admin/users-page').then((m) => m.UsersPage),
        canActivate: [roles('admin')],
        title: pageTitle('nav.users'),
      },
      {
        path: 'reference-data',
        loadComponent: () => import('./admin/reference-data-page').then((m) => m.ReferenceDataPage),
        canActivate: [roles('admin')],
        title: pageTitle('nav.reference'),
      },
      {
        path: 'audit-log',
        loadComponent: () => import('./admin/audit-log-page').then((m) => m.AuditLogPage),
        canActivate: [roles('admin')],
        title: pageTitle('nav.auditLog'),
      },
    ],
  },
  { path: '**', redirectTo: '' },
];
