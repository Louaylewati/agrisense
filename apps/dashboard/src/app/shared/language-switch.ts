import { Component } from '@angular/core';
import { LANG, Lang, setLanguage } from '../i18n/i18n';

/** Offers the other language, named in that language so a reader of it can find it. */
@Component({
  selector: 'app-language-switch',
  standalone: true,
  template: `
    <button class="language-switch" type="button" [attr.lang]="other.lang" (click)="switch()">
      {{ other.label }}
    </button>
  `,
})
export class LanguageSwitch {
  protected readonly other: { lang: Lang; label: string } =
    LANG === 'ar' ? { lang: 'en', label: 'English' } : { lang: 'ar', label: 'العربية' };

  protected switch(): void {
    setLanguage(this.other.lang);
  }
}
