import { Pipe, PipeTransform } from '@angular/core';
import { MessageKey, MessageParams, translate, translateName, translateRole } from './i18n';

/** `{{ 'nav.dashboard' | t }}` or `{{ 'map.total' | t: { count: n } }}`. */
@Pipe({ name: 't', standalone: true })
export class TranslatePipe implements PipeTransform {
  transform(key: MessageKey, params?: MessageParams): string {
    return translate(key, params);
  }
}

/** `{{ crop.name | name }}`: translates seeded crop and disease names, passes others through. */
@Pipe({ name: 'name', standalone: true })
export class NamePipe implements PipeTransform {
  transform(name: string | null | undefined): string {
    return translateName(name);
  }
}

/** `{{ user.role | role }}`: "Farmer", "Agronomist" or "Admin" in the current language. */
@Pipe({ name: 'role', standalone: true })
export class RolePipe implements PipeTransform {
  transform(role: string): string {
    return translateRole(role);
  }
}
