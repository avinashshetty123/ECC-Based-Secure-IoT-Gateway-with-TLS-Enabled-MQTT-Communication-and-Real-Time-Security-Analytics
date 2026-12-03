import http from "http";

export const dynamic = "force-dynamic";
export const runtime = "nodejs";

export async function GET(request: Request) {
  const encoder = new TextEncoder();
  let req: http.ClientRequest | null = null;
  let closed = false;

  const stream = new ReadableStream({
    start(controller) {
      req = http.get(
        { host: "127.0.0.1", port: 8600, path: "/events",
          headers: { Accept: "text/event-stream", "Cache-Control": "no-store" } },
        (res) => {
          res.on("data", (chunk: Buffer) => {
            if (closed) return;
            try { controller.enqueue(encoder.encode(chunk.toString())); }
            catch { closed = true; req?.destroy(); }
          });
          res.on("end", () => { if (!closed) { closed = true; controller.close(); } });
          res.on("error", () => { if (!closed) { closed = true; try { controller.error(new Error("upstream error")); } catch { /* ignore */ } } });
        },
      );
      req.on("error", () => { if (!closed) { closed = true; try { controller.error(new Error("req error")); } catch { /* ignore */ } } });
    },
    cancel() {
      closed = true;
      req?.destroy();
    },
  });

  request.signal.addEventListener("abort", () => { closed = true; req?.destroy(); });

  return new Response(stream, {
    headers: {
      "Content-Type": "text/event-stream",
      "Cache-Control": "no-cache, no-transform",
      "Connection": "keep-alive",
      "X-Accel-Buffering": "no",
    },
  });
}
