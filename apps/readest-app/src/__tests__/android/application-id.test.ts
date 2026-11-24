import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const gradle = readFileSync('src-tauri/gen/android/app/build.gradle.kts', 'utf8');
const idOf = (key: string) => new RegExp(`${key}\\s*=\\s*"([^"]+)"`).exec(gradle)?.[1];

describe('the Android package name', () => {
  it('is not the official Readest one, so Google Play does not offer its updates', () => {
    expect(idOf('applicationId')).toBeDefined();
    expect(idOf('applicationId')).not.toBe('com.bilingify.readest');
  });

  it('keeps the namespace the code and the native method names are built on', () => {
    expect(idOf('namespace')).toBe('com.bilingify.readest');
  });
});
