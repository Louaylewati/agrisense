import { Component } from '@angular/core';
import { RouterOutlet } from '@angular/router';
import { Navbar } from '../shared/navbar/navbar';

@Component({
  selector: 'app-layout',
  standalone: true,
  imports: [Navbar, RouterOutlet],
  template: '<app-navbar /><main class="page-shell"><router-outlet /></main>',
})
export class AppLayout {}
