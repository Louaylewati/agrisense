import { HttpClient, provideHttpClient, withInterceptors } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { Router, provideRouter } from '@angular/router';

import { authInterceptor } from './auth.interceptor';

describe('authInterceptor', () => {
  let http: HttpClient;
  let backend: HttpTestingController;

  beforeEach(() => {
    TestBed.configureTestingModule({
      providers: [
        provideRouter([]),
        provideHttpClient(withInterceptors([authInterceptor])),
        provideHttpClientTesting(),
      ],
    });
    http = TestBed.inject(HttpClient);
    backend = TestBed.inject(HttpTestingController);
  });

  afterEach(() => backend.verify());

  it('refreshes an expired session once and replays the request', () => {
    let result: unknown;
    http.get('/api/stats/').subscribe((body) => (result = body));

    backend.expectOne('/api/stats/').flush(null, { status: 401, statusText: 'Unauthorized' });
    backend.expectOne('/api/auth/refresh/').flush({ id: 1, username: 'a', email: '', first_name: '', role: 'admin' });
    backend.expectOne('/api/stats/').flush({ total: 3 });

    expect(result).toEqual({ total: 3 });
  });

  it('shares one refresh between concurrent requests', () => {
    http.get('/api/crops/').subscribe();
    http.get('/api/regions/').subscribe();

    backend.expectOne('/api/crops/').flush(null, { status: 401, statusText: 'Unauthorized' });
    backend.expectOne('/api/regions/').flush(null, { status: 401, statusText: 'Unauthorized' });
    backend.expectOne('/api/auth/refresh/').flush({ id: 1, username: 'a', email: '', first_name: '', role: 'admin' });
    backend.expectOne('/api/crops/').flush([]);
    backend.expectOne('/api/regions/').flush([]);
  });

  it('sends the user to sign in when the refresh token is also expired', () => {
    const navigate = vi.spyOn(TestBed.inject(Router), 'navigate').mockResolvedValue(true);
    let failed = false;
    http.get('/api/stats/').subscribe({ error: () => (failed = true) });

    backend.expectOne('/api/stats/').flush(null, { status: 401, statusText: 'Unauthorized' });
    backend.expectOne('/api/auth/refresh/').flush(null, { status: 401, statusText: 'Unauthorized' });

    expect(failed).toBe(true);
    expect(navigate).toHaveBeenCalledWith(['/login'], expect.anything());
  });

  it('leaves auth endpoints alone', () => {
    let failed = false;
    http.get('/api/auth/me/').subscribe({ error: () => (failed = true) });

    backend.expectOne('/api/auth/me/').flush(null, { status: 401, statusText: 'Unauthorized' });

    expect(failed).toBe(true);
  });
});
