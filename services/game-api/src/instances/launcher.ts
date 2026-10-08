/**
 * Starting instance servers (decision 0054).
 *
 * Matchmaking asks for an instance and gets back where players reach it. How the server comes to
 * exist is this interface's business: on one machine, the local launcher starts the game headless
 * as a child process; across many, a host agent would, behind the same interface. The service
 * never runs the game's rules itself.
 */

import { spawn, type ChildProcess } from 'node:child_process';

export interface LaunchRequest {
  readonly instanceId: string;
  readonly seed: number;
  readonly floor: number;
  /** Where the server listens, as reserved with `reserve`. */
  readonly port: number;
  /** The instance server's own credential, which it reports to the service with. */
  readonly token: string;
  /** How long it takes new parties, in seconds. */
  readonly windowSeconds: number;
}

export interface Launcher {
  /** Where players reach instances this launcher starts. */
  readonly publicHost: string;
  /** A port no other instance of this launcher is using, held until the instance ends. */
  reserve(): number | null;
  /** Gives back a port reserved for an instance that never started. */
  release(port: number): void;
  /** Starts an instance server, resolving once it listens and refusing if it never does. */
  launch(request: LaunchRequest): Promise<void>;
  /** Called with an instance's id when its server stops, for whatever reason. */
  onEnded(handler: (instanceId: string) => void): void;
  /** Stops every instance server this launcher started. */
  close(): Promise<void>;
}

export interface LocalLauncherSettings {
  /** The engine, or an exported build of the game (decision 0062). */
  readonly godot: string;
  /** The project folder, or null when [godot] is an exported build that carries its own. */
  readonly gamePath: string | null;
  readonly publicHost: string;
  readonly ports: { readonly first: number; readonly last: number };
  /** The secret tickets are signed with, handed to each server in its environment. */
  readonly ticketSecret: string;
  /** This service's own address, which servers report back to. */
  readonly apiUrl: string;
  /** How long a server may take to start listening, in milliseconds. */
  readonly startMs?: number;
  /** Whether servers are started with their test hooks; see [InstanceSettings.testHooks]. */
  readonly testHooks?: boolean;
  /**
   * Told when a server never started listening, with why and the last it printed, so an operator
   * can see it: a player is only told the way down is closed (decision 0062).
   */
  readonly onFailure?: (instanceId: string, reason: string, output: string) => void;
}

/**
 * What an instance server is started with: headless, the instance it is, and where it listens.
 * The game's own engine is pointed at the project folder and told the scene; an exported build
 * carries the game in its own pack and is told no scene, since Godot's release builds refuse one
 * named on the command line, so the beta host makes the instance server its build's main scene,
 * in override.cfg (decision 0062).
 */
export function instanceArguments(
  settings: LocalLauncherSettings,
  request: LaunchRequest,
): string[] {
  return [
    '--headless',
    ...(settings.gamePath === null
      ? []
      : ['--path', settings.gamePath, 'res://src/scenes/net/instance_server.tscn']),
    '--',
    `--instance=${request.instanceId}`,
    `--seed=${request.seed}`,
    `--floor=${request.floor}`,
    `--port=${request.port}`,
    `--window=${request.windowSeconds}`,
    ...(settings.testHooks === true ? ['--test-hooks'] : []),
  ];
}

/**
 * Starts instance servers on this machine: the game itself, headless, one process each. The
 * secret and the instance's credential go in the child's environment, never on its command line.
 */
export class LocalLauncher implements Launcher {
  readonly publicHost: string;
  private readonly used = new Set<number>();
  private readonly children = new Map<string, { child: ChildProcess; port: number }>();
  private readonly endedHandlers: ((instanceId: string) => void)[] = [];

  constructor(private readonly settings: LocalLauncherSettings) {
    this.publicHost = settings.publicHost;
  }

  reserve(): number | null {
    for (let port = this.settings.ports.first; port <= this.settings.ports.last; port += 1) {
      if (!this.used.has(port)) {
        this.used.add(port);
        return port;
      }
    }
    return null;
  }

  release(port: number): void {
    this.used.delete(port);
  }

  launch(request: LaunchRequest): Promise<void> {
    const child = spawn(this.settings.godot, instanceArguments(this.settings, request), {
      env: {
        ...process.env,
        DESCENT_INSTANCE_SECRET: this.settings.ticketSecret,
        DESCENT_INSTANCE_TOKEN: request.token,
        DESCENT_API_URL: this.settings.apiUrl,
      },
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    this.children.set(request.instanceId, { child, port: request.port });
    let ended = false;
    const end = (): void => {
      if (ended) return;
      ended = true;
      this.children.delete(request.instanceId);
      this.used.delete(request.port);
      for (const handler of this.endedHandlers) handler(request.instanceId);
    };
    child.on('exit', end);
    return new Promise((resolve, reject) => {
      let heard = '';
      // The last of what it printed while starting, for the operator if it never starts.
      let said = '';
      let started = false;
      const fail = (reason: string): void => {
        if (started) return;
        started = true;
        this.settings.onFailure?.(request.instanceId, reason, said);
        reject(new Error(`instance ${request.instanceId} ${reason}`));
      };
      const keep = (chunk: Buffer): void => {
        if (!started) said = (said + chunk.toString()).slice(-2000);
      };
      const timer = setTimeout(() => {
        child.kill();
        fail('did not start listening');
      }, this.settings.startMs ?? 30_000);
      child.stdout?.on('data', (chunk: Buffer) => {
        keep(chunk);
        if (heard.length < 10_000) heard += chunk.toString();
        if (!started && heard.includes('INSTANCE READY')) {
          started = true;
          clearTimeout(timer);
          resolve();
        }
      });
      child.on('exit', (code) => {
        clearTimeout(timer);
        fail(`stopped with ${String(code)}`);
      });
      // A binary that is not there, or may not be run, never starts and never exits: unheard,
      // the error would bring down the whole service with it (decision 0062).
      child.on('error', (error: Error) => {
        clearTimeout(timer);
        end();
        fail(`could not be started: ${error.message}`);
      });
      // Kept while it starts, then read and dropped: a full pipe would stall the server.
      child.stderr?.on('data', keep);
    });
  }

  onEnded(handler: (instanceId: string) => void): void {
    this.endedHandlers.push(handler);
  }

  async close(): Promise<void> {
    for (const { child } of this.children.values()) child.kill();
    this.children.clear();
  }
}
