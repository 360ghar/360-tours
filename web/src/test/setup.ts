import '@testing-library/jest-dom';
import { cleanup } from '@testing-library/react';
import { transferableAbortController } from 'node:util';
import { afterEach, vi } from 'vitest';

// Cleanup after each test
afterEach(() => {
  cleanup();
});

// React Router creates a Node Request. Use the matching Node AbortSignal
// constructor so jsdom navigation signals are accepted by that Request.
const nodeAbortController = transferableAbortController().constructor;
const nodeAbortSignal = transferableAbortController().signal.constructor;
Object.defineProperty(globalThis, 'AbortController', {
  configurable: true,
  value: nodeAbortController,
});
Object.defineProperty(globalThis, 'AbortSignal', {
  configurable: true,
  value: nodeAbortSignal,
});

// Mock localStorage/sessionStorage (Vitest/JSDOM can be configured without full webstorage)
function createStorageMock() {
  let store: Record<string, string> = {};

  return {
    getItem: vi.fn((key: string) => (key in store ? store[key] : null)),
    setItem: vi.fn((key: string, value: string) => {
      store[key] = String(value);
    }),
    removeItem: vi.fn((key: string) => {
      delete store[key];
    }),
    clear: vi.fn(() => {
      store = {};
    }),
    key: vi.fn((index: number) => Object.keys(store)[index] ?? null),
    get length() {
      return Object.keys(store).length;
    },
  };
}

const localStorageMock = createStorageMock();
const sessionStorageMock = createStorageMock();

Object.defineProperty(window, 'localStorage', {
  value: localStorageMock,
  writable: true,
});

Object.defineProperty(window, 'sessionStorage', {
  value: sessionStorageMock,
  writable: true,
});

Object.defineProperty(globalThis, 'localStorage', {
  value: localStorageMock,
  writable: true,
});

Object.defineProperty(globalThis, 'sessionStorage', {
  value: sessionStorageMock,
  writable: true,
});

// Mock window.matchMedia
Object.defineProperty(window, 'matchMedia', {
  writable: true,
  value: vi.fn().mockImplementation((query) => ({
    matches: false,
    media: query,
    onchange: null,
    addListener: vi.fn(),
    removeListener: vi.fn(),
    addEventListener: vi.fn(),
    removeEventListener: vi.fn(),
    dispatchEvent: vi.fn(),
  })),
});

// Mock IntersectionObserver
class MockIntersectionObserver {
  observe = vi.fn();
  disconnect = vi.fn();
  unobserve = vi.fn();
}

Object.defineProperty(window, 'IntersectionObserver', {
  writable: true,
  configurable: true,
  value: MockIntersectionObserver,
});

// Mock ResizeObserver
class MockResizeObserver {
  observe = vi.fn();
  disconnect = vi.fn();
  unobserve = vi.fn();
}

Object.defineProperty(window, 'ResizeObserver', {
  writable: true,
  configurable: true,
  value: MockResizeObserver,
});

// Mock scrollTo
Object.defineProperty(window, 'scrollTo', {
  writable: true,
  value: vi.fn(),
});

// jsdom is missing Pointer Capture APIs that Radix Select uses on open.
if (!HTMLElement.prototype.hasPointerCapture) {
  HTMLElement.prototype.hasPointerCapture = () => false;
}
if (!HTMLElement.prototype.setPointerCapture) {
  HTMLElement.prototype.setPointerCapture = () => undefined;
}
if (!HTMLElement.prototype.releasePointerCapture) {
  HTMLElement.prototype.releasePointerCapture = () => undefined;
}
if (!HTMLElement.prototype.scrollIntoView) {
  HTMLElement.prototype.scrollIntoView = () => undefined;
}

// Radix Select and Dialog can request focus synchronously from each other's
// focus handlers. JSDOM dispatches those handlers recursively, which can
// exhaust the stack before a test interaction completes. Preserve the real
// focus implementation while ignoring only a nested request from the same
// event.
const originalFocus = HTMLElement.prototype.focus;
let focusing = false;
Object.defineProperty(HTMLElement.prototype, 'focus', {
  configurable: true,
  value: function focus(this: HTMLElement, options?: FocusOptions) {
    if (focusing) return;
    focusing = true;
    try {
      originalFocus.call(this, options);
    } finally {
      focusing = false;
    }
  },
});

// Mock clipboard API
Object.defineProperty(navigator, 'clipboard', {
  value: {
    writeText: vi.fn().mockResolvedValue(undefined),
    readText: vi.fn().mockResolvedValue(''),
  },
  writable: true,
});
