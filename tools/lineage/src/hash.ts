import { createHash } from "node:crypto";

/**
 * The hash git gives a file's content (`git hash-object`): SHA-1 over `blob <size>\0<content>`.
 * Hash the content git stores, not a checked-out file: with line-ending conversion on, a Windows
 * checkout has CRLF where git keeps LF, and the hashes would never match.
 */
export function gitBlobSha(content: string | Uint8Array): string {
  const bytes = typeof content === "string" ? Buffer.from(content, "utf8") : content;
  return createHash("sha1")
    .update(`blob ${String(bytes.byteLength)}\0`)
    .update(bytes)
    .digest("hex");
}
