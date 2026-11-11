import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { Observable, finalize } from 'rxjs';
import { ApiService, Crop, Disease, ReferenceKind, Region } from '../api.service';
import { authErrorMessage } from '../auth.service';
import { MessageKey, translate, translateName } from '../i18n/i18n';
import { NamePipe, TranslatePipe } from '../i18n/translate.pipe';

type Item = Crop | Region | Disease;

/** Every field any of the three kinds uses; each kind sends only its own. */
interface Draft {
  name: string;
  category: string;
  country: string;
  advice: string;
  crops: number[];
}

const EMPTY_DRAFT: Draft = { name: '', category: '', country: '', advice: '', crops: [] };

export const KINDS: { kind: ReferenceKind; label: MessageKey }[] = [
  { kind: 'crops', label: 'ref.crops' },
  { kind: 'regions', label: 'ref.regions' },
  { kind: 'diseases', label: 'ref.diseases' },
];

/** Admin CRUD on the reference entities: crops, regions and diseases (Disease ↔ Crop is N-N). */
@Component({
  selector: 'app-reference-data-page',
  standalone: true,
  imports: [FormsModule, TranslatePipe, NamePipe],
  templateUrl: './reference-data-page.html',
})
export class ReferenceDataPage implements OnInit {
  private readonly api = inject(ApiService);
  protected readonly kinds = KINDS;
  protected readonly kind = signal<ReferenceKind>('crops');
  protected readonly crops = signal<Crop[]>([]);
  protected readonly regions = signal<Region[]>([]);
  protected readonly diseases = signal<Disease[]>([]);
  protected readonly items = computed<Item[]>(() => this.listFor(this.kind())());
  protected readonly draft = signal<Draft>({ ...EMPTY_DRAFT });
  protected readonly editingId = signal<number | null>(null);
  protected readonly deletingId = signal<number | null>(null);
  protected readonly isLoading = signal(true);
  protected readonly isBusy = signal(false);
  protected readonly error = signal<string | null>(null);
  protected readonly notice = signal<string | null>(null);

  ngOnInit(): void {
    this.reloadAll();
  }

  protected select(kind: ReferenceKind): void {
    this.kind.set(kind);
    this.resetForm();
    this.error.set(null);
    this.notice.set(null);
  }

  protected setField<K extends keyof Draft>(field: K, value: Draft[K]): void {
    this.draft.update((draft) => ({ ...draft, [field]: value }));
  }

  protected toggleCrop(cropId: number, checked: boolean): void {
    this.draft.update((draft) => ({
      ...draft,
      crops: checked ? [...draft.crops, cropId] : draft.crops.filter((id) => id !== cropId),
    }));
  }

  protected edit(item: Item): void {
    this.deletingId.set(null);
    this.editingId.set(item.id);
    this.draft.set({
      ...EMPTY_DRAFT,
      name: item.name,
      category: 'category' in item ? item.category : '',
      country: 'country' in item ? item.country : '',
      advice: 'advice' in item ? item.advice : '',
      crops: 'crops' in item ? [...item.crops] : [],
    });
    this.notice.set(null);
  }

  protected resetForm(): void {
    this.editingId.set(null);
    this.deletingId.set(null);
    this.draft.set({ ...EMPTY_DRAFT });
  }

  protected save(): void {
    const draft = this.draft();
    if (!draft.name.trim()) {
      this.error.set(translate('ref.nameRequired'));
      return;
    }
    const kind = this.kind();
    const id = this.editingId() ?? undefined;
    const name = draft.name.trim();
    const body =
      kind === 'crops'
        ? { name, category: draft.category.trim() }
        : kind === 'regions'
          ? { name, country: draft.country.trim() }
          : { name, advice: draft.advice.trim(), crops: draft.crops };
    this.run(this.api.saveReference(kind, body as never, id), () => {
      this.notice.set(translate('ref.saved', { name }));
      this.resetForm();
    });
  }

  protected remove(item: Item): void {
    this.run(this.api.deleteReference(this.kind(), item.id), () => {
      this.notice.set(translate('ref.deleted', { name: translateName(item.name) }));
      if (this.editingId() === item.id) {
        this.resetForm();
      }
      this.deletingId.set(null);
    });
  }

  protected cropNames(disease: Disease): string {
    const byId = new Map(this.crops().map((crop) => [crop.id, crop.name]));
    return disease.crops.map((id) => translateName(byId.get(id) ?? `#${id}`)).join(', ');
  }

  protected asCrop(item: Item): Crop {
    return item as Crop;
  }

  protected asRegion(item: Item): Region {
    return item as Region;
  }

  protected asDisease(item: Item): Disease {
    return item as Disease;
  }

  private listFor(kind: ReferenceKind) {
    return kind === 'crops' ? this.crops : kind === 'regions' ? this.regions : this.diseases;
  }

  private run(request: Observable<unknown>, done: () => void): void {
    if (this.isBusy()) {
      return;
    }
    this.isBusy.set(true);
    this.error.set(null);
    this.notice.set(null);
    request.pipe(finalize(() => this.isBusy.set(false))).subscribe({
      next: () => {
        done();
        this.reloadAll();
      },
      error: (error: unknown) => {
        this.deletingId.set(null);
        this.error.set(authErrorMessage(error));
      },
    });
  }

  /** Reloads all three lists: a disease shows crop names, so a crop edit changes that tab too. */
  private reloadAll(): void {
    this.isLoading.set(true);
    let pending = 3;
    const settle = () => {
      pending -= 1;
      if (pending === 0) {
        this.isLoading.set(false);
      }
    };
    const onError = (error: unknown) => {
      this.error.set(authErrorMessage(error));
      settle();
    };
    this.api.crops().subscribe({ next: (items) => (this.crops.set(items), settle()), error: onError });
    this.api.regions().subscribe({ next: (items) => (this.regions.set(items), settle()), error: onError });
    this.api.diseases().subscribe({ next: (items) => (this.diseases.set(items), settle()), error: onError });
  }
}
