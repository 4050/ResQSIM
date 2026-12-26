// Fail closed for previously installed PWAs, even with deployment secrets present.
export default async function turn(request) {
  return Response.json({}, {
    status: request.method === 'POST' ? 503 : 405,
    headers: { 'Cache-Control': 'private, no-store' },
  });
}
