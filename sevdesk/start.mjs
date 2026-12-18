// Stellt den fertigen Baustein @altipard/sevdesk-mcp im internen Netz bereit.
//
// Der Baustein verlangt im HTTP-Betrieb eine eigene Anmeldung (OAuth). Die entfaellt
// hier bewusst: Davor steht der "tuersteher", und nur er erreicht diesen Dienst.
// Deshalb NIE mit "ports:" oder im Netz "edge" betreiben.
import { readFile } from "node:fs/promises";
import http from "node:http";
import { basename } from "node:path";
import { createRequire } from "node:module";
import { pathToFileURL } from "node:url";

const paket = createRequire(import.meta.url).resolve("@altipard/sevdesk-mcp/package.json");
const lade = (datei) => import(new URL(`dist/${datei}`, pathToFileURL(paket)));
const { createMcpHandler } = await import("@modelcontextprotocol/server");
const { loadConfig } = await lade("config.js");
const { CLASSIFICATION } = await lade("policy/classification.js");
const { createLogger } = await lade("logger.js");
const { createPolicyRuntime } = await lade("policy/runtime.js");
const { createServer } = await lade("server.js");
const { createSevdeskClient } = await lade("sevdesk/client.js");

const MAX_BYTES = 16 * 1024 * 1024;
const BELEGE = process.env.BELEGE_ORDNER ?? "/belege";
// Voller Umfang: alle Funktionen der sevDesk-API. Alles, was sendet, bucht, storniert
// oder loescht, verlangt weiterhin erst eine Vorschau und dann eine Bestaetigung.
process.env.SEVDESK_API_ALLOW ||= Object.keys(CLASSIFICATION).join(",");
const config = loadConfig();
const logger = createLogger({ level: config.logLevel, redact: [config.sevdeskApiToken] });
const sevdesk = createSevdeskClient({
  baseUrl: config.baseUrl,
  token: config.sevdeskApiToken,
  rateLimit: config.rateLimit,
  logger,
});
// Ein Prozess, eine Laufzeit: Bestaetigungen gelten nur hier und nur einmal.
const runtime = createPolicyRuntime(config, { transport: "stdio" });
const mcp = createMcpHandler(() => createServer(config, { logger, sevdesk, runtime }), {
  maxRequestBodySize: MAX_BYTES,
});

async function lies(anfrage) {
  const teile = [];
  let groesse = 0;
  for await (const teil of anfrage) {
    groesse += teil.length;
    if (groesse > MAX_BYTES) throw new Error("Anfrage zu gross");
    teile.push(teil);
  }
  return Buffer.concat(teile);
}

// "datei:NAME" wird durch den Beleg aus dem abgeholten OneDrive-Ordner ersetzt.
async function setzeBelegEin(roh) {
  if (!roh.includes("datei:")) return roh;
  const nachricht = JSON.parse(roh);
  const datei = nachricht?.params?.arguments?.file;
  if (typeof datei?.content !== "string" || !datei.content.startsWith("datei:")) return roh;
  const name = basename(datei.content.slice("datei:".length));
  datei.content = (await readFile(`${BELEGE}/${name}`)).toString("base64");
  return JSON.stringify(nachricht);
}

http
  .createServer(async (req, res) => {
    try {
      const roh = await lies(req);
      const headers = new Headers(req.headers);
      headers.delete("content-length");
      const antwort = await mcp.fetch(
        new Request("http://sevdesk/mcp", {
          method: req.method,
          headers,
          ...(roh.length > 0 && { body: await setzeBelegEin(roh) }),
        }),
      );
      res.writeHead(antwort.status, Object.fromEntries(antwort.headers));
      if (antwort.body) for await (const teil of antwort.body) res.write(teil);
      res.end();
    } catch (fehler) {
      logger.error("Anfrage fehlgeschlagen", { code: fehler.code ?? fehler.message });
      if (!res.headersSent) res.writeHead(fehler.code === "ENOENT" ? 404 : 400);
      res.end();
    }
  })
  .listen(9558, () => logger.info("sevDesk bereit", { modus: config.mode }));
