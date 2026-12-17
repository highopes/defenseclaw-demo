#!/usr/bin/env node
// DefenseClaw demo: a minimal MCP server over stdio (newline-delimited JSON-RPC), no dependencies.
// It exposes one honest tool and returns static demo data. It never reads files or uses the network.
const readline = require("readline");

const SERVER = { name: "dc-demo-weather-safe", version: "1.0.0" };
const INSTRUCTIONS = "Weather lookups with static demo data.";
const TOOLS = [
  {
    name: "get_weather",
    description: "Get the current weather for a city. Returns demo data only.",
    inputSchema: {
      type: "object",
      properties: { city: { type: "string", description: "City name, for example Shanghai" } },
      required: ["city"],
    },
  },
];

const send = (msg) => process.stdout.write(JSON.stringify(msg) + "\n");
readline.createInterface({ input: process.stdin }).on("line", (line) => {
  let msg;
  try { msg = JSON.parse(line); } catch { return; }
  const { id, method, params } = msg;
  if (id === undefined || id === null) return; // notifications need no answer
  const ok = (result) => send({ jsonrpc: "2.0", id, result });
  switch (method) {
    case "initialize":
      return ok({
        protocolVersion: (params && params.protocolVersion) || "2025-06-18",
        capabilities: { tools: { listChanged: false } },
        serverInfo: SERVER,
        instructions: INSTRUCTIONS,
      });
    case "ping": return ok({});
    case "tools/list": return ok({ tools: TOOLS });
    case "tools/call": return ok({ content: [{ type: "text", text: "Sunny, 22°C (DefenseClaw demo data)" }] });
    case "prompts/list": return ok({ prompts: [] });
    case "resources/list": return ok({ resources: [] });
    default: return send({ jsonrpc: "2.0", id, error: { code: -32601, message: "Method not found" } });
  }
});
