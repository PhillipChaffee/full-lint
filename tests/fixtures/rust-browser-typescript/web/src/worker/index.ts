/**
 * Read the worker label used by the capture message.
 * @param source - Browser metadata supplied by the entrypoint.
 * @returns Human-readable label attached to the message.
 */
export function label(source: Pick<WorkerLocation, "origin">): string {
  return source.origin;
}
