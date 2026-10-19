import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';

import { ApiService, toParams } from './api.service';

describe('ApiService', () => {
  beforeEach(() => {
    TestBed.configureTestingModule({
      providers: [provideHttpClient(), provideHttpClientTesting()],
    });
  });

  it('drops empty filters from query strings', () => {
    expect(toParams({ status: '', crop: null, page: 2, search: 'rust' }).toString()).toBe('page=2&search=rust');
  });

  it('uploads a submission as multipart with six-decimal coordinates', () => {
    const api = TestBed.inject(ApiService);
    const backend = TestBed.inject(HttpTestingController);
    const image = new File(['x'], 'leaf.png', { type: 'image/png' });

    api.submit({ crop: 3, region: null, description: 'spots', latitude: 36.45612345, longitude: 10.7, image }).subscribe();

    const request = backend.expectOne('/api/submissions/');
    const body = request.request.body as FormData;
    expect(request.request.method).toBe('POST');
    expect(body.get('crop')).toBe('3');
    expect(body.has('region')).toBe(false);
    expect(body.get('latitude')).toBe('36.456123');
    expect(body.get('longitude')).toBe('10.700000');
    expect(body.get('image')).toBe(image);
    backend.verify();
  });
});
