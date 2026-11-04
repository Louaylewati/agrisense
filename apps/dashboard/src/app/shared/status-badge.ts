import { Component, computed, input } from '@angular/core';
import { STATUS_LABELS, SubmissionStatus } from '../api.service';

@Component({
  selector: 'app-status-badge',
  standalone: true,
  template: '<span [class]="\'status-badge \' + status()">{{ label() }}</span>',
})
export class StatusBadge {
  readonly status = input.required<SubmissionStatus>();
  protected readonly label = computed(() => STATUS_LABELS[this.status()]);
}
