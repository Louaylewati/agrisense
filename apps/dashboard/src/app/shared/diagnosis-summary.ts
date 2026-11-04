import { DecimalPipe } from '@angular/common';
import { Component, computed, input } from '@angular/core';
import { Submission } from '../api.service';
import { NamePipe, TranslatePipe } from '../i18n/translate.pipe';

/** Model output, class scores, advice and (when present) the agronomist's verdict. */
@Component({
  selector: 'app-diagnosis-summary',
  standalone: true,
  imports: [DecimalPipe, NamePipe, TranslatePipe],
  template: `
    @if (submission().diagnosis; as diagnosis) {
      <div class="prediction-result">
        <span class="eyebrow">{{ 'diagnosis.modelPrediction' | t }}</span>
        <strong>{{ diagnosis.predicted_class | name }}</strong>
        <span [class.low-confidence]="diagnosis.confidence < lowConfidence">
          {{ 'diagnosis.confidence' | t: { value: (diagnosis.confidence * 100 | number: '1.0-1') ?? '' } }}
          @if (diagnosis.confidence < lowConfidence) { · {{ 'diagnosis.lowConfidence' | t }} }
        </span>
        @if (scores().length) {
          <ul class="score-bars" [attr.aria-label]="'diagnosis.classScores' | t">
            @for (score of scores(); track score.label) {
              <li>
                <span>{{ score.label | name }}</span>
                <span class="score-track"><span class="score-fill" [style.width.%]="score.value * 100"></span></span>
                <span>{{ score.value * 100 | number: '1.0-1' }}%</span>
              </li>
            }
          </ul>
        }
        @if (diagnosis.advice) { <p>{{ diagnosis.advice }}</p> }
        <small>{{ 'diagnosis.model' | t: { version: diagnosis.model_version } }}@if (diagnosis.inference_ms !== null) { · {{ 'diagnosis.ms' | t: { value: (diagnosis.inference_ms | number: '1.0-0') ?? '' } }} }</small>
      </div>
      @if (diagnosis.correction; as correction) {
        <div class="admin-feedback">
          <strong>
            @if (correction.confirms_prediction) {
              {{ 'diagnosis.confirmedBy' | t: { name: correction.agronomist_name } }}
            } @else {
              {{ 'diagnosis.correctedBy' | t: { label: (correction.corrected_class_name | name), name: correction.agronomist_name } }}
            }
          </strong>
          @if (correction.notes) { <p>{{ correction.notes }}</p> }
        </div>
      }
    } @else {
      <p class="pending-note">
        {{ submission().prediction_error || ('diagnosis.analysing' | t) }}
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
