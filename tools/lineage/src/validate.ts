import { LineageError } from "./errors.ts";

/** Small checks for hand-written JSON files, each naming the place that is wrong. */

export function expectObject(value: unknown, where: string): Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    throw new LineageError(`${where} must be an object`);
  }
  return value as Record<string, unknown>;
}

export function expectArray(value: unknown, where: string): unknown[] {
  if (!Array.isArray(value)) throw new LineageError(`${where} must be a list`);
  return value as unknown[];
}

export function expectString(value: unknown, where: string): string {
  if (typeof value !== "string") throw new LineageError(`${where} must be a string`);
  return value;
}

export function onlyKeys(object: Record<string, unknown>, allowed: string[], where: string): void {
  const unknown = Object.keys(object).filter((key) => !allowed.includes(key));
  if (unknown.length > 0) {
    throw new LineageError(
      `${where} has unknown field${unknown.length > 1 ? "s" : ""}: ${unknown.join(", ")}`,
    );
  }
}

const SHA = /^[0-9a-f]{40}$/;

export function expectSha(value: unknown, where: string): string {
  const sha = expectString(value, where);
  if (!SHA.test(sha)) throw new LineageError(`${where} must be a full 40-character git hash`);
  return sha;
}
