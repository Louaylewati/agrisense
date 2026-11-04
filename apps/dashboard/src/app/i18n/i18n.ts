import { ar } from './ar';
import { en } from './en';

export type Lang = 'en' | 'ar';

/** A message, or plural forms chosen with Intl.PluralRules (`{count}` picks the form). */
export type Message = string | ({ other: string } & Partial<Record<Intl.LDMLPluralRule, string>>);
export type MessageKey = keyof typeof en;
export type MessageParams = Record<string, string | number>;

const STORAGE_KEY = 'agrisense.lang';
const DICTIONARIES: Record<Lang, Record<MessageKey, Message>> = { en, ar };

/** Angular and Intl locale per language; Tunisian Arabic keeps Western digits. */
export const LOCALES: Record<Lang, string> = { en: 'en-US', ar: 'ar-TN' };

function detectLang(): Lang {
  try {
    const saved = localStorage.getItem(STORAGE_KEY);
    if (saved === 'en' || saved === 'ar') {
      return saved;
    }
  } catch {
    // Storage blocked: fall through to the browser language.
  }
  return navigator.language?.toLowerCase().startsWith('ar') ? 'ar' : 'en';
}

/**
 * The language is fixed for the life of the page: switching saves the choice and reloads, so
 * Angular's LOCALE_ID, date and number pipes, and the charts all follow it without re-rendering.
 */
export const LANG: Lang = detectLang();
export const LOCALE = LOCALES[LANG];
export const DIR: 'ltr' | 'rtl' = LANG === 'ar' ? 'rtl' : 'ltr';

export function setLanguage(lang: Lang): void {
  if (lang === LANG) {
    return;
  }
  try {
    localStorage.setItem(STORAGE_KEY, lang);
  } catch {
    return;
  }
  location.reload();
}

const pluralRules = new Intl.PluralRules(LOCALE);
const numberFormat = new Intl.NumberFormat(LOCALE);

export function translate(key: MessageKey, params?: MessageParams): string {
  const message = DICTIONARIES[LANG][key] ?? en[key];
  let text: string;
  if (typeof message === 'string') {
    text = message;
  } else {
    const count = Number(params?.['count'] ?? 0);
    text = message[pluralRules.select(count)] ?? message.other;
  }
  if (!params) {
    return text;
  }
  return text.replace(/\{(\w+)\}/g, (match, name: string) => {
    const value = params[name];
    if (value === undefined) {
      return match;
    }
    return typeof value === 'number' ? numberFormat.format(value) : value;
  });
}

/** Crop and disease names come from the database in English; known ones are translated. */
export function translateName(name: string | null | undefined): string {
  if (!name) {
    return '';
  }
  const key = `name.${name}` as MessageKey;
  return key in en ? translate(key) : name;
}

const ROLE_KEYS: Record<string, MessageKey> = {
  farmer: 'role.farmer',
  agronomist: 'role.agronomist',
  admin: 'role.admin',
};

export function translateRole(role: string): string {
  return ROLE_KEYS[role] ? translate(ROLE_KEYS[role]) : role;
}
