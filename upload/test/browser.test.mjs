// End-to-end test in a real (headless) Chrome: pick files, tick consent, share, get a delete code, delete.
//   node test/browser.test.mjs <page url> recording.fit [more.fit or .zip ...] [--keep] [--shot out.png]
// --keep leaves the upload on the server (prints the code) instead of deleting it.
import puppeteer from "puppeteer-core";
import assert from "assert";

const args = process.argv.slice(2);
const keep = args.includes("--keep");
const shotAt = args.indexOf("--shot");
const shot = shotAt >= 0 ? args[shotAt + 1] : null;
const url = args[0];
const files = args.slice(1).filter((a, i, all) => !a.startsWith("--") && all[i - 1] !== "--shot");
const chrome = process.env.CHROME || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";

const browser = await puppeteer.launch({ executablePath: chrome, headless: true });
const page = await browser.newPage();
await page.setViewport({ width: 900, height: 1400 });
const problems = [];
page.on("pageerror", (e) => problems.push("page error: " + e.message));
page.on("console", (m) => m.type() === "error" && problems.push("console: " + m.text()));
// record exactly what the page sends, to prove nothing extra leaves the browser
const sent = [];
page.on("request", (r) => r.method() === "POST" && sent.push({ url: r.url(), bytes: (r.postData() || "").length }));

await page.goto(url, { waitUntil: "networkidle0" });
assert.strictEqual(await page.$eval("#send", (b) => b.disabled), true, "share button starts disabled");

await (await page.$("#pick")).uploadFile(...files);
await page.waitForFunction(() => document.querySelectorAll("#files li").length > 0 && document.getElementById("status").textContent === "", { timeout: 60000 });
const rows = await page.$$eval("#files li", (ls) => ls.map((l) => l.className + ": " + l.textContent));
rows.forEach((r) => console.log("  " + r));
const good = rows.filter((r) => r.startsWith("good")).length;
assert(good > 0, "at least one recording accepted");
assert.strictEqual(await page.$eval("#send", (b) => b.disabled), true, "still disabled until consent is ticked");

await page.select("#height", "170-179 cm");
await page.select("#wrist", "left");
await page.click("input[name=choice][value=private]");
await page.click("#adult");
await page.click("#agree");
assert.strictEqual(await page.$eval("#send", (b) => b.disabled), false, "enabled after consent");
if (shot) await page.screenshot({ path: shot, fullPage: true });
await page.click("#send");
await page.waitForFunction(() => !document.getElementById("thanks").hidden || /Stopped/.test(document.getElementById("status").textContent), { timeout: 180000 });
const status = await page.$eval("#status", (e) => e.textContent);
assert(!/Stopped/.test(status), status);
const code = await page.$eval("#code", (e) => e.textContent);
const count = await page.$eval("#count", (e) => e.textContent);
assert(/^[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$/.test(code), "delete code shown: " + code);
console.log(`shared ${count}, delete code ${keep ? code : "received"}; ${sent.length} uploads sent`);
assert.strictEqual(sent.length, good, "one upload per accepted recording");

if (!keep) {
  await page.type("#delcode", code);
  await page.click("#delete");
  await page.waitForFunction(() => document.getElementById("delstatus").textContent.length > 12, { timeout: 60000 });
  const del = await page.$eval("#delstatus", (e) => e.textContent);
  console.log("delete: " + del);
  assert(del.startsWith("Deleted " + good), del);
  // a second try must find nothing (the server answers 404, which the browser logs; that one is expected)
  const before = problems.length;
  await page.click("#delete");
  await page.waitForFunction(() => /No recordings found/.test(document.getElementById("delstatus").textContent), { timeout: 60000 });
  problems.length = before;
  console.log("second delete correctly finds nothing");
}
assert.deepStrictEqual(problems, [], "no browser errors");
await browser.close();
console.log("PASS");
