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

  it('reads a whole chat thread, then only messages after the last one', () => {
    const api = TestBed.inject(ApiService);
    const backend = TestBed.inject(HttpTestingController);

    api.messages(42).subscribe();
    api.messages(42, 7).subscribe();
    api.sendMessage(42, 'Hello').subscribe();

    backend.expectOne((r) => r.method === 'GET' && r.url === '/api/submissions/42/messages/' && !r.params.has('after')).flush([]);
    backend.expectOne((r) => r.method === 'GET' && r.url === '/api/submissions/42/messages/' && r.params.get('after') === '7').flush([]);
    const post = backend.expectOne((r) => r.method === 'POST');
    expect(post.request.url).toBe('/api/submissions/42/messages/');
    expect(post.request.body).toEqual({ body: 'Hello' });
    backend.verify();
  });

  it('creates reference data with POST and updates it with PUT on its own URL', () => {
    const api = TestBed.inject(ApiService);
    const backend = TestBed.inject(HttpTestingController);

    api.saveReference('crops', { name: 'Olive', category: 'Tree' }).subscribe();
    api.saveReference('diseases', { name: 'Rust', advice: 'Remove leaves', crops: [1, 2] }, 5).subscribe();
    api.deleteReference('regions', 9).subscribe();

    const create = backend.expectOne('/api/crops/');
    expect(create.request.method).toBe('POST');
    expect(create.request.body).toEqual({ name: 'Olive', category: 'Tree' });
    const update = backend.expectOne('/api/diseases/5/');
    expect(update.request.method).toBe('PUT');
    expect(update.request.body.crops).toEqual([1, 2]);
    expect(backend.expectOne('/api/regions/9/').request.method).toBe('DELETE');
    backend.verify();
  });

  it('edits a submission with PATCH and deletes it with DELETE', () => {
    const api = TestBed.inject(ApiService);
    const backend = TestBed.inject(HttpTestingController);

    api.updateSubmission(12, { crop: 3, region: null, description: 'spots' }).subscribe();
    api.deleteSubmission(12).subscribe();

    const [patch, remove] = backend.match('/api/submissions/12/');
    expect(patch.request.method).toBe('PATCH');
    expect(patch.request.body).toEqual({ crop: 3, region: null, description: 'spots' });
    expect(remove.request.method).toBe('DELETE');
    backend.verify();
  });
});
