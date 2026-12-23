import { getV03IsolatedDecoder } from "./gpr3-layout.js";
import { fundLocalWallet } from "./local-sol.js";
import { getV03MarginDecoder } from "@rivalt/sdk/v03-preparation";
import { clearingSchema } from "./v03-profile.js";
/** P02 lifecycle with the fresh v0.3 program, executed by SVM or signed RPC. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { writeFileSync } from "node:fs";
import {
  getAddressEncoder,
  getProgramDerivedAddress,
  getTransactionDecoder,
  lamports,
  type Address,
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import {
  getCreateAccountInstruction,
  getTransferSolInstruction,
} from "@solana-program/system";
import {
  getInitializeMint2Instruction,
  getInitializeAccount3Instruction,
  getMintToInstruction,
  getTransferCheckedInstruction,
  getTokenDecoder,
  TOKEN_PROGRAM_ADDRESS,
} from "@solana-program/token";
import { LiteSVM, FailedTransactionMetadata } from "litesvm";
import { signCanonicalInstructions } from "@rivalt/sdk";
import * as v from "@rivalt/sdk/v03";
import { signBankTransaction } from "./v03-funding-bank.js";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import {
  assertInstructionError,
  svmInstructionError,
  type ExpectedInstructionError,
} from "./instruction-errors.js";
import { payerKey, type Harness } from "./harness.js";

const program = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const actor = (role: string) =>
  Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v0.3/local-only/" + role)
      .digest(),
  );
const keyBytes = (key: Address) =>
  Uint8Array.from(getAddressEncoder().encode(key));
const numberSeed = (value: number, width: number) => {
  const b = Buffer.alloc(width);
  b.writeUIntLE(value, 0, width);
  return b;
};
const pda = async (...parts: (string | Uint8Array)[]) =>
  (
    await getProgramDerivedAddress({
      programAddress: program,
      seeds: parts.map((s) => (typeof s === "string" ? Buffer.from(s) : s)),
    })
  )[0];

async function scenario(h: Harness, payer: Keypair) {
  const gov = await actor("governance"),
    owner = await actor("custody-owner"),
    delegate = await actor("delegate");
  const mint = await actor("mint"),
    badMint = await actor("second-mint"),
    wallet = await actor("wallet");
  const zero = numberSeed(0, 2),
    key = keyBytes(owner.address);
  const protocol = await pda("cfg"),
    domain = await pda("domain", zero),
    ledger = await pda("cash", zero, zero);
  const vaultAuthority = await pda("vault_auth", zero, zero),
    vault = await pda("vault", zero, zero, keyBytes(mint.address));
  const cross = await pda("margin", key, numberSeed(0, 4)),
    isolated = await pda("margin", key, numberSeed(1, 4));
  const btc = await pda("market", numberSeed(0, 4)),
    eth = await pda("market", numberSeed(1, 4));
  const marketStates = await Promise.all(
    Array.from({ length: 17 }, (_, id) => pda("mstate", numberSeed(id, 4))),
  );
  const position = await pda("iso", keyBytes(isolated), numberSeed(0, 4), zero);
  const role = await pda(
    "role",
    zero,
    numberSeed(0, 4),
    Uint8Array.of(1),
    keyBytes(delegate.address),
  );
  const tracked = [
    protocol,
    domain,
    ledger,
    vault,
    btc,
    eth,
    ...marketStates.slice(0, 2),
    role,
    cross,
    isolated,
    position,
    wallet.address,
  ];
  const bytes = async () =>
    Promise.all(
      tracked.map(async (id) => (await h.read(id))?.toString("base64") ?? null),
    );
  const reject = async (
    label: string,
    ix: Instruction[],
    signers: Keypair[],
    error: ExpectedInstructionError,
  ) => {
    const before = await bytes();
    await h.send(label, ix, signers, error);
    assert.deepEqual(await bytes(), before, label);
  };
  const raw = async (id: Address) => {
    const b = await h.read(id);
    assert(b, id);
    return b;
  };
  const margin = async (id: Address) =>
    getV03MarginDecoder(clearingSchema).decode(await raw(id));
  const balances = async () => [
    getTokenDecoder().decode(await raw(wallet.address)).amount,
    getTokenDecoder().decode(await raw(vault)).amount,
    v.getCashLedgerDecoder().decode(await raw(ledger)).activeAtoms,
    (await margin(cross)).cash,
    (await margin(isolated)).cash,
    getV03IsolatedDecoder(clearingSchema).decode(await raw(position)).cash,
  ];
  const cash = {
    owner,
    domain,
    ledger,
    vaultAuthority,
    vault,
    mint: mint.address,
    wallet: wallet.address,
    margin: cross,
  };
  await h.send(
    "fund named actors",
    [gov, owner, delegate].map((w) =>
      getTransferSolInstruction({
        source: payer,
        destination: w.address,
        amount: 200_000_000n,
      }),
    ),
  );
  await h.send(
    "mint and wallet bootstrap",
    [
      getCreateAccountInstruction({
        payer,
        newAccount: mint,
        lamports: await h.rent(82),
        space: 82n,
        programAddress: TOKEN_PROGRAM_ADDRESS,
      }),
      getInitializeMint2Instruction({
        mint: mint.address,
        decimals: 6,
        mintAuthority: payer.address,
      }),
      getCreateAccountInstruction({
        payer,
        newAccount: wallet,
        lamports: await h.rent(165),
        space: 165n,
        programAddress: TOKEN_PROGRAM_ADDRESS,
      }),
      getInitializeAccount3Instruction({
        account: wallet.address,
        mint: mint.address,
        owner: owner.address,
      }),
      getMintToInstruction({
        mint: mint.address,
        token: wallet.address,
        mintAuthority: payer,
        amount: 2_000_000n,
      }),
    ],
    [mint, wallet],
  );
  await h.send(
    "second mint fixture",
    [
      getCreateAccountInstruction({
        payer,
        newAccount: badMint,
        lamports: await h.rent(82),
        space: 82n,
        programAddress: TOKEN_PROGRAM_ADDRESS,
      }),
      getInitializeMint2Instruction({
        mint: badMint.address,
        decimals: 6,
        mintAuthority: payer.address,
      }),
    ],
    [badMint],
  );
  await reject(
    "foreign governance",
    [v.getInitializeProtocolInstruction({ governance: delegate, protocol })],
    [delegate],
    6001,
  );
  await h.send(
    "initialize protocol",
    [v.getInitializeProtocolInstruction({ governance: gov, protocol })],
    [gov],
  );
  await h.send(
    "initialize shard zero",
    [
      v.getInitializeDomainInstruction({
        governance: gov,
        protocol,
        mint: mint.address,
        domain,
        vaultAuthority,
        vault,
        ledger,
        id: 0,
      }),
    ],
    [gov],
  );
  const list = (market: Address, id: number) =>
    v.getListMarketInstruction({
      governance: gov,
      protocol,
      domain,
      market,
      marketState: marketStates[id],
      id,
      crossEligible: 1,
    });
  await h.send("list BTC pending", [list(btc, 0)], [gov]);
  const govern = {
    governance: gov,
    protocol,
    domain,
    market: btc,
    marketState: marketStates[0],
  };
  const riskFeed = (await actor("risk-feed")).address;
  const configure = (revision: bigint) =>
    v.getConfigureMarketInstruction({
      ...govern,
      riskFeed,
      initialBps: 1000,
      maintenanceBps: 500,
      revision,
    });
  const status = (revision: bigint, status: number) =>
    v.getSetMarketStatusInstruction({ ...govern, revision, status });
  await h.send("configure pending BTC", [configure(1n)], [gov]);
  await reject("stale configuration revision", [configure(1n)], [gov], 6007);
  await h.send("halt pending market", [status(2n, 1)], [gov]);
  await reject("configuration while halted", [configure(3n)], [gov], 6007);
  await reject("premature trading activation", [status(3n, 2)], [gov], 6007);
  await h.send("restore pending market", [status(3n, 0)], [gov]);
  assert.equal(
    v.getMarketStateDecoder().decode(await raw(marketStates[0])).revision,
    4n,
  );
  await h.send(
    "grant scoped reporter",
    [
      v.getGrantRoleInstruction({
        governance: gov,
        protocol,
        domain,
        market: btc,
        role,
        tag: 1,
        key: delegate.address,
        expiry: 4_000_000_000n,
      }),
    ],
    [gov],
  );
  await reject(
    "expired role update",
    [
      v.getUpdateRoleInstruction({
        governance: gov,
        protocol,
        domain,
        role,
        expiry: -1n,
      }),
    ],
    [gov],
    6001,
  );
  await h.send(
    "revoke reporter",
    [
      v.getUpdateRoleInstruction({
        governance: gov,
        protocol,
        domain,
        role,
        expiry: 0n,
      }),
    ],
    [gov],
  );
  assert.equal(v.getRoleDecoder().decode(await raw(role)).enabled, 0);
  await h.send(
    "create cross",
    [
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: cross,
        id: 0,
        mode: 1,
      }),
    ],
    [owner],
  );
  await h.send(
    "create isolated",
    [
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: isolated,
        id: 1,
        mode: 0,
      }),
    ],
    [owner],
  );
  await h.send(
    "create isolated BTC",
    [
      v.getCreateIsolatedPositionInstruction({
        owner,
        margin: isolated,
        market: btc,
        position,
        subId: 0,
      }),
    ],
    [owner],
  );
  const original = await raw(cross);
  assert.equal((await margin(cross)).kind, 0);
  assert.equal((await margin(cross)).homeShard, 0);
  await h.send("list ETH after both accounts", [list(eth, 1)], [gov]);
  assert.deepEqual(await raw(cross), original);
  await h.send(
    "attach later market",
    [v.getAttachCrossMarketInstruction({ owner, margin: cross, market: eth })],
    [owner],
  );
  await reject(
    "duplicate cross market",
    [v.getAttachCrossMarketInstruction({ owner, margin: cross, market: eth })],
    [owner],
    6007,
  );
  assert.equal((await raw(cross)).length, original.length);
  assert.deepEqual(
    (await margin(cross)).slots.map((s) => s.market),
    [1],
  );
  await h.send(
    "register trade delegate",
    [
      v.getSetDelegateInstruction({
        owner,
        margin: cross,
        key: delegate.address,
        expiry: 4_000_000_000n,
        flags: 1,
      }),
    ],
    [owner],
  );
  await reject(
    "wrong collateral mint",
    [v.getDepositInstruction({ ...cash, mint: badMint.address, amount: 1n })],
    [owner],
    6003,
  );
  await reject(
    "delegate cannot withdraw",
    [v.getWithdrawInstruction({ ...cash, owner: delegate, amount: 1n })],
    [delegate],
    "InvalidSeeds",
  );
  await reject(
    "zero deposit",
    [v.getDepositInstruction({ ...cash, amount: 0n })],
    [owner],
    6009,
  );
  await h.send(
    "single atom deposit",
    [v.getDepositInstruction({ ...cash, amount: 1n })],
    [owner],
  );
  await h.send(
    "deposit USDC",
    [v.getDepositInstruction({ ...cash, amount: 999_999n })],
    [owner],
  );
  assert.deepEqual(await balances(), [
    1_000_000n,
    1_000_000n,
    1_000_000n,
    1_000_000n,
    0n,
    0n,
  ]);
  await h.send(
    "unallocated token donation",
    [
      getTransferCheckedInstruction({
        source: wallet.address,
        mint: mint.address,
        destination: vault,
        authority: owner,
        amount: 7n,
        decimals: 6,
      }),
    ],
    [owner],
  );
  const xfer = (amount: bigint) =>
    v.getTransferInternalCashInstruction({
      owner,
      source: cross,
      destination: isolated,
      amount,
    });
  await h.send("fund isolated root", [xfer(400_000n)], [owner]);
  const alloc = (amount: bigint, toPosition: boolean) =>
    v.getMoveIsolatedCashInstruction({
      owner,
      margin: isolated,
      position,
      amount,
      toPosition,
    });
  await h.send("allocate isolated capital", [alloc(250_000n, true)], [owner]);
  assert.deepEqual(await balances(), [
    999_993n,
    1_000_007n,
    1_000_000n,
    600_000n,
    150_000n,
    250_000n,
  ]);
  await reject(
    "atomic overspend after internal transfer",
    [xfer(1n), v.getWithdrawInstruction({ ...cash, amount: 600_000n })],
    [owner],
    6009,
  );
  await reject(
    "reject nonempty close",
    [v.getCloseEmptyMarginInstruction({ owner, margin: isolated })],
    [owner],
    6012,
  );
  await h.send(
    "withdraw cross cash",
    [v.getWithdrawInstruction({ ...cash, amount: 600_000n })],
    [owner],
  );
  await h.send("deallocate isolated", [alloc(250_000n, false)], [owner]);
  await h.send(
    "withdraw isolated",
    [v.getWithdrawInstruction({ ...cash, margin: isolated, amount: 400_000n })],
    [owner],
  );
  assert.deepEqual(await balances(), [1_999_993n, 7n, 0n, 0n, 0n, 0n]);
  await h.send(
    "close empty isolated child",
    [
      v.getCloseIsolatedPositionInstruction({
        owner,
        margin: isolated,
        position,
      }),
    ],
    [owner],
  );
  await h.send(
    "close empty isolated root",
    [v.getCloseEmptyMarginInstruction({ owner, margin: isolated })],
    [owner],
  );
  assert.equal((await margin(isolated)).closed, 1);
  await reject(
    "closed identity rejects new deposit",
    [v.getDepositInstruction({ ...cash, margin: isolated, amount: 1n })],
    [owner],
    6005,
  );
  await reject(
    "recreate closed isolated ID",
    [
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: isolated,
        id: 1,
        mode: 0,
      }),
    ],
    [owner],
    0,
  );
  const attach = (market: Address) =>
    v.getAttachCrossMarketInstruction({ owner, margin: cross, market });
  const extra = await Promise.all(
    Array.from({ length: 15 }, (_, offset) =>
      pda("market", numberSeed(2 + offset, 4)),
    ),
  );
  // The registry may grow beyond the capacity of any individual account.
  for (let i = 0; i < extra.length; i += 3) {
    const group = extra.slice(i, i + 3);
    await h.send(
      "list pending markets " + (i + 2) + " through " + (i + group.length + 1),
      group.map((id, j) => list(id, i + j + 2)),
      [gov],
    );
  }
  await h.send(
    "fill remaining packed slots",
    [attach(btc), ...extra.slice(0, 14).map(attach)],
    [owner],
  );
  await reject(
    "seventeenth occupied market",
    [attach(extra[14])],
    [owner],
    6011,
  );
  const packed = await margin(cross);
  assert.deepEqual(
    packed.slots.map((s) => s.market),
    Array.from({ length: 16 }, (_, i) => i),
  );
  assert.equal((await raw(cross)).length, original.length);
  const data = await Promise.all(
    tracked.map(async (id) => ({
      id,
      bytes: await raw(id),
      rent: (await h.rent((await raw(id)).length)).toString(),
    })),
  );
  return {
    accounts: data.map(({ id, bytes, rent }) => ({
      id,
      size: bytes.length,
      rent,
      sha256: createHash("sha256").update(bytes).digest("hex"),
    })),
    identities: {
      domain,
      owner: owner.address,
      cross,
      isolated,
      position,
      wallet: wallet.address,
      vault,
    },
    balances: (await balances()).map(String),
  };
}

const runtime = process.argv[2];
const dir = process.env.RIVALT_RUN_DIR!;
assert(dir && ["svm", "rpc"].includes(runtime));
const stats: Record<string, unknown>[] = [];
if (runtime === "svm") {
  const payer = await actor("svm-payer"),
    svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
  svm.addProgramFromFile(program, process.env.RIVALT_V03_ELF!);
  fundLocalWallet(svm, payer.address, lamports(5_000_000_000n));
  const guardElf = process.env.RIVALT_V03_DEFAULT_GUARD_ELF;
  const guardLabels = ["deposit USDC", "fund isolated root", "allocate isolated capital", "withdraw cross cash"];
  const guarded: { label: string; bytes: number; cu: number; error: number }[] = [];
  const h: Harness = {
    async read(id) {
      const a = svm.getAccount(id);
      return a.exists ? Buffer.from(a.data) : null;
    },
    async rent(size) {
      return svm.minimumBalanceForRentExemption(BigInt(size));
    },
    async send(label, ix, signers = [], error) {
      svm.expireBlockhash();
      const { transaction, wireBytes } = await signCanonicalInstructions(
        {
          async getLatestBlockhash() {
            return {
              blockhash: svm.latestBlockhash(),
              lastValidBlockHeight: 1_000_000n,
            };
          },
        },
        payer,
        ix,
        {
          computeUnitLimit: 600_000,
          loadedAccountsDataSizeLimit: 8 * 1024 * 1024,
        },
        signers,
      );
      assert.equal(transaction.version, 1);
      const keys = transaction.message.staticAccountKeys;
      const preBytes = keys.reduce((n, k) => {
        const a = svm.getAccount(k.address);
        return n + (a.exists ? a.data.length : 0);
      }, 0);
      if (guardElf && guardLabels.includes(label)) {
        assert.equal(clearingSchema, 1);
        const disabled = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
        disabled.addProgramFromFile(program, guardElf);
        disabled.setClock(svm.getClock());
        // Prestate comes from successful signed setup in the enabled bank.
        const saved = keys.map(({address}) => svm.getAccount(address));
        for (const account of saved) {
          if (account.exists && !account.executable)
            disabled.setAccount(account);
        }
        const attempt = await signBankTransaction(disabled, payer, [...ix], [...signers]);
        const refusal = disabled.sendTransaction(attempt.tx);
        assert(refusal instanceof FailedTransactionMetadata, label);
        assertInstructionError(svmInstructionError(refusal), 6000, label);
        for (const account of saved) {
          if (account.exists && !account.executable && account.address !== payer.address)
            assert.deepEqual(disabled.getAccount(account.address), account, label);
        }
        guarded.push({ label, bytes: attempt.wire.length, cu: Number(refusal.meta().computeUnitsConsumed()), error: 6000 });
      }
      const result = svm.sendTransaction(
        getTransactionDecoder().decode(transaction.serialize()),
      );
      if (error === undefined)
        assert(
          !(result instanceof FailedTransactionMetadata),
          label +
            ": " +
            (result instanceof FailedTransactionMetadata
              ? result.meta().logs().join("\n")
              : ""),
        );
      else {
        assert(result instanceof FailedTransactionMetadata, label);
        assertInstructionError(svmInstructionError(result), error, label);
      }
      const meta =
        result instanceof FailedTransactionMetadata ? result.meta() : result;
      stats.push({
        label,
        bytes: wireBytes,
        keys: keys.length,
        writable: keys.filter((_, i) =>
          transaction.message.isAccountWritable(i),
        ).length,
        namedPrestateBytes: preBytes,
        cu: Number(meta.computeUnitsConsumed()),
        error: error ?? null,
      });
    },
  };
  if (process.env.RIVALT_V03_DEFAULT === "1") {
    const gov = await actor("governance");
    fundLocalWallet(svm, gov.address, lamports(100_000_000n));
    const protocol = await pda("cfg");
    await h.send(
      "default rejects custody bootstrap",
      [v.getInitializeProtocolInstruction({ governance: gov, protocol })],
      [gov],
      6000,
    );
    assert.equal(await h.read(protocol), null);
    writeFileSync(dir + "/default-gate.json", JSON.stringify(stats, null, 2));
  } else {
    const result = await scenario(h, payer);
    if (guardElf) {
      assert.deepEqual(guarded.map(check => check.label), guardLabels);
      writeFileSync(dir + "/funded-release-guards.json", JSON.stringify(guarded));
    }
    writeFileSync(
      dir + "/custody.json",
      JSON.stringify(
        { backend: runtime, ...result, stats },
        null,
        2,
      ),
    );
  }
} else {
  const { h, rpc, checks, flush, ws } = await openCanonicalRpcHarness(
    process.env.RIVALT_RPC_URL!,
    process.env.RIVALT_WS_URL!,
    dir,
    { deferFinality: true },
  );
  try {
    const started = performance.now();
    const result = await scenario(h, await payerKey());
    const confirmedElapsedMs = performance.now() - started;
    await flush();
    for (const account of result.accounts) {
      const snapshot = await rpc.call("getAccountInfo", [
        account.id,
        { commitment: "finalized", encoding: "base64" },
      ]);
      const digest = createHash("sha256")
        .update(Buffer.from(snapshot.value.data[0], "base64"))
        .digest("hex");
      assert.equal(digest, account.sha256);
    }
    writeFileSync(
      dir + "/custody.json",
      JSON.stringify(
        { backend: runtime, ...result, confirmedElapsedMs, stats: checks },
        null,
        2,
      ),
    );
  } finally {
    try {
      await flush();
    } finally {
      ws.close();
    }
  }
}
