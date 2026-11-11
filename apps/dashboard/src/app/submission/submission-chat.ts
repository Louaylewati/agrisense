import { DatePipe } from '@angular/common';
import {
  Component,
  DestroyRef,
  ElementRef,
  Injector,
  OnInit,
  afterNextRender,
  computed,
  inject,
  input,
  signal,
  viewChild,
} from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { FormControl, ReactiveFormsModule, Validators } from '@angular/forms';
import { EMPTY, catchError, exhaustMap, finalize, timer } from 'rxjs';
import { ApiService, Message } from '../api.service';
import { AuthService, authErrorMessage } from '../auth.service';
import { RolePipe, TranslatePipe } from '../i18n/translate.pipe';

/** New messages are fetched this often while the page is open. */
const CHAT_POLL_MS = 5000;
const MAX_LENGTH = 2000;

/** The conversation between the farmer and the agronomists about one submission. */
@Component({
  selector: 'app-submission-chat',
  standalone: true,
  imports: [DatePipe, ReactiveFormsModule, RolePipe, TranslatePipe],
  template: `
    <section class="panel chat-panel" [attr.aria-label]="'chat.title' | t">
      <h2>{{ 'chat.title' | t }}</h2>
      <p class="chat-intro">{{ (isFarmer() ? 'chat.introFarmer' : 'chat.introAgronomist') | t }}</p>

      <ol class="chat-thread" #thread aria-live="polite">
        @for (message of messages(); track message.id) {
          <li class="chat-message" [class.mine]="message.sender === myId()">
            <span class="chat-meta">
              <strong>{{ message.sender === myId() ? ('chat.you' | t) : message.sender_name }}</strong>
              @if (message.sender_role !== 'farmer') { <span class="chat-role">{{ message.sender_role | role }}</span> }
              <time [attr.datetime]="message.created_at">{{ message.created_at | date: 'short' }}</time>
            </span>
            <p>{{ message.body }}</p>
          </li>
        } @empty {
          @if (loaded()) { <li class="empty-state">{{ 'chat.empty' | t }}</li> }
        }
      </ol>

      @if (error(); as message) { <div class="form-alert" role="alert">{{ message }}</div> }

      @if (closed()) {
        <p class="pending-note">{{ 'chat.closed' | t }}</p>
      } @else {
        <!-- A plain (submit): (ngSubmit) needs NgForm, and this form has only a standalone control. -->
        <form class="chat-form" (submit)="$event.preventDefault(); send()">
          <label class="field">
            <textarea
              [formControl]="draft"
              [attr.aria-label]="'chat.label' | t"
              rows="2"
              [attr.maxlength]="maxLength"
              [placeholder]="'chat.placeholder' | t"
              (keydown.enter)="sendOnEnter($event)"
            ></textarea>
          </label>
          <button class="primary-button" type="submit" [disabled]="isSending() || !canSend()">
            {{ (isSending() ? 'chat.sending' : 'chat.send') | t }}
          </button>
        </form>
      }
    </section>
  `,
})
export class SubmissionChat implements OnInit {
  readonly submissionId = input.required<number>();
  /** Closed cases are archived: the thread stays readable but nobody can post. */
  readonly closed = input(false);

  private readonly api = inject(ApiService);
  private readonly auth = inject(AuthService);
  private readonly destroyRef = inject(DestroyRef);
  private readonly injector = inject(Injector);
  private readonly thread = viewChild<ElementRef<HTMLElement>>('thread');

  protected readonly maxLength = MAX_LENGTH;
  protected readonly messages = signal<Message[]>([]);
  protected readonly loaded = signal(false);
  protected readonly isSending = signal(false);
  protected readonly error = signal<string | null>(null);
  protected readonly myId = computed(() => this.auth.user()?.id);
  protected readonly isFarmer = computed(() => this.auth.user()?.role === 'farmer');
  protected readonly draft = new FormControl('', {
    nonNullable: true,
    validators: [Validators.required, Validators.maxLength(MAX_LENGTH)],
  });
  private readonly draftText = signal('');
  protected readonly canSend = computed(() => this.draftText().trim().length > 0);

  ngOnInit(): void {
    this.draft.valueChanges
      .pipe(takeUntilDestroyed(this.destroyRef))
      .subscribe((value) => this.draftText.set(value));

    // The first tick loads the thread; later ticks only ask for newer messages. A slow request
    // is never overlapped by the next one, and a failed poll is retried on the next tick.
    timer(0, CHAT_POLL_MS)
      .pipe(
        exhaustMap(() =>
          this.api.messages(this.submissionId(), this.lastId()).pipe(catchError(() => EMPTY)),
        ),
        takeUntilDestroyed(this.destroyRef),
      )
      .subscribe((incoming) => {
        this.loaded.set(true);
        this.append(incoming);
      });
  }

  protected sendOnEnter(event: Event): void {
    const key = event as KeyboardEvent;
    if (!key.shiftKey && !key.isComposing) {
      event.preventDefault();
      this.send();
    }
  }

  protected send(): void {
    const body = this.draft.value.trim();
    if (!body || this.isSending()) {
      return;
    }
    this.isSending.set(true);
    this.error.set(null);
    this.api
      .sendMessage(this.submissionId(), body)
      .pipe(finalize(() => this.isSending.set(false)))
      .subscribe({
        next: (message) => {
          this.draft.reset();
          this.append([message]);
        },
        error: (error: unknown) => this.error.set(authErrorMessage(error)),
      });
  }

  private lastId(): number | undefined {
    const messages = this.messages();
    return messages.length ? messages[messages.length - 1].id : undefined;
  }

  /** Adds messages the thread does not have yet and scrolls to the newest. */
  private append(incoming: Message[]): void {
    const known = new Set(this.messages().map((message) => message.id));
    const fresh = incoming.filter((message) => !known.has(message.id));
    if (!fresh.length) {
      return;
    }
    this.messages.update((messages) => [...messages, ...fresh].sort((a, b) => a.id - b.id));
    afterNextRender(
      () => {
        const element = this.thread()?.nativeElement;
        if (element) {
          element.scrollTop = element.scrollHeight;
        }
      },
      { injector: this.injector },
    );
  }
}
