import { Component, computed, input, output } from '@angular/core';
import { TranslatePipe } from '../i18n/translate.pipe';

export const PAGE_SIZE = 20;

@Component({
  selector: 'app-pager',
  standalone: true,
  imports: [TranslatePipe],
  template: `
    @if (pages() > 1) {
      <nav class="pager" [attr.aria-label]="'pager.label' | t">
        <button class="secondary-button" type="button" [disabled]="page() <= 1" (click)="pageChange.emit(page() - 1)"><span class="back-arrow" aria-hidden="true">←</span> {{ 'pager.previous' | t }}</button>
        <span>{{ 'pager.status' | t: { page: page(), pages: pages(), count: count() } }}</span>
        <button class="secondary-button" type="button" [disabled]="page() >= pages()" (click)="pageChange.emit(page() + 1)">{{ 'pager.next' | t }} <span class="forward-arrow" aria-hidden="true">→</span></button>
      </nav>
    }
  `,
})
export class Pager {
  readonly page = input.required<number>();
  readonly count = input.required<number>();
  readonly pageChange = output<number>();
  protected readonly pages = computed(() => Math.max(1, Math.ceil(this.count() / PAGE_SIZE)));
}
