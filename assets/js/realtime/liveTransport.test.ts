import assert from 'node:assert/strict';
import test from 'node:test';
import type { Socket } from 'phoenix';
import { acquireChannel, createPhoenixLiveTransport } from './liveTransport.ts';

interface FakeChannel {
  topic: string;
  joins: number;
  leaves: number;
  join: () => { receive: (status: string, cb: (reply?: unknown) => void) => unknown };
  leave: () => void;
  on: (event: string, cb: (payload: unknown) => void) => number;
  off: (event: string, ref: number) => void;
  emit: (event: string, payload: unknown) => void;
  triggerJoin: (status: string, reply?: unknown) => void;
}

interface FakeSocket {
  channels: FakeChannel[];
  channel: (topic: string) => FakeChannel;
  isConnected: () => boolean;
  onOpen: (cb: () => void) => string;
  onClose: (cb: () => void) => string;
  onError: (cb: () => void) => string;
  off: (refs: string[]) => void;
  emitOpen: () => void;
}

function createFakeChannel(topic: string): FakeChannel {
  const joinReceivers = new Map<string, (reply?: unknown) => void>();
  const handlers = new Map<string, Map<number, (payload: unknown) => void>>();
  let nextRef = 1;

  const ch: FakeChannel = {
    topic,
    joins: 0,
    leaves: 0,
    join() {
      ch.joins += 1;
      const push = {
        receive(status: string, cb: (reply?: unknown) => void) {
          joinReceivers.set(status, cb);
          return push;
        },
      };
      return push;
    },
    leave() {
      ch.leaves += 1;
    },
    on(event, cb) {
      const ref = nextRef;
      nextRef += 1;
      const eventMap = handlers.get(event) ?? new Map<number, (payload: unknown) => void>();
      eventMap.set(ref, cb);
      handlers.set(event, eventMap);
      return ref;
    },
    off(event, ref) {
      handlers.get(event)?.delete(ref);
    },
    emit(event, payload) {
      for (const cb of handlers.get(event)?.values() ?? []) {
        cb(payload);
      }
    },
    triggerJoin(status, reply) {
      joinReceivers.get(status)?.(reply);
    },
  };

  return ch;
}

function createFakeSocket(initiallyConnected = false): FakeSocket {
  let connected = initiallyConnected;
  let nextRef = 1;
  const openCallbacks = new Map<string, () => void>();
  const channels: FakeChannel[] = [];

  const register = (map?: Map<string, () => void>) => (cb: () => void) => {
    const ref = `ref-${nextRef}`;
    nextRef += 1;
    map?.set(ref, cb);
    return ref;
  };

  return {
    channels,
    channel(topic) {
      const ch = createFakeChannel(topic);
      channels.push(ch);
      return ch;
    },
    isConnected: () => connected,
    onOpen: register(openCallbacks),
    onClose: register(),
    onError: register(),
    off(refs) {
      for (const ref of refs) {
        openCallbacks.delete(ref);
      }
    },
    emitOpen() {
      connected = true;
      for (const cb of openCallbacks.values()) {
        cb();
      }
    },
  };
}

test('acquireChannel shares one Phoenix channel per topic via ref-counting', () => {
  const fake = createFakeSocket();
  const socket = fake as unknown as Socket;
  const statuses: string[] = [];

  const first = acquireChannel(socket, 'user:1', undefined, (status) => statuses.push(status));
  const second = acquireChannel(socket, 'user:1');

  assert.equal(fake.channels.length, 1);
  assert.equal(fake.channels[0]?.joins, 1);
  assert.equal(first.channel as unknown as FakeChannel, second.channel as unknown as FakeChannel);

  fake.channels[0]?.triggerJoin('ok');
  assert.deepEqual(statuses, ['joined']);

  first.release();
  first.release(); // idempotent
  assert.equal(fake.channels[0]?.leaves, 0);

  second.release();
  assert.equal(fake.channels[0]?.leaves, 1);
});

test('createPhoenixLiveTransport queues subscriptions until a socket connects and cleans up on disconnect', () => {
  const transport = createPhoenixLiveTransport();
  const received: unknown[] = [];
  const statuses: boolean[] = [];

  assert.equal(transport.socketId?.(), transport.socketId?.());

  const offStatus = transport.onStatusChange?.((connected) => statuses.push(connected));
  const unsubscribe = transport.subscribe({ name: 'user:42', type: 'private' }, 'items_changed', (payload) => {
    received.push(payload);
  });

  // Socket attaches after subscribe (e.g. login redirect).
  const firstSocket = createFakeSocket();
  transport.setSocket(firstSocket as unknown as Socket);

  assert.equal(firstSocket.channels.length, 1);
  assert.equal(firstSocket.channels[0]?.topic, 'user:42');

  firstSocket.emitOpen();
  firstSocket.channels[0]?.emit('items_changed', { count: 3 });
  assert.deepEqual(statuses, [true]);
  assert.deepEqual(received, [{ count: 3 }]);

  // Re-attaches when swapped to a new socket and leaves the previous channel.
  const secondSocket = createFakeSocket(true);
  transport.setSocket(secondSocket as unknown as Socket);
  assert.equal(firstSocket.channels[0]?.leaves, 1);
  assert.equal(secondSocket.channels.length, 1);
  assert.deepEqual(statuses, [true, true]);

  secondSocket.channels[0]?.emit('items_changed', { count: 4 });
  assert.deepEqual(received, [{ count: 3 }, { count: 4 }]);

  // Disconnect notifies status listeners and leaves the channel.
  transport.setSocket(null);
  assert.equal(secondSocket.channels[0]?.leaves, 1);
  assert.deepEqual(statuses, [true, true, false]);

  unsubscribe();
  offStatus?.();

  // Unsubscribed listener does not re-attach on a later socket.
  const thirdSocket = createFakeSocket();
  transport.setSocket(thirdSocket as unknown as Socket);
  assert.equal(thirdSocket.channels.length, 0);
});
