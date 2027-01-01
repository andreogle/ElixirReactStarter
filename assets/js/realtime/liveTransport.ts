import type { LiveChannel, LiveEventHandler, LiveTransport } from '@inertiajs/core';
import type { Channel, MessageRef, Socket } from 'phoenix';
import type { ChannelError, ChannelStatus } from './types';

interface PooledChannel {
  channel: Channel;
  count: number;
  status: ChannelStatus;
  error: ChannelError | null;
  statusListeners: Set<(status: ChannelStatus, error: ChannelError | null) => void>;
}

const pools = new WeakMap<Socket, Map<string, PooledChannel>>();

function poolFor(socket: Socket): Map<string, PooledChannel> {
  let pool = pools.get(socket);
  if (!pool) {
    pool = new Map();
    pools.set(socket, pool);
  }
  return pool;
}

/**
 * Joins `topic` on `socket` once and shares the resulting `Phoenix.Channel`
 * across every consumer (`RealtimeProvider`, `useChannel`, and Inertia live
 * props) via ref-counting. Avoids duplicate `phx_join` calls on the same
 * socket, which would cause Phoenix to terminate the earlier channel process.
 */
export function acquireChannel(
  socket: Socket,
  topic: string,
  params?: Record<string, unknown>,
  onStatus?: (status: ChannelStatus, error: ChannelError | null) => void
): { channel: Channel; status: ChannelStatus; error: ChannelError | null; release: () => void } {
  const pool = poolFor(socket);
  let entry = pool.get(topic);

  if (!entry) {
    const channel = socket.channel(topic, params ?? {});
    const created: PooledChannel = {
      channel,
      count: 0,
      status: 'joining',
      error: null,
      statusListeners: new Set(),
    };
    pool.set(topic, created);
    entry = created;

    const notify = (status: ChannelStatus, error: ChannelError | null) => {
      created.status = status;
      created.error = error;
      for (const listener of created.statusListeners) {
        listener(status, error);
      }
    };

    channel
      .join()
      .receive('ok', () => notify('joined', null))
      .receive('error', (reply?: { reason?: string }) => {
        const reason = reply?.reason ?? 'unknown';
        console.error(`Could not join ${topic}:`, reason);
        notify('errored', { reason });
      })
      .receive('timeout', () => {
        console.error(`Timed out joining ${topic}`);
        notify('errored', { reason: 'timeout' });
      });
  }

  entry.count += 1;
  if (onStatus) {
    entry.statusListeners.add(onStatus);
  }

  const target = entry;
  let released = false;

  const release = () => {
    if (released) {
      return;
    }
    released = true;
    if (onStatus) {
      target.statusListeners.delete(onStatus);
    }
    target.count -= 1;
    if (target.count <= 0) {
      target.channel.leave();
      pool.delete(topic);
    }
  };

  return { channel: target.channel, status: target.status, error: target.error, release };
}

interface LiveSubscription {
  topic: string;
  params?: Record<string, unknown>;
  event: string;
  handler: LiveEventHandler;
  detach: (() => void) | null;
}

export interface PhoenixLiveTransport extends LiveTransport {
  setSocket: (socket: Socket | null) => void;
}

/**
 * Inertia `LiveTransport` backed by the app's dynamic `Phoenix.Socket`.
 *
 * Subscriptions registered before login (while `socket` is `null`) are queued
 * and attached as soon as `RealtimeProvider` calls `setSocket(socket)`.
 * Shares channels through `acquireChannel` so live props listening on
 * `global` or `user:<id>` never collide with the provider's own joins.
 */
export function createPhoenixLiveTransport(): PhoenixLiveTransport {
  let id: string | null = null;
  let currentSocket: Socket | null = null;
  let statusRefs: MessageRef[] = [];
  const subscriptions = new Set<LiveSubscription>();
  const statusListeners = new Set<(connected: boolean) => void>();

  function notifyStatus(connected: boolean) {
    for (const listener of statusListeners) {
      listener(connected);
    }
  }

  function attach(socket: Socket, sub: LiveSubscription) {
    const { channel, release } = acquireChannel(socket, sub.topic, sub.params);
    const ref = channel.on(sub.event, sub.handler);
    sub.detach = () => {
      channel.off(sub.event, ref);
      release();
      sub.detach = null;
    };
  }

  function detachCurrentSocket(notifyDisconnected: boolean) {
    if (!currentSocket) {
      return;
    }
    if (statusRefs.length > 0) {
      currentSocket.off(statusRefs);
      statusRefs = [];
    }
    for (const sub of subscriptions) {
      sub.detach?.();
    }
    if (notifyDisconnected) {
      notifyStatus(false);
    }
  }

  function attachSocket(socket: Socket) {
    statusRefs = [
      socket.onOpen(() => notifyStatus(true)),
      socket.onClose(() => notifyStatus(false)),
      socket.onError(() => notifyStatus(false)),
    ];
    for (const sub of subscriptions) {
      attach(socket, sub);
    }
    if (socket.isConnected()) {
      notifyStatus(true);
    }
  }

  function setSocket(next: Socket | null) {
    if (next === currentSocket) {
      return;
    }

    detachCurrentSocket(!next);
    currentSocket = next;

    if (next) {
      attachSocket(next);
    }
  }

  function socketId(): string {
    if (!id) {
      id = globalThis.crypto.randomUUID();
    }
    return id;
  }

  function subscribe(channel: LiveChannel, event: string, handler: LiveEventHandler): () => void {
    const sub: LiveSubscription = {
      topic: channel.name,
      params: channel.params,
      event,
      handler,
      detach: null,
    };
    subscriptions.add(sub);

    if (currentSocket) {
      attach(currentSocket, sub);
    }

    return () => {
      sub.detach?.();
      subscriptions.delete(sub);
    };
  }

  function onStatusChange(callback: (connected: boolean) => void): () => void {
    statusListeners.add(callback);
    return () => {
      statusListeners.delete(callback);
    };
  }

  return { socketId, subscribe, onStatusChange, setSocket };
}

export const liveTransport = createPhoenixLiveTransport();
