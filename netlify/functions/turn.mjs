import { timingSafeEqual } from 'node:crypto';

const reply = (status, body = {}) => Response.json(body, {
  status, headers: { 'Cache-Control': 'private, no-store' },
});

// Only a deployment-specific enrollment code reaches the tablet. The
// provider token remains inside the function and is never sent to clients.
export default async function turn(request) {
  if (request.method !== 'POST') return reply(405);
  const { TURN_KEY_ID: id, TURN_KEY_API_TOKEN: token, RESQSIM_RELAY_CODE: code } = process.env;
  if (!id || !token || !code || code.length < 24) return reply(503);
  const given = Buffer.from(request.headers.get('authorization') ?? '');
  const expected = Buffer.from('Bearer ' + code);
  if (given.length !== expected.length || !timingSafeEqual(given, expected)) return reply(403);
  try {
    const res = await fetch('https://rtc.live.cloudflare.com/v1/turn/keys/' +
      encodeURIComponent(id) + '/credentials/generate-ice-servers', {
      method: 'POST', signal: AbortSignal.timeout(3000),
      headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
      body: JSON.stringify({ ttl: 7200 }),
    });
    if (!res.ok) return reply(502);
    const { iceServers } = await res.json();
    const servers = [];
    for (const { urls, username, credential } of iceServers) {
      if (!username || !credential) continue;
      const safe = [urls].flat().filter(url =>
        /^turns?:turn\.cloudflare\.com:(3478|443|5349)\?transport=(tcp|udp)$/.test(url));
      if (safe.length) servers.push({ urls: safe, username, credential });
    }
    return servers.length ? reply(200, { iceServers: servers }) : reply(502);
  } catch {
    return reply(502);
  }
}
