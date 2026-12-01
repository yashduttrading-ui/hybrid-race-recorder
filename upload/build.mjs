// Build the upload page into dist/: the page, the browser script, and the server (_worker.js).
import { build } from "esbuild";
import fs from "fs";
fs.rmSync("dist", { recursive: true, force: true });
fs.mkdirSync("dist");
fs.copyFileSync("public/index.html", "dist/index.html");
await build({ entryPoints: ["src/client.js"], bundle: true, format: "esm", minify: true, target: "es2022", outfile: "dist/app.js" });
await build({ entryPoints: ["src/worker.js"], bundle: true, format: "esm", target: "es2022", outfile: "dist/_worker.js" });
console.log("built", fs.readdirSync("dist").map((f) => f + " " + fs.statSync("dist/" + f).size).join(", "));
