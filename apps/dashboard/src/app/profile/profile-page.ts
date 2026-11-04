import { Component, inject } from '@angular/core';
import { AuthService, Role } from '../auth.service';
import { translate } from '../i18n/i18n';
import { RolePipe, TranslatePipe } from '../i18n/translate.pipe';

@Component({
  selector: 'app-profile-page',
  standalone: true,
  imports: [TranslatePipe, RolePipe],
  templateUrl: './profile-page.html',
})
export class ProfilePage {
  protected readonly auth = inject(AuthService);
  protected readonly abilities: Record<Role, string> = {
    farmer: translate('profile.abilityFarmer'),
    agronomist: translate('profile.abilityAgronomist'),
    admin: translate('profile.abilityAdmin'),
  };
}
