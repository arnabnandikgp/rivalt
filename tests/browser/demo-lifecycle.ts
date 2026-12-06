import assert from "node:assert/strict";
import { chromium } from "playwright-core";

const browser = await chromium.launch({ channel: "chrome", headless: true });
try {
  const page = await browser.newPage();
  const errors: string[] = [];
  const wireVersions: number[] = [];
  page.on("request", request => {
    if (request.method() !== "POST" || new URL(request.url()).port !== "18121") return;
    const body = request.postDataJSON();
    if (body?.method === "sendTransaction") {
      // SIMD-0385 encodes the wire version in its first byte.
      wireVersions.push(Buffer.from(body.params[0], "base64")[0]);
    }
  });
  page.on("pageerror", (error) => {
    errors.push(error.message);
    console.error(error.message);
  });
  page.on("console", (msg) => {
    if (msg.type() === "error") console.error(msg.text());
  });
  await page.goto("http://127.0.0.1:18083");
  const status = page.getByRole("status");
  await page.waitForFunction(() => {
    const s = document.querySelector("[role=status]")?.textContent;
    return s && s !== "Connecting to local clearing";
  });
  assert.equal(await status.textContent(), "Ready");
  async function action(label: string) {
    const previous = await page.locator("footer code").first().textContent();
    await page.getByRole("button", { name: label, exact: true }).click();
    if(process.env.RIVALT_UNIFIED==="1" && ["Buy","Sell","Close position"].includes(label)) {
      const dialog=page.getByRole("dialog",{name:"Review market order"});
      await dialog.waitFor({timeout:10000});
      assert((await dialog.textContent())?.includes("Nominees"));
      await dialog.getByRole("button",{name:"Sign order"}).click();
    }
    await page.waitForFunction(
      (previous) => {
        const text = document.querySelector("[role=status]")?.textContent;
        return (
          (text === "Confirmed" &&
            document.querySelector("footer code")?.textContent !== previous) ||
          (text !== "Confirmed" &&
            text !== "Waiting for confirmation" &&
            text !== "Ready")
        );
      },
      previous,
      { timeout: 60_000 },
    );
    assert.equal(
      await status.textContent(),
      "Confirmed",
      label + ": " + (await status.textContent()),
    );
  }
  const balance = (field: string) =>
    page
      .getByText(field, { exact: true })
      .locator("xpath=following-sibling::dd[1]")
      .textContent();
  await action("Get test funds");
  assert.equal(await balance("Wallet collateral"), "10000 atoms");
  for (const [market, buy, sell] of [
    ["BTC", "103", "99"],
    ["ETH", "63", "59"],
  ]) {
    await page
      .getByLabel("Market", { exact: true })
      .selectOption({ label: market });
    await page.waitForFunction(
      () =>
        !document.querySelector<HTMLButtonElement>("section button")?.disabled,
    );
    const start = BigInt((await balance("Wallet collateral"))!.split(" ")[0]);
    await page.getByLabel("Collateral atoms").fill("1000");
    if (market === "BTC") {
      // Lose the confirmation response after the signed transaction was broadcast.
      let submitted = false;
      const endpoint = "http://127.0.0.1:18121/";
      await page.route(endpoint, async (route) => {
        const method = route.request().postDataJSON()?.method;
        if (method === "sendTransaction") submitted = true;
        if (submitted && method === "getSignatureStatuses")
          return route.abort();
        await route.continue();
      });
      await page.getByRole("button", { name: "Deposit", exact: true }).click();
      await page
        .getByRole("button", { name: "Check pending transaction" })
        .waitFor();
      const pending = await page.locator("footer code").first().textContent();
      assert.equal(
        await page
          .getByRole("button", { name: "Deposit", exact: true })
          .isDisabled(),
        true,
      );
      await page.unroute(endpoint);
      await page.reload();
      await page
        .getByRole("button", { name: "Check pending transaction" })
        .click();
      await page.waitForFunction(
        () =>
          document.querySelector("[role=status]")?.textContent === "Confirmed",
      );
      assert.equal(
        await page.locator("footer code").first().textContent(),
        pending,
      );
    } else await action("Deposit");
    assert.equal(await balance("Isolated cash"), "1000 atoms");
    await page.getByLabel("All-in limit, atoms").fill(buy);
    if(process.env.RIVALT_UNIFIED==="1"){
      await page.getByLabel("Execution policy").selectOption(market==="BTC"?"bestOfMenu":"explicit");
      if(market==="BTC") await page.getByLabel("Gross limit, atoms").fill(buy);
    }
    await action("Buy");
    assert.equal(await balance("Position"), "1 lots");
    await page.getByLabel("All-in limit, atoms").fill(sell);
    if(process.env.RIVALT_UNIFIED==="1") await page.getByLabel("Execution policy").selectOption("best");
    await action("Close position");
    assert.equal(await balance("Position"), "0 lots");
    await page.getByLabel("Collateral atoms").fill("900");
    await action("Withdraw");
    assert.equal(
      await balance("Wallet collateral"),
      String(start - 100n) + " atoms",
    );
  }
  const receipt = await page.locator("footer code").first().textContent();
  await page.reload();
  await page.waitForFunction(
    () => document.querySelector("[role=status]")?.textContent === "Ready",
  );
  assert.equal(
    await page.locator("footer code").first().textContent(),
    receipt,
  );
  assert.deepEqual(errors, []);
  assert(wireVersions.length >= 8);
  assert(wireVersions.every(version => version === 0x81));
  console.log("Observed " + wireVersions.length + " v1 wallet submissions.");
  console.log(
    "Confirmed BTC and ETH wallet deposits, opens, closes and withdrawals; receipt survived reload.",
  );
} finally {
  await browser.close();
}
