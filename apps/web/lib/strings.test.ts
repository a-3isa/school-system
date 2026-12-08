import { describe, expect, it } from 'vitest';
import { apiAuditActions, apiModuleNames } from './serverMessages';
import { ar, arN, en } from './strings';

type Tree = { [key: string]: unknown };
// Some keys have dots in them (audit.actions['guardian.add']), so paths use another separator.
const SEP = ' > ';

/** Every place in a dictionary, as a path, with what is there. */
function walk(node: unknown, path: string[] = []): { path: string; node: unknown }[] {
  const here = { path: path.join(SEP), node };
  if (node && typeof node === 'object' && !Array.isArray(node)) {
    return [here, ...Object.entries(node as Tree).flatMap(([k, v]) => walk(v, [...path, k]))];
  }
  return [here];
}
const at = (root: unknown, path: string) => path.split(SEP).filter(Boolean).reduce<unknown>((n, k) => (n as Tree | undefined)?.[k], root);
const kind = (n: unknown) => (typeof n === 'function' ? 'function' : Array.isArray(n) ? 'array' : n === null ? 'null' : typeof n);

describe('the dashboard’s words', () => {
  const places = walk(en).filter((p) => p.path);

  it('has every English word in Arabic, and nothing in Arabic that English lacks', () => {
    const arabicOnly = walk(ar).filter((p) => p.path && at(en, p.path) === undefined).map((p) => p.path);
    const missing = places.filter((p) => at(ar, p.path) === undefined).map((p) => p.path);
    expect({ missing, arabicOnly }).toEqual({ missing: [], arabicOnly: [] });
  });

  it('keeps the same kind of thing in each place: text, function, list or group', () => {
    const different = places.filter((p) => kind(at(ar, p.path)) !== kind(p.node)).map((p) => `${p.path}: ${kind(p.node)} / ${kind(at(ar, p.path))}`);
    expect(different).toEqual([]);
  });

  it('takes the same number of arguments in both languages', () => {
    const different = places
      .filter((p) => typeof p.node === 'function')
      .filter((p) => (at(ar, p.path) as (...a: unknown[]) => unknown).length !== (p.node as (...a: unknown[]) => unknown).length)
      .map((p) => p.path);
    expect(different).toEqual([]);
  });

  it('names every module the API has, in both languages', () => {
    const api = apiModuleNames();
    expect(Object.keys(api).length).toBeGreaterThan(8);
    for (const [key, name] of Object.entries(api)) {
      expect(en.moduleNames[key], key).toBe(name);
      expect(ar.moduleNames[key], key).toMatch(/[؀-ۿ]/);
    }
    expect(Object.keys(en.moduleNames).sort()).toEqual(Object.keys(api).sort());
  });

  it('has lists of the same length (weekdays, months)', () => {
    const different = places.filter((p) => Array.isArray(p.node) && (at(ar, p.path) as unknown[])?.length !== (p.node as unknown[]).length).map((p) => p.path);
    expect(different).toEqual([]);
  });

  it('names every action the API writes to the Activity log, in both languages', () => {
    const actions = apiAuditActions();
    expect(actions.length).toBeGreaterThan(60);
    const labels = en.audit.actions as Record<string, string>;
    const labelsAr = ar.audit.actions as Record<string, string>;
    expect(actions.filter((a) => !labels[a])).toEqual([]);
    expect(actions.filter((a) => !/[؀-ۿ]/.test(labelsAr[a] ?? ''))).toEqual([]);
    // A class kept away for an exam isn't a trip.
    expect(labels['attendance.away']).toBe('Marked a class away');
  });

  it('addresses staff in the polite plural («اتصلوا», «اشتراككم»), never the singular', () => {
    const singular = /اتصل ب|اشتراكك(?!م)|باقتك(?!م)|مدرستك(?!م)|حسابك(?!م)/;
    const found = walk(ar)
      .filter((p) => typeof p.node === 'string' && singular.test(p.node as string))
      .map((p) => `${p.path}: ${p.node}`);
    expect(found).toEqual([]);
  });

  it('counts in Arabic: none, one, two, a few and many', () => {
    const students = (n: number) => arN(n, 'طالب واحد', 'طالبان', 'طلاب', 'طالبًا', 'طالب');
    expect(students(0)).toBe('0 طالب');
    expect(students(1)).toBe('طالب واحد');
    expect(students(2)).toBe('طالبان');
    expect(students(3)).toBe('3 طلاب');
    expect(students(10)).toBe('10 طلاب');
    expect(students(11)).toBe('11 طالبًا');
    expect(students(24)).toBe('24 طالبًا');
    expect(students(103)).toBe('103 طلاب');
  });
});
