const fs = require("fs");
const path = require("path");

const args = process.argv.slice(2);
function arg(name, fallback = "") {
  const index = args.indexOf(`--${name}`);
  return index >= 0 && index + 1 < args.length ? args[index + 1] : fallback;
}
function mimeFor(file) {
  const ext = path.extname(file).toLowerCase();
  if (ext === ".jpg" || ext === ".jpeg") return "image/jpeg";
  if (ext === ".webp") return "image/webp";
  return "image/png";
}
function tokenFromConfig() {
  const configPath = path.join(process.env.USERPROFILE, ".codex", "config.toml");
  const text = fs.readFileSync(configPath, "utf8");
  const section = text.match(/\[model_providers\.magpie\][\s\S]*?(?=\n\[|$)/);
  const token = section && section[0].match(/experimental_bearer_token\s*=\s*"([^"]+)"/);
  return token ? token[1] : "";
}
function extensionFor(mime) {
  if (mime === "image/jpeg") return ".jpg";
  if (mime === "image/webp") return ".webp";
  return ".png";
}

(async () => {
  const model = arg("model", "gemini-nano-banana-3");
  const output = arg("output");
  const promptFile = arg("prompt-file");
  const metaFile = arg("meta", output.replace(/\.[^.]+$/, ".meta.json"));
  if (!output || !promptFile) throw new Error("--output and --prompt-file are required");
  const prompt = fs.readFileSync(promptFile, "utf8");
  const inputs = [];
  for (let index = 0; index < args.length; index += 1) {
    if (args[index] === "--input") inputs.push(args[index + 1]);
  }
  const parts = [{ text: prompt }];
  for (const input of inputs) {
    parts.push({ inlineData: { mimeType: mimeFor(input), data: fs.readFileSync(input).toString("base64") } });
  }
  const body = {
    contents: [{ role: "user", parts }],
    generationConfig: {
      responseModalities: ["TEXT", "IMAGE"],
      imageConfig: { aspectRatio: arg("aspect-ratio", "16:9"), imageSize: arg("image-size", "2K") },
    },
  };
  const endpoint = `${arg("base-url", "http://127.0.0.1:3425")}/v1/magpie/native/sofunnyaikey/v1beta/models/${encodeURIComponent(model)}:generateContent`;
  const headers = { "Content-Type": "application/json", "x-openai-actor-authorization": "magpie" };
  const token = tokenFromConfig();
  if (token) headers.Authorization = `Bearer ${token}`;
  const started = Date.now();
  const response = await fetch(endpoint, { method: "POST", headers, body: JSON.stringify(body) });
  const text = await response.text();
  let payload;
  try { payload = JSON.parse(text); } catch { payload = null; }
  const seconds = Number(((Date.now() - started) / 1000).toFixed(1));
  const record = {
    endpoint: `/v1/magpie/native/sofunnyaikey/v1beta/models/${model}:generateContent`,
    model, requestedModel: model, httpStatus: response.status, seconds,
    inputCount: inputs.length, promptFile: path.basename(promptFile), promptChars: prompt.length,
  };
  if (!response.ok || !payload || payload.error) {
    record.error = payload ? payload.error || payload : text.slice(0, 2500);
    fs.writeFileSync(metaFile, JSON.stringify(record, null, 2));
    console.error(JSON.stringify(record));
    process.exit(1);
  }
  const partsOut = (((payload.candidates || [])[0] || {}).content || {}).parts || [];
  const imagePart = partsOut.find((part) => part.inlineData || part.inline_data);
  const inline = imagePart && (imagePart.inlineData || imagePart.inline_data);
  if (!inline || !inline.data) {
    record.error = "no_image_part";
    record.text = partsOut.map((part) => part.text || "").filter(Boolean).join("\n").slice(0, 2500);
    record.finishReason = ((payload.candidates || [])[0] || {}).finishReason || "";
    fs.writeFileSync(metaFile, JSON.stringify(record, null, 2));
    console.error(JSON.stringify(record));
    process.exit(2);
  }
  const mime = inline.mimeType || inline.mime_type || "image/png";
  const rawExtension = extensionFor(mime);
  const rawOutput = output.replace(/\.[^.]+$/, rawExtension);
  fs.writeFileSync(rawOutput, Buffer.from(inline.data, "base64"));
  record.returnedModelVersion = payload.modelVersion || "";
  record.responseId = payload.responseId || "";
  record.createTime = payload.createTime || "";
  record.mimeType = mime;
  record.usageMetadata = payload.usageMetadata || null;
  record.output = path.relative(process.cwd(), rawOutput).replace(/\\/g, "/");
  record.sha256 = require("child_process").execFileSync("certutil", ["-hashfile", rawOutput, "SHA256"]).toString("utf8").split(/\r?\n/).find((line) => /^[0-9a-f]{64}$/i.test(line.trim()))?.toLowerCase() || "";
  record.text = partsOut.map((part) => part.text || "").filter(Boolean).join("\n").slice(0, 4000);
  fs.writeFileSync(metaFile, JSON.stringify(record, null, 2));
  console.log(JSON.stringify(record));
})().catch((error) => { console.error(error.stack || error.message); process.exit(3); });
