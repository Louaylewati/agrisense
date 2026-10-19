import { Component, computed, input, output } from '@angular/core';

export const PAGE_SIZE = 20;

@Component({
  selector: 'app-pager',
  standalone: true,
  template: `
    @if (pages() > 1) {
      <nav class="pager" aria-label="Pagination">
        <button class="secondary-button" type="button" [disabled]="page() <= 1" (click)="pageChange.emit(page() - 1)">← Previous</button>
        <span>Page {{ page() }} of {{ pages() }} · {{ count() }} total</span>
        <button class="secondary-button" type="button" [disabled]="page() >= pages()" (click)="pageChange.emit(page() + 1)">Next →</button>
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
