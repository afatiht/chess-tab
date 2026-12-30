// Web sürümünü derler: Swift → WebAssembly, küçültme, simgeler ve sürüm. Çıktı: web/dist
//   node web/build.mjs            (Swift 6.4 ve aynı sürümün wasm SDK'sı gerekir)
//   node web/build.mjs motor.wasm (motoru yeniden derlemeden, hazır dosyayla)
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const web = dirname(fileURLToPath(import.meta.url)), site = join(web, "site"), dist = join(web, "dist");
const run = (command, ...args) => execFileSync(command, args, { stdio: "inherit" });

let motor = process.argv[2];
if (!motor) {
  const sdk = process.env.SWIFT_SDK ?? "swift-6.4.4-RELEASE_wasm", scratch = join(web, "engine/.build");
  run("swift", "build", "--package-path", join(web, "engine"), "--swift-sdk", sdk, "-c", "release", "--scratch-path", scratch);
  motor = join(scratch, "release/ChessWeb.wasm");
}

rmSync(dist, { recursive: true, force: true });
mkdirSync(dist);
cpSync(site, dist, { recursive: true });

// Oyunun hızını değiştirmeden küçültür; hata ayıklama adları gider.
const optimizer = [process.env.WASM_OPT, join(web, "node_modules/.bin/wasm-opt")].find((path) => path && existsSync(path)) ?? "wasm-opt";
run(optimizer, "-O1", "--strip-debug", "--strip-producers", "--enable-bulk-memory", "--enable-sign-ext", "--enable-nontrapping-float-to-int",
  "--enable-mutable-globals", "--enable-multivalue", "--enable-reference-types", motor, "-o", join(dist, "chesstab.wasm"));

// Temalar, taş çizimleri ve müdavimler Swift'ten bir kez alınıp dosyaya yazılır.
const { start } = await import(join(site, "engine.js"));
const engine = await start(await WebAssembly.compile(readFileSync(join(dist, "chesstab.wasm"))));
const catalog = engine.takeText(engine.wasm.ct_catalog());

const digest = createHash("sha256").update(catalog);
for (const file of readdirSync(dist).sort()) digest.update(file).update(readFileSync(join(dist, file)));
const version = digest.digest("hex").slice(0, 12);
const release = readFileSync(join(web, "../VERSION"), "utf8").trim();
writeFileSync(join(dist, "catalog.js"), `export const version = ${JSON.stringify(release)};\nexport const catalog = ${catalog};\n`);

const files = ["./", ...readdirSync(dist).filter((file) => !["index.html", "sw.js", "_headers"].includes(file))];
const worker = join(dist, "sw.js");
writeFileSync(worker, readFileSync(worker, "utf8").replace("__VERSION__", version).replace('["__FILES__"]', JSON.stringify(files)));
console.log(`web/dist hazır: ${release} (${version}), ${files.length} dosya`);
