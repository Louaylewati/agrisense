import { registerLocaleData } from '@angular/common';
import localeArTn from '@angular/common/locales/ar-TN';
import { bootstrapApplication } from '@angular/platform-browser';
import { appConfig } from './app/app.config';
import { App } from './app/app';
import { DIR, LANG } from './app/i18n/i18n';

registerLocaleData(localeArTn);
document.documentElement.lang = LANG;
document.documentElement.dir = DIR;

bootstrapApplication(App, appConfig)
  .catch((err) => console.error(err));
