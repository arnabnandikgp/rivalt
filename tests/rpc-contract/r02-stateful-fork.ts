/** Signed LiteSVM differential on an atomic RPC snapshot. Funding and policy inputs are controlled. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { writeFileSync, readFileSync } from "node:fs";
import {
  address,
  getTransactionDecoder,
  lamports,
  type Address,
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { LiteSVM, FailedTransactionMetadata } from "litesvm";
import { signCanonicalInstructions } from "@rivalt/sdk";
import {
  getV03MarginDecoder,
  getV03IsolatedDecoder,
} from "@rivalt/sdk/v03-preparation";
import {
  getMarketRiskEntryDecoder,
  getMarketRiskEntryEncoder,
} from "../../packages/sdk/src/generatedV03Cross/accounts/marketRiskEntry.js";
import * as v from "@rivalt/sdk/v03";
import { payerKey } from "./harness.js";
import { svmInstructionError } from "./instruction-errors.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import { menuInstruction } from "./r02-stateful.js";
import type { RiskPage } from "@rivalt/sdk/v03-preparation";

export async function capture(
  x: SettlementHarness,
  pages: RiskPage[],
  margin: Address,
) {
  const input = [];
  for (const z of [1, 2, 3]) {
    const args = [false, BigInt(z), 1n] as const;
    input.push([
      await x.order(...args, [BigInt(z), 0n, 0n], true, pages),
      menuInstruction(
        await x.order(...args, undefined, true, pages),
        1n,
        [0n, 0n, 0n],
        [[z, 0, 0]],
      ),
    ]);
  }
  const keys = [
    ...new Set([
      ...input[0][0].accounts!.map((a) => a.address),
      x.payer.address,
    ]),
  ];
  const { value, context } = await x.main.rpc.call("getMultipleAccounts", [
    keys,
    { encoding: "base64", commitment: "confirmed" },
  ]);
  assert(value.every(Boolean));
  const pack = (ix: Instruction) => ({
    data: Buffer.from(ix.data!).toString("base64"),
    keys: ix.accounts!.map((a) => ({ address: a.address, role: a.role })),
  });
  writeFileSync(
    x.dir + "/fork-input.json",
    JSON.stringify({
      keys,
      value,
      slot: context.slot,
      time: await x.main.rpc.call("getBlockTime", [context.slot]),
      risk: x.risk,
      margin,
      position: x.makers[0].position,
      programs: x.makers.slice(0, 2).map((m) => m.producer),
      input: input.map((p) => p.map(pack)),
    }),
  );
}
async function replay(file: string) {
  const body = JSON.parse(readFileSync(file, "utf8")),
    payer = await payerKey();
  const owner = await Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v0.3/local-only/custody-owner")
      .digest(),
  );
  const rows = [];
  for (const index of [-7n, 0n, 11n])
    for (const held of [false, true])
      for (const z of [1, 2, 3]) {
        const outputs = [];
        for (const mode of [0, 1]) {
          const svm = new LiteSVM()
            .withSigverify(true)
            .withBlockhashCheck(true);
          svm.addProgramFromFile(
            v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
            mode
              ? (process.env.R03_LOCAL ? ".local/r03/elf/rivalt_v03_clearing.so" : ".local/r025/build/rivalt_v03_clearing.so")
              : ".local/v03/orders/rivalt_v03_clearing.so",
          );
          for (const [i, id] of body.programs.entries())
            svm.addProgramFromFile(
              id,
              ".local/v03/maker-" + (i ? "b" : "a") + "/rivalt_v03_maker.so",
            );
          for (const [i, addr] of body.keys.entries()) {
            const acc = body.value[i];
            let data = Buffer.from(acc.data[0], "base64");
            if (addr === body.risk) {
              const r = getMarketRiskEntryDecoder().decode(data);
              data = Buffer.from(
                getMarketRiskEntryEncoder().encode({
                  ...r,
                  fundingIndex: index,
                  settlementStatus: held ? 1 : r.settlementStatus,
                  isolatedDefault: held || r.isolatedDefault,
                  defaultEpoch: r.defaultEpoch + BigInt(held),
                  riskPolicyVersion: r.riskPolicyVersion + BigInt(held),
                }),
              );
            }
            svm.setAccount({
              address: address(addr),
              programAddress: address(acc.owner),
              lamports: lamports(BigInt(acc.lamports)),
              data,
              space: BigInt(data.length),
              executable: acc.executable,
            });
          }
          const clock = svm.getClock();
          clock.slot = BigInt(body.slot);
          clock.unixTimestamp = BigInt(body.time);
          svm.setClock(clock);
          const item = body.input[z - 1][mode],
            local = mode && process.env.R03_LOCAL ? await (await import("./r03-fork.js")).forkAccounting(svm,item.keys,body.margin) : undefined,
            ix = {
              programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
              accounts: local?.keys ?? item.keys,
              data: Buffer.from(item.data, "base64"),
            };
          const read = (k: Address) => {
            const a = svm.getAccount(k);
            assert(a.exists);
            return Buffer.from(a.data);
          };
          const digest = () =>
            Object.fromEntries(
              item.keys
                .filter((k: { role: number }) => k.role & 1)
                .map((k: { address: Address }) => [
                  k.address,
                  createHash("sha256").update(local?.economicBytes(k.address) ?? read(k.address)).digest("hex"),
                ]),
            );
          const position = () => ({
            trader: getV03MarginDecoder(6).decode(read(body.margin)).slots[0],
            maker: getV03IsolatedDecoder(6).decode(read(body.position)).core,
          });
          const before = digest(),
            pre = position();
          const signed = await signCanonicalInstructions(
            {
              async getLatestBlockhash() {
                return {
                  blockhash: svm.latestBlockhash(),
                  lastValidBlockHeight: 1000000n,
                };
              },
            },
            payer,
            [ix],
            {
              computeUnitLimit: 1400000,
              heapSize: 262144,
              loadedAccountsDataSizeLimit: 8388608,
            },
            [owner],
          );
          const result = svm.sendTransaction(
            getTransactionDecoder().decode(signed.transaction.serialize()),
          );
          const err =
            result instanceof FailedTransactionMetadata
              ? svmInstructionError(result)
              : null;
          const denied = held && z === 3;
          assert.deepEqual(
            err,
            denied ? { Custom: 6020 } : null,
            result.toString(),
          );
          const post = position(),
            after = digest();
          if (denied) assert.deepEqual(after, before);
          else
            for (const side of ["maker", "trader"] as const) {
              assert.equal(
                post[side].funding,
                pre[side].funding + pre[side].checkpoint - pre[side].q * index,
              );
              assert.equal(post[side].checkpoint, post[side].q * index);
            }
          outputs.push({ pre, post, after, err });
        }
        assert.deepEqual(outputs[0], outputs[1]);
        rows.push({ index, z, held, ...outputs[1] });
      }
  writeFileSync(
    file.replace("fork-input", "fork-results"),
    JSON.stringify(rows, (_, v) => (typeof v === "bigint" ? String(v) : v)),
  );
  console.log(rows.length, "pairs matched");
}
if (process.argv[1]?.endsWith("r02-stateful-fork.ts"))
  await replay(process.argv[2]);
