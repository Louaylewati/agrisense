import { HttpClient, HttpParams } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';
import { Role } from './auth.service';

const API = '/api';

export type SubmissionStatus = 'submitted' | 'diagnosed' | 'reviewed' | 'closed';

export const STATUS_LABELS: Record<SubmissionStatus, string> = {
  submitted: 'Waiting for diagnosis',
  diagnosed: 'Awaiting review',
  reviewed: 'Reviewed',
  closed: 'Closed',
};

export interface Page<T> {
  count: number;
  next: string | null;
  previous: string | null;
  results: T[];
}

export interface Crop {
  id: number;
  name: string;
  category: string;
}

export interface Region {
  id: number;
  name: string;
  country: string;
}

export interface Disease {
  id: number;
  name: string;
  advice: string;
  crops: number[];
}

export interface Correction {
  id: number;
  corrected_class: number;
  corrected_class_name: string;
  confirms_prediction: boolean;
  notes: string;
  agronomist: number;
  agronomist_name: string;
  created_at: string;
}

export interface Diagnosis {
  id: number;
  predicted_class: string;
  disease: number | null;
  confidence: number;
  scores: Record<string, number>;
  advice: string;
  model_version: string;
  inference_ms: number | null;
  created_at: string;
  correction: Correction | null;
}

export interface Submission {
  id: number;
  farmer: number;
  farmer_name: string;
  crop: number;
  crop_name: string;
  region: number | null;
  region_name: string | null;
  image: string;
  description: string;
  latitude: string | null;
  longitude: string | null;
  status: SubmissionStatus;
  prediction_error: string;
  diagnosis: Diagnosis | null;
  verified_label: string | null;
  submitted_at: string;
  updated_at: string;
  closed_at: string | null;
}

export interface NewSubmission {
  crop: number;
  region: number | null;
  description: string;
  latitude: number | null;
  longitude: number | null;
  image: File;
}

export interface SubmissionQuery {
  page?: number;
  status?: SubmissionStatus | '';
  crop?: number | null;
  region?: number | null;
  predicted_class?: string;
  submitted_after?: string;
  submitted_before?: string;
  search?: string;
  ordering?: string;
}

export interface Stats {
  total: number;
  by_status: Record<SubmissionStatus, number>;
  by_crop: { name: string; count: number }[];
  by_label: { label: string; count: number }[];
  trend: { date: string; count: number }[];
  reviewed: number;
  model_agreement: number | null;
  average_confidence: number | null;
}

export interface ManagedUser {
  id: number;
  username: string;
  email: string;
  first_name: string;
  last_name: string;
  role: Role;
  is_active: boolean;
  date_joined: string;
  last_login: string | null;
}

export interface AuditEntry {
  id: number;
  timestamp: string;
  actor: string | null;
  action: 'create' | 'update' | 'delete' | 'access';
  model: string;
  object_pk: string;
  object_repr: string;
  changes: Record<string, [string, string]> | null;
  remote_addr: string | null;
}

/** Drops empty values so they are not sent as filters. */
export function toParams(query: object): HttpParams {
  let params = new HttpParams();
  for (const [key, value] of Object.entries(query)) {
    if (value !== null && value !== undefined && value !== '') {
      params = params.set(key, String(value));
    }
  }
  return params;
}

@Injectable({ providedIn: 'root' })
export class ApiService {
  private readonly http = inject(HttpClient);

  crops(): Observable<Crop[]> {
    return this.http.get<Crop[]>(`${API}/crops/`);
  }

  regions(): Observable<Region[]> {
    return this.http.get<Region[]>(`${API}/regions/`);
  }

  diseases(): Observable<Disease[]> {
    return this.http.get<Disease[]>(`${API}/diseases/`);
  }

  submissions(query: SubmissionQuery = {}): Observable<Page<Submission>> {
    return this.http.get<Page<Submission>>(`${API}/submissions/`, { params: toParams(query) });
  }

  submission(id: number): Observable<Submission> {
    return this.http.get<Submission>(`${API}/submissions/${id}/`);
  }

  submit(details: NewSubmission): Observable<Submission> {
    const body = new FormData();
    body.set('crop', String(details.crop));
    body.set('description', details.description);
    body.set('image', details.image);
    if (details.region !== null) {
      body.set('region', String(details.region));
    }
    if (details.latitude !== null && details.longitude !== null) {
      body.set('latitude', details.latitude.toFixed(6));
      body.set('longitude', details.longitude.toFixed(6));
    }
    return this.http.post<Submission>(`${API}/submissions/`, body);
  }

  review(id: number, correctedClass: number, notes: string): Observable<Submission> {
    return this.http.post<Submission>(`${API}/submissions/${id}/review/`, {
      corrected_class: correctedClass,
      notes,
    });
  }

  close(id: number): Observable<Submission> {
    return this.http.post<Submission>(`${API}/submissions/${id}/close/`, {});
  }

  rerunModel(id: number): Observable<Submission> {
    return this.http.post<Submission>(`${API}/submissions/${id}/prediction/`, {});
  }

  stats(query: SubmissionQuery = {}): Observable<Stats> {
    return this.http.get<Stats>(`${API}/stats/`, { params: toParams(query) });
  }

  trainingSet(): Observable<Blob> {
    return this.http.get(`${API}/training-set/`, { responseType: 'blob' });
  }

  users(query: { page?: number; search?: string; role?: Role | '' } = {}): Observable<Page<ManagedUser>> {
    return this.http.get<Page<ManagedUser>>(`${API}/users/`, { params: toParams(query) });
  }

  updateUser(id: number, changes: Partial<Pick<ManagedUser, 'role' | 'is_active'>>): Observable<ManagedUser> {
    return this.http.patch<ManagedUser>(`${API}/users/${id}/`, changes);
  }

  auditLog(
    query: { page?: number; search?: string; content_type__model?: string } = {},
  ): Observable<Page<AuditEntry>> {
    return this.http.get<Page<AuditEntry>>(`${API}/audit-log/`, { params: toParams(query) });
  }
}
