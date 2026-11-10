import { DatePipe } from '@angular/common';
import { Component, DestroyRef, OnInit, computed, inject, input, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { FormBuilder, ReactiveFormsModule, Validators } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { Observable, finalize } from 'rxjs';
import { ApiService, Disease, STATUS_LABELS, Submission, SubmissionStatus, awaitingModel } from '../api.service';
import { AuthService, authErrorMessage } from '../auth.service';
import { DiagnosisSummary } from '../shared/diagnosis-summary';
import { StatusBadge } from '../shared/status-badge';
import { SubmissionChat } from './submission-chat';
import { NamePipe, TranslatePipe } from '../i18n/translate.pipe';

const STEPS: SubmissionStatus[] = ['submitted', 'diagnosed', 'reviewed', 'closed'];

@Component({
  selector: 'app-submission-detail-page',
  standalone: true,
  imports: [DatePipe, ReactiveFormsModule, RouterLink, DiagnosisSummary, StatusBadge, SubmissionChat, TranslatePipe, NamePipe],
  templateUrl: './submission-detail-page.html',
})
export class SubmissionDetailPage implements OnInit {
  /** Bound from the `:id` route parameter. */
  readonly id = input.required<string>();

  private readonly api = inject(ApiService);
  private readonly auth = inject(AuthService);
  private readonly destroyRef = inject(DestroyRef);
  protected readonly awaitingModel = awaitingModel;
  protected readonly submission = signal<Submission | null>(null);
  protected readonly diseases = signal<Disease[]>([]);
  protected readonly error = signal<string | null>(null);
  protected readonly isBusy = signal(false);
  protected readonly isReviewer = computed(() => this.auth.user()?.role !== 'farmer');
  protected readonly steps = STEPS.map((status) => ({ status, label: STATUS_LABELS[status] }));
  protected readonly stepIndex = computed(() => STEPS.indexOf(this.submission()?.status ?? 'submitted'));
  protected readonly review = inject(FormBuilder).group({
    corrected_class: [null as number | null, Validators.required],
    notes: ['', Validators.maxLength(5000)],
  });

  ngOnInit(): void {
    this.api.submission(Number(this.id())).subscribe({
      next: (submission) => {
        this.show(submission);
        this.api
          .watchDiagnosis(submission)
          .pipe(takeUntilDestroyed(this.destroyRef))
          .subscribe((latest) => this.show(latest));
      },
      error: (error: unknown) => this.error.set(authErrorMessage(error)),
    });
    if (this.isReviewer()) {
      this.api.diseases().subscribe({
        next: (diseases) => {
          this.diseases.set(diseases);
          const submission = this.submission();
          if (submission) {
            this.presetCorrection(submission);
          }
        },
      });
    }
  }

  protected confirmsPrediction(submission: Submission): boolean {
    const selected = this.diseases().find((d) => d.id === this.review.controls.corrected_class.value);
    return selected?.name === submission.diagnosis?.predicted_class;
  }

  protected submitReview(submission: Submission): void {
    const { corrected_class, notes } = this.review.getRawValue();
    if (corrected_class === null) {
      return;
    }
    this.run(this.api.review(submission.id, corrected_class, (notes ?? '').trim()));
  }

  protected close(submission: Submission): void {
    this.run(this.api.close(submission.id));
  }

  protected rerun(submission: Submission): void {
    this.run(this.api.rerunModel(submission.id));
  }

  protected mapUrl(submission: Submission): string {
    return `https://www.openstreetmap.org/?mlat=${submission.latitude}&mlon=${submission.longitude}#map=15/${submission.latitude}/${submission.longitude}`;
  }

  private run(request: Observable<Submission>): void {
    if (this.isBusy()) {
      return;
    }
    this.isBusy.set(true);
    this.error.set(null);
    request.pipe(finalize(() => this.isBusy.set(false))).subscribe({
      next: (updated) => this.show(updated),
      error: (error: unknown) => this.error.set(authErrorMessage(error)),
    });
  }

  private show(submission: Submission): void {
    this.submission.set(submission);
    this.presetCorrection(submission);
  }

  /** Start the review form on the model's own answer, so confirming is one click. */
  private presetCorrection(submission: Submission): void {
    const predicted = this.diseases().find((d) => d.name === submission.diagnosis?.predicted_class);
    if (predicted && this.review.controls.corrected_class.value === null) {
      this.review.controls.corrected_class.setValue(predicted.id);
    }
  }
}
