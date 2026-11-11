import { WritableSignal, signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { of } from 'rxjs';
import { provideRouter, Router } from '@angular/router';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting } from '@angular/common/http/testing';

import { AuthService, AuthUser, homeFor } from './auth.service';
import { routes } from './app.routes';
import { App } from './app';

function user(role: AuthUser['role']): AuthUser {
  return { id: 1, username: role, email: '', first_name: '', role };
}

describe('App routing', () => {
  let currentUser: WritableSignal<AuthUser | null>;

  beforeEach(async () => {
    currentUser = signal<AuthUser | null>(null);
    await TestBed.configureTestingModule({
      imports: [App],
      providers: [
        provideRouter(routes),
        provideHttpClient(),
        provideHttpClientTesting(),
        {
          provide: AuthService,
          useValue: {
            user: currentUser,
            ready: signal(true),
            initializationError: signal(null),
            initialize: () => Promise.resolve(),
            devCredentials: () => of([]),
          },
        },
      ],
    }).compileComponents();
  });

  async function navigate(url: string): Promise<HTMLElement> {
    const fixture = TestBed.createComponent(App);
    await TestBed.inject(Router).navigateByUrl(url);
    await fixture.whenStable();
    fixture.detectChanges();
    return fixture.nativeElement as HTMLElement;
  }

  it('sends signed-out visitors from the root URL to sign in', async () => {
    const page = await navigate('/');

    expect(TestBed.inject(Router).url).toBe('/login');
    expect(page.querySelector('h2')?.textContent).toContain('Sign in to your account');
  });

  it('renders signup on the signup route', async () => {
    const page = await navigate('/signup');

    expect(page.querySelector('h2')?.textContent).toContain('Create your account');
  });

  it('lands each role on its own home page', () => {
    expect(homeFor(null)).toBe('/login');
    expect(homeFor(user('farmer'))).toBe('/request');
    expect(homeFor(user('agronomist'))).toBe('/dashboard');
    expect(homeFor(user('admin'))).toBe('/dashboard');
  });

  it('keeps farmers out of the review queue', async () => {
    currentUser.set(user('farmer'));

    await navigate('/review');

    expect(TestBed.inject(Router).url).toBe('/request');
  });

  it('keeps agronomists out of user management', async () => {
    currentUser.set(user('agronomist'));

    await navigate('/users');

    expect(TestBed.inject(Router).url).toBe('/dashboard');
  });

  it('keeps agronomists and farmers out of reference-data management', async () => {
    currentUser.set(user('agronomist'));
    await navigate('/reference-data');
    expect(TestBed.inject(Router).url).toBe('/dashboard');

    currentUser.set(user('farmer'));
    await navigate('/reference-data');
    expect(TestBed.inject(Router).url).toBe('/request');
  });
});
