import { useEffect, useState, useRef } from 'react';
import type { PublicScene } from '@/types';
interface Connection extends EventTarget {
  state: string;
  send: (message: string) => void;
  terminate: () => void;
}
type Request = new (url: string) => { start: () => Promise<Connection> };
type Receiver = { connectionList: Promise<EventTarget & { connections: Connection[] }> };
import { presentURL } from '@/lib/tourGuide';
export function PresentRoom({
  scene,
  scenes,
  navigate,
}: {
  scene: string;
  scenes: PublicScene[];
  navigate: (id: string) => void;
}) {
  const Start = (window as Window & { PresentationRequest?: Request }).PresentationRequest;
  const receiver = (navigator as Navigator & { presentation?: { receiver?: Receiver } })
    .presentation?.receiver;
  const [connection, set] = useState<Connection>();
  const [error, fail] = useState(false);
  const lifetime = useRef(0);
  useEffect(() => {
    if (!receiver) return;
    const task = new AbortController();
    const { signal } = task;
    function follow(channel: Connection) {
      channel.addEventListener(
        'message',
        event => {
          const id = (event as MessageEvent).data;
          if (scenes.some(room => room.id === id)) navigate(id);
        },
        { signal }
      );
    }
    void receiver.connectionList
      .then(list => {
        if (signal.aborted) return;
        list.connections.forEach(follow);
        list.addEventListener(
          'connectionavailable',
          event => follow((event as Event & { connection: Connection }).connection),
          { signal }
        );
      })
      .catch(() => fail(true));
    return () => task.abort();
  }, [receiver, scenes, navigate]);
  useEffect(
    () => () => {
      lifetime.current++;
      connection?.terminate();
    },
    [connection]
  );
  useEffect(() => {
    if (!connection) return;
    const send = () => {
      try {
        connection.send(scene);
      } catch {
        fail(true);
      }
    };
    const disconnected = () => set(undefined);
    if (connection.state === 'connected') send();
    connection.addEventListener('connect', send);
    connection.addEventListener('close', disconnected);
    connection.addEventListener('terminate', disconnected);
    return () => {
      connection.removeEventListener('connect', send);
      connection.removeEventListener('close', disconnected);
      connection.removeEventListener('terminate', disconnected);
    };
  }, [scene, connection]);
  if (!Start || receiver) return null;
  async function start(Request: Request) {
    const generation = lifetime.current;
    fail(false);
    try {
      const channel = await new Request(presentURL(location.href, scene)).start();
      if (generation !== lifetime.current) channel.terminate();
      else set(channel);
    } catch {
      fail(true);
    }
  }
  return (
    <button
      className="absolute right-4 top-60 z-20 rounded-full bg-black/85 px-3 py-2 text-sm text-white"
      onClick={() => (connection ? set(undefined) : void start(Start))}
    >
      {connection ? 'Stop presenting' : error ? 'Retry display' : 'Present rooms'}
    </button>
  );
}
