import { inject } from '@angular/core';
import { CanActivateFn, Router, Routes } from '@angular/router';
import { AuthService, Role, homeFor } from './auth.service';
import { AppLayout } from './layout/app-layout';
import { LoginPage } from './auth/login/login-page';
import { SignupPage } from './auth/signup/signup-page';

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
  { path: 'login', component: LoginPage, canActivate: [guestOnly], title: 'Sign in · AgriSense' },
  { path: 'signup', component: SignupPage, canActivate: [guestOnly], title: 'Sign up · AgriSense' },
  {
    path: '',
    component: AppLayout,
    canActivate: [authenticated],
    children: [
      { path: 'profile', loadComponent: () => import('./profile/profile-page').then((m) => m.ProfilePage), title: 'Profile · AgriSense' },
      {
        path: 'request',
        loadComponent: () => import('./request/request-page').then((m) => m.RequestPage),
        canActivate: [roles('farmer')],
        title: 'New request · AgriSense',
      },
      {
        path: 'history',
        loadComponent: () => import('./history/history-page').then((m) => m.HistoryPage),
        canActivate: [roles('farmer')],
        title: 'My submissions · AgriSense',
      },
      {
        path: 'dashboard',
        loadComponent: () => import('./dashboard/dashboard-page').then((m) => m.DashboardPage),
        canActivate: [roles('agronomist', 'admin')],
        title: 'Dashboard · AgriSense',
      },
      {
        path: 'review',
        loadComponent: () => import('./review/review-queue-page').then((m) => m.ReviewQueuePage),
        canActivate: [roles('agronomist', 'admin')],
        title: 'Review queue · AgriSense',
      },
      {
        path: 'submissions/:id',
        loadComponent: () => import('./submission/submission-detail-page').then((m) => m.SubmissionDetailPage),
        title: 'Submission · AgriSense',
      },
      {
        path: 'users',
        loadComponent: () => import('./admin/users-page').then((m) => m.UsersPage),
        canActivate: [roles('admin')],
        title: 'Users · AgriSense',
      },
      {
        path: 'audit-log',
        loadComponent: () => import('./admin/audit-log-page').then((m) => m.AuditLogPage),
        canActivate: [roles('admin')],
        title: 'Audit log · AgriSense',
      },
    ],
  },
  { path: '**', redirectTo: '' },
];
