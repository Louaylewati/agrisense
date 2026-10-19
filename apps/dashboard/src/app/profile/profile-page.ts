import { Component, inject } from '@angular/core';
import { AuthService, Role } from '../auth.service';

@Component({
  selector: 'app-profile-page',
  standalone: true,
  imports: [],
  templateUrl: './profile-page.html',
})
export class ProfilePage {
  protected readonly auth = inject(AuthService);
  protected readonly abilities: Record<Role, string> = {
    farmer: 'Submit leaf photos and follow your own diagnoses.',
    agronomist: 'Review every submission, confirm or correct diagnoses, and view trends.',
    admin: 'Everything an agronomist can, plus manage users and read the audit log.',
  };
}
