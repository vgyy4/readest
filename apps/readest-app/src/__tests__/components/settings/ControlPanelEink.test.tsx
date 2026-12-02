import { describe, it, expect, vi, afterEach } from 'vitest';
import { render, cleanup, screen, fireEvent } from '@testing-library/react';

/**
 * Scrolled mode is supported for fixed-layout books: the view menu's Zoom Mode
 * row turns it on (vertical / horizontal scrolling, Webtoon Mode forces it),
 * and the renderer has a whole scrolled-FXL path behind it (#4795 preload
 * scheduler, #4817 pinch-zoom). Settings > Behavior > Scroll kept the original
 * `disabled={bookData?.isFixedLayout}` from before that support landed, so the
 * one place a reader looks for the toggle was the one place it was dead.
 */

const currentIsFixedLayout = false;

vi.mock('@/context/EnvContext', () => ({
  useEnv: () => ({ envConfig: {}, appService: { isMobileApp: true, isAndroidApp: true } }),
}));

vi.mock('@/hooks/useTranslation', () => ({
  useTranslation: () => (s: string) => s,
}));

const stubView = {
  renderer: {
    setAttribute: vi.fn(),
    removeAttribute: vi.fn(),
    hasAttribute: () => false,
    setStyles: vi.fn(),
  },
};

vi.mock('@/store/readerStore', () => ({
  useReaderStore: () => ({
    getView: () => stubView,
    getViews: () => [],
    getViewSettings: () => ({
      scrolled: false,
      noContinuousScroll: false,
      isEink: false,
      isColorEink: false,
    }),
    recreateViewer: vi.fn(),
  }),
}));

vi.mock('@/store/bookDataStore', () => ({
  useBookDataStore: () => ({
    getBookData: () => ({ isFixedLayout: currentIsFixedLayout, book: { format: 'PDF' } }),
  }),
}));

vi.mock('@/store/settingsStore', () => ({
  useSettingsStore: () => ({ settings: { globalViewSettings: {} } }),
}));

vi.mock('@/hooks/useResetSettings', () => ({
  useResetViewSettings: () => vi.fn(),
}));

vi.mock('@/hooks/useEinkMode', () => ({
  useEinkMode: () => ({ applyEinkMode: vi.fn() }),
}));

vi.mock('@/helpers/settings', () => ({
  saveViewSettings: vi.fn(),
  saveSysSettings: vi.fn(),
}));

vi.mock('@/services/environment', () => ({
  isTauriAppPlatform: () => false,
}));

vi.mock('@/utils/share', () => ({
  canShareText: () => true,
}));

vi.mock('@/utils/telemetry', () => ({
  optInTelemetry: vi.fn(),
  optOutTelemetry: vi.fn(),
}));

// Unrelated to the Scroll section and pulls in the device-control store.
vi.mock('@/components/settings/PageTurnerSettings', () => ({
  default: () => null,
}));

vi.mock('@/utils/style', () => ({ getStyles: () => '' }));
vi.mock('@/utils/config', () => ({ getMaxInlineSize: () => 720 }));

const applyPageTurnAttributes = vi.fn();
vi.mock('@/app/reader/hooks/useCapturedTurn', () => ({
  applyPageTurnAttributes: (...args: unknown[]) => applyPageTurnAttributes(...args),
}));

import ControlPanel from '@/components/settings/ControlPanel';

const switchOf = (label: string) =>
  screen
    .getByText(new RegExp(`^${label}:`))
    .closest('label')
    ?.querySelector('input') as HTMLInputElement;

afterEach(cleanup);

describe('Settings > Device > E-ink', () => {
  it('lists Black & White Only, and enables it once E-Ink Mode is turned on', () => {
    render(<ControlPanel bookKey='test' onRegisterReset={() => {}} />);
    // Always listed, so it is there to find; it only works with E-Ink Mode on.
    expect(switchOf('Black & White Only').disabled).toBe(true);

    expect(screen.getByText('E-Ink Mode: OFF')).toBeTruthy();
    fireEvent.click(switchOf('E-Ink Mode'));

    expect(screen.getByText('E-Ink Mode: ON')).toBeTruthy();
    expect(screen.getByText('Black & White Only: ON')).toBeTruthy();
    expect(switchOf('Black & White Only').disabled).toBe(false);
    expect(switchOf('Black & White Only').checked).toBe(true);
  });

  it('colour e-ink: turning Black & White Only off keeps the row, unchecked', () => {
    render(<ControlPanel bookKey='test' onRegisterReset={() => {}} />);
    fireEvent.click(switchOf('E-Ink Mode'));
    fireEvent.click(switchOf('Black & White Only'));

    expect(switchOf('Black & White Only').checked).toBe(false);
  });
});
