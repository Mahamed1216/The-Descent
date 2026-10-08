/**
 * Which builds of the game may talk to this server (decision 0061).
 *
 * Every request the game makes says which build it is, in `X-Descent-Build`. A beta moves fast,
 * and a player on a build older than the server's rules would be refused in ways nobody can read:
 * a field the server no longer takes, a route it no longer has. So the server names the oldest
 * build it serves (`MIN_CLIENT_BUILD`), and refuses anything older at the door with one answer
 * the game turns into words: `426 client_outdated`, with the build to get and where.
 *
 * A request that names no build is not refused. The wallet sign-in page is opened in a browser
 * and has no build, and neither do the operator's own tools. Every build of the game names one,
 * from the first that was ever handed out, so there is no game build this lets past.
 */

import type { FastifyInstance } from 'fastify';

/** A build number: three whole numbers, as `application/config/version` writes them. */
const BUILD = /^([0-9]{1,4})\.([0-9]{1,4})\.([0-9]{1,4})$/;

/** The header a build of the game names itself in. */
export const BUILD_HEADER = 'x-descent-build';

/** The parts of [build], or null when it is not a build number. */
export function parseBuild(build: string): [number, number, number] | null {
  const match = BUILD.exec(build.trim());
  if (match === null) return null;
  return [Number(match[1]), Number(match[2]), Number(match[3])];
}

/** Below nought when [a] is older than [b], nought when the same, above when newer. */
export function compareBuilds(a: [number, number, number], b: [number, number, number]): number {
  for (let index = 0; index < 3; index += 1) {
    const difference = (a[index] ?? 0) - (b[index] ?? 0);
    if (difference !== 0) return difference;
  }
  return 0;
}

export interface ClientBuildRules {
  /** The oldest build served, or null to serve every build. */
  readonly minimum: string | null;
  /** Where a player gets a newer build, or null when there is nowhere to send them. */
  readonly downloadUrl: string | null;
}

/**
 * Refuses, before anything else is done for it, a request from a build older than the server
 * serves, or from something claiming a build that is not one. Only the API's own routes are
 * guarded; health, readiness and the sign-in page are for anybody.
 */
export function registerClientBuildCheck(app: FastifyInstance, rules: ClientBuildRules): void {
  const minimum = rules.minimum === null ? null : parseBuild(rules.minimum);
  if (rules.minimum !== null && minimum === null) {
    throw new Error(`MIN_CLIENT_BUILD must be a build such as 0.1.0, got ${rules.minimum}.`);
  }
  app.addHook('onRequest', async (request, reply) => {
    if (minimum === null || !request.url.startsWith('/v1/')) return;
    const named = request.headers[BUILD_HEADER];
    if (named === undefined) return;
    const build = typeof named === 'string' ? parseBuild(named) : null;
    if (build !== null && compareBuilds(build, minimum) >= 0) return;
    await reply.code(426).send({
      error: 'client_outdated',
      minimum: rules.minimum,
      download_url: rules.downloadUrl,
    });
  });
}
