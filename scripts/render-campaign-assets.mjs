import { mkdir } from "node:fs/promises";
import { fileURLToPath, pathToFileURL } from "node:url";
import path from "node:path";
import { chromium } from "playwright";

const repositoryRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const source = path.join(repositoryRoot, "docs/campaign/2026-08-tester-campaign/source/social-assets.html");
const assetDirectory = path.join(repositoryRoot, "docs/campaign/2026-08-tester-campaign/assets");

const outputs = [
  { id: "live-evidence", width: 1600, height: 900, file: "live-evidence-1600x900.png" },
  { id: "native-mac-carousel", width: 1080, height: 1350, file: "native-mac-carousel-1080x1350.png" },
  { id: "tool-challenge", width: 1600, height: 900, file: "tool-challenge-1600x900.png" },
  { id: "tester-card", width: 1080, height: 1350, file: "tester-card-1080x1350.png" },
  { id: "progress", width: 1080, height: 1350, file: "progress-1080x1350.png" },
  { id: "story", width: 1080, height: 1920, file: "story-1080x1920.png" }
];

const browser = await chromium.launch({ headless: true });

try {
  await mkdir(assetDirectory, { recursive: true });

  for (const output of outputs) {
    const context = await browser.newContext({
      viewport: { width: output.width, height: output.height },
      deviceScaleFactor: 1
    });
    const page = await context.newPage();
    await page.goto(pathToFileURL(source).href, { waitUntil: "load" });
    await page.evaluate(async () => {
      await document.fonts.ready;
      await Promise.all([...document.images].map((image) => image.decode()));
    });

    await page.locator(".frame").evaluateAll((frames, targetId) => {
      for (const frame of frames) {
        frame.hidden = frame.id !== targetId;
      }
    }, output.id);

    const target = page.locator(`#${output.id}`);
    await target.waitFor({ state: "visible" });
    await target.screenshot({ path: path.join(assetDirectory, output.file) });
    await context.close();
    console.log(`Rendered ${output.file}`);
  }
} finally {
  await browser.close();
}
