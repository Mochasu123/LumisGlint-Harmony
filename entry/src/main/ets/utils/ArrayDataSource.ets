/**
 * Minimal IDataSource for LazyForEach: only visible (+cachedCount) items are built,
 * which keeps large galleries / viewers from creating every node (and firing every
 * image request) up front.
 */
export class ArrayDataSource<T> implements IDataSource {
  private items: T[] = [];
  private listeners: DataChangeListener[] = [];

  constructor(initial?: T[]) {
    if (initial) {
      this.items = initial;
    }
  }

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): T {
    return this.items[index];
  }

  getAll(): T[] {
    return this.items;
  }

  /** Replace all data and let LazyForEach diff by key (unchanged keys are kept). */
  setData(next: T[]): void {
    this.items = next;
    for (let i = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const pos = this.listeners.indexOf(listener);
    if (pos >= 0) {
      this.listeners.splice(pos, 1);
    }
  }
}
