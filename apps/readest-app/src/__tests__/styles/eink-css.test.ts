import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const css = readFileSync('src/styles/globals.css', 'utf8');

describe('e-ink styles', () => {
  it('stops every animation, transition and smooth scroll on an e-ink screen', () => {
    const rule = css.slice(css.indexOf("[data-eink='true'] *,"));
    const block = rule.slice(0, rule.indexOf('}'));
    expect(block).toContain("[data-eink='true'] *::before");
    expect(block).toContain("[data-eink='true'] *::after");
    expect(block).toContain('animation: none !important');
    expect(block).toContain('transition: none !important');
    expect(block).toContain('scroll-behavior: auto !important');
  });

  it('plays no view transition between pages on e-ink', () => {
    expect(css).toContain("html[data-eink='true']::view-transition-old(*)");
    expect(css).toContain("html[data-eink='true']::view-transition-new(*)");
  });

  it('draws everything in grey when black and white e-ink is on', () => {
    expect(css).toMatch(/html\[data-eink-bw='true'\]\s*\{\s*filter: grayscale\(1\);/);
  });

  it('draws switches so that on and off differ in more than a tint', () => {
    const block = (selector: string) => {
      const from = css.indexOf(`${selector} {`);
      return css.slice(from, css.indexOf('}', from));
    };
    // Off: light track, dark knob. On: dark track, light knob.
    expect(block("[data-eink='true'] .toggle")).toContain('--tglbg: var(--fallback-b1');
    expect(block("[data-eink='true'] .toggle")).toContain('background-color: var(--fallback-bc');
    const on = block(
      "[data-eink='true'] .toggle:checked,\n[data-eink='true'] .toggle[aria-checked='true']",
    );
    expect(on).toContain('--tglbg: var(--fallback-bc');
    expect(on).toContain('background-color: var(--fallback-b1');
    // The track colour must not be an oklch() theme() colour, which old WebViews drop.
    expect(css).not.toMatch(/--tglbg:\s*theme\(/);
  });
});
