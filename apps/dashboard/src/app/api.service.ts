import { HttpClient, HttpParams } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable, filter, switchMap, take, takeWhile, timer } from 'rxjs';
import { Role } from './auth.service';
import { translate } from './i18n/i18n';

const API = '/api';

export type SubmissionStatus = 'submitted' | 'diagnosed' | 'reviewed' | 'closed';

export const STATUS_LABELS: Record<SubmissionStatus, string> = {
  submitted: translate('status.submitted'),
  diagnosed: translate('status.diagnosed'),
  reviewed: translate('status.reviewed'),
  closed: translate('status.closed'),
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

export interface Message {
  id: number;
  submission: number;
  sender: number;
  sender_name: string;
  sender_role: Role;
  body: string;
  created_at: string;
}

export interface NewSubmission {
  crop: number;
  region: number | null;
  description: string;
  latitude: number | null;
  longitude: number | null;
  image: File;
}

/** The fields a farmer may change while the submission still waits for the model. */
export interface SubmissionChanges {
  crop?: number;
  region?: number | null;
  description?: string;
}

export type ReferenceKind = 'crops' | 'regions' | 'diseases';
export type ReferenceItem<K extends ReferenceKind> = K extends 'crops' ? Crop : K extends 'regions' ? Region : Disease;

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

export interface MapPoint {
  id: number;
  latitude: number;
  longitude: number;
  status: SubmissionStatus;
  /** Verified label when reviewed, otherwise the model's prediction; null before diagnosis. */
  label: string | null;
  verified: boolean;
  confidence: number | null;
  crop_name: string;
  region_name: string | null;
  submitted_at: string;
}

export interface MapData {
  points: MapPoint[];
  total: number;
  truncated: boolean;
}

export interface ClassMetrics {
  label: string;
  support: number;
  predicted: number;
  precision: number | null;
  recall: number | null;
  f1: number | null;
}

export interface ModelPerformance {
  reviewed: number;
  accuracy: number | null;
  macro_f1: number | null;
  classes: string[];
  /** Rows are the verified label, columns the model's prediction, in `classes` order. */
  matrix: number[][];
  per_class: ClassMetrics[];
  by_model_version: { model_version: string; reviewed: number; agreement: number | null }[];
  by_confidence: { band: string; reviewed: number; agreement: number | null }[];
  weekly: { week_start: string; reviewed: number; agreement: number | null }[];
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

/** The background worker has not diagnosed it yet and has not reported a failure. */
export function awaitingModel(submission: Submission): boolean {
  return submission.status === 'submitted' && !submission.prediction_error;
}

const POLL_INTERVAL_MS = 2000;
const POLL_ATTEMPTS = 60;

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

  /** Creates (no id) or updates (with id) a crop, region or disease. Admins only. */
  saveReference<K extends ReferenceKind>(
    kind: K,
    item: Omit<ReferenceItem<K>, 'id'>,
    id?: number,
  ): Observable<ReferenceItem<K>> {
    return id === undefined
      ? this.http.post<ReferenceItem<K>>(`${API}/${kind}/`, item)
      : this.http.put<ReferenceItem<K>>(`${API}/${kind}/${id}/`, item);
  }

  /** Fails with 409 while the item is still used by a submission (business rule 7). */
  deleteReference(kind: ReferenceKind, id: number): Observable<void> {
    return this.http.delete<void>(`${API}/${kind}/${id}/`);
  }

  submissions(query: SubmissionQuery = {}): Observable<Page<Submission>> {
    return this.http.get<Page<Submission>>(`${API}/submissions/`, { params: toParams(query) });
  }

  submission(id: number): Observable<Submission> {
    return this.http.get<Submission>(`${API}/submissions/${id}/`);
  }

  /**
   * Re-reads a submission every two seconds while the worker is still diagnosing it and
   * emits it once it is diagnosed or failed. Gives up silently after two minutes.
   */
  watchDiagnosis(submission: Submission): Observable<Submission> {
    if (!awaitingModel(submission)) {
      return new Observable((subscriber) => subscriber.complete());
    }
    return timer(POLL_INTERVAL_MS, POLL_INTERVAL_MS).pipe(
      take(POLL_ATTEMPTS),
      switchMap(() => this.submission(submission.id)),
      takeWhile((latest) => awaitingModel(latest), true),
      filter((latest) => !awaitingModel(latest)),
    );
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

  /** Business rule 8: only the owner, and only while the submission is still `submitted`. */
  updateSubmission(id: number, changes: SubmissionChanges): Observable<Submission> {
    return this.http.patch<Submission>(`${API}/submissions/${id}/`, changes);
  }

  /** The owner while it is still `submitted`, or an admin at any time. */
  deleteSubmission(id: number): Observable<void> {
    return this.http.delete<void>(`${API}/submissions/${id}/`);
  }

  /** A submission's chat thread, oldest first; with `after`, only messages newer than that id. */
  messages(submissionId: number, after?: number): Observable<Message[]> {
    return this.http.get<Message[]>(`${API}/submissions/${submissionId}/messages/`, {
      params: toParams({ after }),
    });
  }

  sendMessage(submissionId: number, body: string): Observable<Message> {
    return this.http.post<Message>(`${API}/submissions/${submissionId}/messages/`, { body });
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

  mapPoints(query: SubmissionQuery = {}): Observable<MapData> {
    return this.http.get<MapData>(`${API}/map/`, { params: toParams(query) });
  }

  modelPerformance(query: SubmissionQuery = {}): Observable<ModelPerformance> {
    return this.http.get<ModelPerformance>(`${API}/model-performance/`, { params: toParams(query) });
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
