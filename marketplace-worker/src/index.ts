export interface Env {
  MODIV_REGISTRY: KVNamespace;
}

const INDEX_KEY = "registry:index:v1";

function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type"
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
      const pkg = (await request.json()) as {
        manifest?: { id?: string; name?: string };
        sha256_hex?: string;
        signature_hex?: string;
        public_key_hex?: string;
        published_at?: string;
      };
      const pluginId = pkg?.manifest?.id;
      if (!pluginId || !/^[a-z0-9]+(\.[a-z0-9_-]+)+$/.test(pluginId)) {
        return json({ ok: false, error: "Invalid plugin id" }, 400);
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

    const pkgMatch = path.match(/^\/api\/v1\/plugins\/([a-z0-9._-]+)\/package$/);
    if (request.method === "GET" && pkgMatch) {
      const pluginId = pkgMatch[1];
      const raw = await env.MODIV_REGISTRY.get(`pkg:${pluginId}`);
      if (!raw) return json({ ok: false, error: "Not found" }, 404);
      return new Response(raw, {
        status: 200,
        headers: {
          "Content-Type": "application/json; charset=utf-8",
          "Access-Control-Allow-Origin": "*"
        }
      });
    }

    return json({ ok: false, error: "Not found" }, 404);
  }
};
