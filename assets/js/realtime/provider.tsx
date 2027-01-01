import { usePage } from '@inertiajs/react';
import type { Channel, Socket } from 'phoenix';
import { createContext, type ReactNode, useCallback, useEffect, useRef, useState } from 'react';
import { acquireChannel, liveTransport } from './liveTransport';
import { createSocket } from './socket';
import type { ChannelEntry, ChannelStatus, ConnectionStatus } from './types';

export interface RealtimeContextValue {
  socket: Socket | null;
  status: ConnectionStatus;
  /** Auto-joined `global` channel — non-null while connected. */
  globalChannel: Channel | null;
  /** Auto-joined `user:<own_id>` channel — non-null while connected and authed. */
  userChannel: Channel | null;
  /** Snapshot of ad-hoc channels managed by `useChannel(topic)`. */
  channels: Record<string, ChannelEntry>;
  joinChannel: (topic: string) => void;
  leaveChannel: (topic: string) => void;
}

export const RealtimeContext = createContext<RealtimeContextValue | undefined>(undefined);

/**
 * Owns the single Phoenix.Socket the React tree shares (including Inertia
 * live props via `liveTransport`).
 *
 * Lifecycle:
 *  1. Reads `socket_token` (cached as an Inertia once prop) and
 *     `current_user.id` from the latest Inertia page.
 *  2. When the user or token changes (login, logout, account switch, or
 *     once-prop expiry), tears down the existing socket and starts fresh.
 *  3. Auto-joins `global` and `user:<id>` while connected, sharing channels
 *     with Inertia live props via `acquireChannel`.
 *
 * SSR safety: every side effect is inside `useEffect`, which doesn't
 * run on the server. The provider renders an empty default context
 * during SSR; consumer hooks branch on null.
 */
export function RealtimeProvider({ children }: { children: ReactNode }) {
  const { current_user, socket_token } = usePage().props;

  const userId = current_user?.id ?? null;
  const token = socket_token;

  const [socket, setSocket] = useState<Socket | null>(null);
  const [status, setStatus] = useState<ConnectionStatus>('idle');
  const [globalChannel, setGlobalChannel] = useState<Channel | null>(null);
  const [userChannel, setUserChannel] = useState<Channel | null>(null);
  const [channels, setChannels] = useState<Record<string, ChannelEntry>>({});

  // Per-topic release stack for ad-hoc `useChannel(topic)` callers.
  const releasesRef = useRef<Record<string, (() => void)[]>>({});

  // ===========================================================================
  // Socket lifecycle — `socket_token` is an Inertia once prop, so it stays
  // stable across navigations and only rotates on login, logout, account
  // switch, or expiry.
  // ===========================================================================
  useEffect(() => {
    if (!(token && userId)) {
      liveTransport.setSocket(null);
      setStatus('idle');
      return;
    }

    const next = createSocket(token);
    setStatus('connecting');

    next.onOpen(() => setStatus('connected'));
    next.onClose(() => setStatus('disconnected'));
    next.onError(() => setStatus('errored'));

    next.connect();
    liveTransport.setSocket(next);
    setSocket(next);

    return () => {
      liveTransport.setSocket(null);
      next.disconnect();
      setSocket(null);
      setStatus('idle');
      releasesRef.current = {};
      setChannels({});
      setGlobalChannel(null);
      setUserChannel(null);
    };
  }, [userId, token]);

  // ===========================================================================
  // Auto-join `global`
  // ===========================================================================
  useEffect(() => {
    if (!socket) {
      setGlobalChannel(null);
      return;
    }

    const { channel, release } = acquireChannel(socket, 'global');
    setGlobalChannel(channel);

    return () => {
      release();
      setGlobalChannel(null);
    };
  }, [socket]);

  // ===========================================================================
  // Auto-join `user:<id>`
  // ===========================================================================
  useEffect(() => {
    if (!(socket && userId)) {
      setUserChannel(null);
      return;
    }

    const { channel, release } = acquireChannel(socket, `user:${userId}`);
    setUserChannel(channel);

    return () => {
      release();
      setUserChannel(null);
    };
  }, [socket, userId]);

  // ===========================================================================
  // Ad-hoc channels via useChannel(topic) — shared with `acquireChannel` so
  // multiple components and live props on the same topic share one channel.
  // ===========================================================================
  const updateChannelStatus = useCallback((topic: string, nextStatus: ChannelStatus, error: ChannelEntry['error']) => {
    setChannels((prev) => {
      const entry = prev[topic];
      if (!entry) {
        return prev;
      }
      return { ...prev, [topic]: { ...entry, status: nextStatus, error } };
    });
  }, []);

  const joinChannel = useCallback(
    (topic: string) => {
      if (!socket) {
        return;
      }

      const list = releasesRef.current[topic] ?? [];
      const isFirst = list.length === 0;
      const onStatus = isFirst
        ? (nextStatus: ChannelStatus, nextError: ChannelEntry['error']) => {
            updateChannelStatus(topic, nextStatus, nextError);
          }
        : undefined;

      const { channel, status: initialStatus, error, release } = acquireChannel(socket, topic, undefined, onStatus);
      list.push(release);
      releasesRef.current[topic] = list;

      if (isFirst) {
        setChannels((prev) => ({
          ...prev,
          [topic]: { channel, status: initialStatus, error },
        }));
      }
    },
    [socket, updateChannelStatus]
  );

  const leaveChannel = useCallback((topic: string) => {
    const list = releasesRef.current[topic];
    if (!list || list.length === 0) {
      return;
    }

    const release = list.pop();
    release?.();

    if (list.length > 0) {
      return;
    }

    delete releasesRef.current[topic];

    setChannels((prev) => {
      const { [topic]: _removed, ...rest } = prev;
      return rest;
    });
  }, []);

  const value: RealtimeContextValue = {
    socket,
    status,
    globalChannel,
    userChannel,
    channels,
    joinChannel,
    leaveChannel,
  };

  return <RealtimeContext.Provider value={value}>{children}</RealtimeContext.Provider>;
}
