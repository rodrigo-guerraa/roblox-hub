/** An error whose message is written for the person running the command, printed without a stack. */
export class LineageError extends Error {
  override name = "LineageError";
}
