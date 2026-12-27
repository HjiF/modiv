export interface Env {
  MODIV_REGISTRY: KVNamespace;
  REGISTRY_PUBLISH_TOKEN?: string;
}

const INDEX_KEY = "registry:index:v1";
const MAX_BODY_BYTES = 512 * 1024;

function constantTimeEquals(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "X-Content-Type-Options": "nosniff",
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type, Authorization"
    }
  });
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204 });
    }
    const url = new URL(request.url);
    const path = url.pathname;

    if (request.method === "GET" && path === "/api/v1/plugins") {
      const raw = await env.MODIV_REGISTRY.get(INDEX_KEY);
      return json(raw ? JSON.parse(raw) : []);
    }

    if (request.method === "POST" && path === "/api/v1/plugins") {
      // Fail-closed: 배포 토큰 미설정 또는 불일치 시 쓰기 전면 차단
      const expectedToken = env.REGISTRY_PUBLISH_TOKEN ?? "";
      if (!expectedToken) {
        return json({ ok: false, error: "Registry publishing is disabled" }, 503);
      }
      const authHeader = request.headers.get("Authorization") ?? "";
      const bearer = authHeader.startsWith("Bearer ") ? authHeader.slice(7) : "";
      if (!bearer || !constantTimeEquals(bearer, expectedToken)) {
        return json({ ok: false, error: "Unauthorized" }, 401);
      }

      const rawBody = await request.text();
      if (rawBody.length > MAX_BODY_BYTES) {
        return json({ ok: false, error: "Payload too large" }, 413);
      }

      let pkg: {
        manifest?: { id?: string; name?: string };
        sha256_hex?: string;
        signature_hex?: string;
        public_key_hex?: string;
        published_at?: string;
      };
      try {
        pkg = JSON.parse(rawBody);
      } catch {
        return json({ ok: false, error: "Invalid JSON" }, 400);
      }

      const pluginId = pkg?.manifest?.id;
      if (!pluginId || !/^[a-z0-9]+(\.[a-z0-9_-]+)+$/.test(pluginId)) {
        return json({ ok: false, error: "Invalid plugin id" }, 400);
      }
      // 공식 네임스페이스 사칭 차단
      if (pluginId.startsWith("modiv.")) {
        return json({ ok: false, error: "Reserved official namespace" }, 403);
      }

      await env.MODIV_REGISTRY.put(`pkg:${pluginId}`, JSON.stringify(pkg));

      const raw = await env.MODIV_REGISTRY.get(INDEX_KEY);
      const list: Array<Record<string, unknown>> = raw ? JSON.parse(raw) : [];
      const filtered = list.filter((e) => (e.manifest as { id?: string })?.id !== pluginId);
      filtered.unshift({
        manifest: pkg.manifest,
        sha256Hex: pkg.sha256_hex ?? "",
        signatureHex: pkg.signature_hex ?? "",
        publicKeyHex: pkg.public_key_hex ?? "",
        publishedAt: pkg.published_at ?? new Date().toISOString(),
        downloads: 1,
        isOfficial: false,
        hasEmbeddedPackage: true
      });
      await env.MODIV_REGISTRY.put(INDEX_KEY, JSON.stringify(filtered));
      return json({ ok: true, id: pluginId }, 201);
    }

    const pkgMatch = path.match(/^\/api\/v1\/plugins\/([a-z0-9._-]+)(?:\/package)?$/);
    if (request.method === "GET" && pkgMatch) {
      const pluginId = pkgMatch[1];
      const raw = await env.MODIV_REGISTRY.get(`pkg:${pluginId}`);
      if (!raw) return json({ ok: false, error: "Not found" }, 404);
      return new Response(raw, {
        status: 200,
        headers: {
          "Content-Type": "application/json; charset=utf-8",
          "X-Content-Type-Options": "nosniff",
          "Access-Control-Allow-Origin": "*"
        }
      });
    }

    return json({ ok: false, error: "Not found" }, 404);
  }
};
