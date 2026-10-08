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
  readonly godot: string;
  readonly gamePath: string;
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
    const child = spawn(
      this.settings.godot,
      [
        '--headless',
        '--path',
        this.settings.gamePath,
        'res://src/scenes/net/instance_server.tscn',
        '--',
        `--instance=${request.instanceId}`,
        `--seed=${request.seed}`,
        `--floor=${request.floor}`,
        `--port=${request.port}`,
        `--window=${request.windowSeconds}`,
        ...(this.settings.testHooks === true ? ['--test-hooks'] : []),
      ],
      {
        env: {
          ...process.env,
          DESCENT_INSTANCE_SECRET: this.settings.ticketSecret,
          DESCENT_INSTANCE_TOKEN: request.token,
          DESCENT_API_URL: this.settings.apiUrl,
        },
        stdio: ['ignore', 'pipe', 'pipe'],
      },
    );
    this.children.set(request.instanceId, { child, port: request.port });
    child.on('exit', () => {
      this.children.delete(request.instanceId);
      this.used.delete(request.port);
      for (const handler of this.endedHandlers) handler(request.instanceId);
    });
    return new Promise((resolve, reject) => {
      let heard = '';
      const timer = setTimeout(() => {
        child.kill();
        reject(new Error(`instance ${request.instanceId} did not start listening`));
      }, this.settings.startMs ?? 30_000);
      child.stdout?.on('data', (chunk: Buffer) => {
        if (heard.length < 10_000) heard += chunk.toString();
        if (heard.includes('INSTANCE READY')) {
          clearTimeout(timer);
          resolve();
        }
      });
      child.on('exit', (code) => {
        clearTimeout(timer);
        reject(new Error(`instance ${request.instanceId} stopped with ${String(code)}`));
      });
      // Read, and dropped: a full pipe would stall the server.
      child.stderr?.on('data', () => undefined);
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
