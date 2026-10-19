import { DecimalPipe } from '@angular/common';
import { Component, computed, input } from '@angular/core';
import { Submission } from '../api.service';

/** Model output, class scores, advice and (when present) the agronomist's verdict. */
@Component({
  selector: 'app-diagnosis-summary',
  standalone: true,
  imports: [DecimalPipe],
  template: `
    @if (submission().diagnosis; as diagnosis) {
      <div class="prediction-result">
        <span class="eyebrow">MODEL PREDICTION</span>
        <strong>{{ diagnosis.predicted_class }}</strong>
        <span [class.low-confidence]="diagnosis.confidence < lowConfidence">
          {{ diagnosis.confidence * 100 | number: '1.0-1' }}% confidence
          @if (diagnosis.confidence < lowConfidence) { · low, check carefully }
        </span>
        @if (scores().length) {
          <ul class="score-bars" aria-label="Class scores">
            @for (score of scores(); track score.label) {
              <li>
                <span>{{ score.label }}</span>
                <span class="score-track"><span class="score-fill" [style.width.%]="score.value * 100"></span></span>
                <span>{{ score.value * 100 | number: '1.0-1' }}%</span>
              </li>
            }
          </ul>
        }
        @if (diagnosis.advice) { <p>{{ diagnosis.advice }}</p> }
        <small>Model {{ diagnosis.model_version }}@if (diagnosis.inference_ms !== null) { · {{ diagnosis.inference_ms | number: '1.0-0' }} ms }</small>
      </div>
      @if (diagnosis.correction; as correction) {
        <div class="admin-feedback">
          <strong>
            @if (correction.confirms_prediction) {
              Confirmed by {{ correction.agronomist_name }}
            } @else {
              Corrected to {{ correction.corrected_class_name }} by {{ correction.agronomist_name }}
            }
          </strong>
          @if (correction.notes) { <p>{{ correction.notes }}</p> }
        </div>
      }
    } @else {
      <p class="pending-note">
        {{ submission().prediction_error || 'The model has not produced a diagnosis for this photo yet.' }}
      </p>
    }
  `,
})
export class DiagnosisSummary {
  readonly submission = input.required<Submission>();
  protected readonly lowConfidence = 0.6;
  protected readonly scores = computed(() =>
    Object.entries(this.submission().diagnosis?.scores ?? {})
      .map(([label, value]) => ({ label, value }))
      .sort((a, b) => b.value - a.value),
  );
}
