import { createHash } from "node:crypto";
import { createServer } from "node:http";
import { readFileSync } from "node:fs";
import {
  AccountRole,
  address,
  getAddressDecoder,
  getBase58Encoder,
  type Address,
  type Instruction,
} from "@solana/kit";
import {
  AddressLookupTableProgram,
  Keypair,
  PublicKey,
  type TransactionInstruction,
} from "@solana/web3.js";
import {
  getCreateAccountInstruction,
  getTransferSolInstruction,
} from "@solana-program/system";
import {
  getCreateAssociatedTokenInstruction,
  getCreateAssociatedTokenIdempotentInstruction,
  getInitializeMint2Instruction,
  getMintToInstruction,
  TOKEN_PROGRAM_ADDRESS,
} from "@solana-program/token";
import * as c from "@rivalt/sdk";
import * as maker from "@rivalt/sdk/v03-maker";
import * as oracle from "@rivalt/sdk/v03-test-oracle";
import { flatBook, publishFlatPrice } from "@rivalt/maker-kit";
import {
  account,
  key,
  LocalChain,
  marketAccounts,
  pda,
  shard,
  u32,
  uiOrigin,
  walletAccount,
  type Market,
  type Venue,
} from "./chain.js";

const chain = new LocalChain();
const payer = await Keypair.fromSecretKey(
  Uint8Array.from(JSON.parse(readFileSync(".local/keys/payer.json", "utf8"))),
);
const governance = await Keypair.fromSeed(
  createHash("sha256").update("rivalt/v0.3/local-only/governance").digest(),
);
const publisher = await Keypair.generate();
const mintSigner = await Keypair.generate();
const mint = mintSigner.address;
const protocol = await account("cfg"),
  domain = await account("domain", shard);
const signing = await account("sign", key(domain)),
  vaultAuthority = await account("vault_auth", shard, shard);
const vault = await account("vault", shard, shard, key(mint)),
  ledger = await account("cash", shard, shard);
const genesis: string = await chain.rpc.call("getGenesisHash");
const send = (instructions: Instruction[], signers: Keypair[] = []) =>
  chain.send(payer, instructions, signers);
const grantSol = (destination: Address, amount: bigint) =>
  getTransferSolInstruction({ source: payer, destination, amount });
if (await chain.bytes(protocol))
  throw Error("The demo requires a fresh local genesis");
await send(
  [
    grantSol(governance.address, 2_000_000_000n),
    grantSol(publisher.address, 50_000_000n),
    getCreateAccountInstruction({
      payer,
      newAccount: mintSigner,
      lamports: BigInt(
        await chain.rpc.call("getMinimumBalanceForRentExemption", [82]),
      ),
      space: 82n,
      programAddress: TOKEN_PROGRAM_ADDRESS,
    }),
    getInitializeMint2Instruction({
      mint,
      decimals: 6,
      mintAuthority: payer.address,
    }),
  ],
  [mintSigner],
);
await send(
  [
    c.getInitializeProtocolInstruction({ governance, protocol }),
    c.getInitializeDomainInstruction({
      governance,
      protocol,
      mint,
      domain,
      vault,
      vaultAuthority,
      ledger,
      id: 0,
    }),
    c.getInitializeSigningDomainInstruction({
      governance,
      protocol,
      domain,
      signing,
      genesis: getBase58Encoder().encode(genesis),
    }),
  ],
  [governance],
);

async function giveTokens(owner: Address, amount: bigint) {
  const ata = await walletAccount(owner, mint);
  return send([
    getCreateAssociatedTokenIdempotentInstruction({ payer, owner, mint, ata }),
    getMintToInstruction({ mint, token: ata, mintAuthority: payer, amount }),
  ]);
}
const publications: Array<() => Promise<unknown>> = [];
async function seedMarket(
  id: number,
  symbol: string,
  anchor: bigint,
): Promise<Market> {
  const base = await marketAccounts(id);
  const { market, marketState, risk, layout, fees, budget, settlement } = base;
  const mid = u32(id),
    init = { governance, protocol, domain, market, marketState };
  const feed = await pda(
    oracle.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
    "mark",
    key(publisher.address),
    mid,
  );
  const insurance = await account("ins", mid);
  await send(
    [
      c.getListMarketInstruction({ ...init, id, crossEligible: 1 }),
      oracle.getInitializeInstruction({
        authority: publisher,
        feed,
        market: id,
      }),
      c.getConfigureMarketInstruction({
        ...init,
        revision: 1n,
        riskFeed: feed,
        initialBps: 1000,
        maintenanceBps: 500,
      }),
      c.getInitializeLocalRiskInstruction({
        ...init,
        risk,
        confidenceBps: 100,
      }),
    ],
    [governance, publisher],
  );
  const funding = await account("fund", mid),
    accumulator = await account("fund_acc", mid);
  const role = await account(
    "role",
    shard,
    mid,
    Uint8Array.of(1),
    key(publisher.address),
  );
  await send(
    [
      c.getInitializeFundingInstruction({
        ...init,
        risk,
        funding,
        accumulator,
        compressed: false,
        impactAtoms: 150n,
        hourlyCapBps: 100,
        maxDeviationBps: 2500,
        universeRevision: 1n,
        makers: [100 + id * 10, 101 + id * 10, 102 + id * 10],
      }),
      c.getGrantRoleInstruction({
        ...init,
        role,
        tag: 1,
        key: publisher.address,
        expiry: 4_000_000_000n,
      }),
    ],
    [governance],
  );
  async function mark() {
    const old = oracle
      .getLocalMarkDecoder()
      .decode(
        await chain.read(feed, oracle.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS),
      );
    await send(
      [
        oracle.getPublishInstruction({
          authority: publisher,
          feed,
          expected: old.sequence,
          price: anchor * 1_000_000n,
          confidence: 0n,
        }),
      ],
      [publisher],
    );
    await send([
      c.getRefreshFundingMarkInstruction({ ...init, risk, feed, funding }),
    ]);
  }
  await mark();
  publications.push(mark);
  await send(
    [
      c.getInitializeMarketReservesInstruction({
        ...init,
        mint,
        insurance,
        fees,
        settlement,
        insuranceVault: await account("ins_vault", mid, key(mint)),
        insuranceAuthority: await account("ins_auth", mid),
      }),
      c.getConfigureRiskLayoutInstruction({
        ...init,
        layout,
        shards: 1,
        tickWidth: 1_000_000_000_000_000n,
        cohortBaseCap: 100_000n,
      }),
      c.getInitializeExposureBudgetInstruction({
        ...init,
        budget,
        maximum: 3_000n,
        makerStressBps: 200,
      }),
    ],
    [governance],
  );

  await giveTokens(payer.address, 10_000n);
  await send([
    c.getTopUpInsuranceInstruction({
      domain,
      market,
      insurance,
      mint,
      funder: payer,
      insuranceVault: await account("ins_vault", mid, key(mint)),
      insuranceAuthority: await account("ins_auth", mid),
      source: await walletAccount(payer.address, mint),
      amount: 10_000n,
    }),
  ]);
  const nominees: c.V03NomineeAccounts[] = [];
  for (let i = 0; i < 3; i++) {
    const owner = await Keypair.generate(),
      regId = 100 + id * 10 + i;
    const producer =
      i === 1
        ? address("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe")
        : maker.RIVALT_V03_MAKER_PROGRAM_ADDRESS;
    const programData = getAddressDecoder().decode(
      (await chain.bytes(producer))!.slice(4, 36),
    );
    const approvedHash = createHash("sha256")
      .update((await chain.bytes(programData))!)
      .digest();
    const registration = await account("maker", u32(regId)),
      margin = await account("margin", key(owner.address), u32(regId));
    const position = await account("iso", key(margin), mid, shard),
      lane = await account("maker_cap", u32(regId), mid, shard);
    const record = await account("exec", key(position));
    const book = await pda(producer, "book", key(owner.address), key(position)),
      price = await pda(producer, "price", key(book));
    const nominee = {
      id: regId,
      producer,
      programData,
      registration,
      lane,
      position,
      record,
      book,
      price,
    };
    await send([grantSol(owner.address, 100_000_000n)]);
    await giveTokens(owner.address, 200_000n);
    await send(
      [
        c.getRegisterMakerInstruction({
          governance,
          protocol,
          owner,
          domain,
          margin,
          registration,
          producer,
          programData,
          id: regId,
          approvedHash,
        }),
        c.getDepositInstruction({
          owner,
          domain,
          margin,
          ledger,
          vault,
          vaultAuthority,
          mint,
          wallet: await walletAccount(owner.address, mint),
          amount: 200_000n,
        }),
      ],
      [governance, owner],
    );
    await send(
      [
        maker.getCreateBookInstruction(
          {
            owner,
            domain,
            market,
            capital: position,
            id: regId,
            book,
            price,
            updater: owner.address,
            expiry: 1_000_000n,
            shape: flatBook(1_000n),
          },
          { programAddress: producer },
        ),
        publishFlatPrice(owner, nominee, 1n, 0n, anchor + BigInt(i)),
      ],
      [owner],
    );
    await send(
      [
        c.getOpenMakerLaneInstruction({
          ...init,
          owner,
          registration,
          margin,
          budget,
          position,
          lane,
          producer,
          programData,
          book,
          price,
          amount: 200_000n,
          baseLimit: 1_000n,
        }),
        c.getPreparePositionRecordInstruction({
          payer,
          layout,
          margin,
          position,
          record,
        }),
      ],
      [governance, owner],
    );
    publications.push(async () => {
      const state = maker
        .getPriceDecoder()
        .decode(await chain.read(price, producer));
      return send(
        [
          publishFlatPrice(
            owner,
            nominee,
            1n,
            state.sequence,
            anchor + BigInt(i),
          ),
        ],
        [owner],
      );
    });
    nominees.push(nominee);
  }
  await mark();
  await send(
    [
      c.getActivateLocalMarketInstruction({
        ...init,
        risk,
        layout,
        budget,
        insurance,
        fees,
        revision: 2n,
      }),
    ],
    [governance],
  );
  // The two neighboring pages on each side cover the bounded, single-shard demo.
  // Clearing computes and checks the required pages on every fill.
  const existing = new Set<Address>();
  for (const side of ["long", "short"] as const)
    for (const index of [-1n, 0n]) {
      const target = { market: id, shard: 0, side, index },
        path = await c.riskDirectoryPath(target);
      const page = await c.riskPageAddress(target);
      const instructions: Instruction[] = [];
      if (!existing.has(path[0].address))
        instructions.push(
          c.getPrepareDirectoryRootInstruction({
            payer,
            layout,
            node: path[0].address,
            shard: 0,
            side: side === "long" ? 0 : 1,
          }),
        );
      for (let n = 1; n < path.length; n++) {
        const node = path[n];
        if (!existing.has(node.address))
          instructions.push(
            c.getPrepareDirectoryChildInstruction({
              payer,
              parent: path[n - 1].address,
              node: node.address,
              level: node.level,
              prefix: node.prefix,
            }),
          );
      }
      instructions.push(
        c.getPrepareTickPageInstruction({
          payer,
          leaf: path.at(-1)!.address,
          page,
          pageId: index,
        }),
      );
      for (let n = 0; n < instructions.length; n += 4)
        await send(instructions.slice(n, n + 4));
      for (const item of path) existing.add(item.address);
    }
  publications.push(async () => {
    const action = await c.nextV03FundingAction(chain.rpc, 0, id, publisher, 6);
    if (action.kind === "sample" || action.kind === "finalize")
      await send(
        [action.instruction],
        action.kind === "sample" ? [publisher] : [],
      );
  });
  return { ...base, id, symbol, anchor: String(anchor), nominees };
}

const markets = [
  await seedMarket(0, "BTC", 100n),
  await seedMarket(1, "ETH", 60n),
];
function kit(ix: TransactionInstruction): Instruction {
  return {
    programAddress: ix.programId.address,
    data: ix.data,
    accounts: ix.keys.map((k) => ({
      address: k.pubkey.address,
      role: k.isSigner
        ? k.isWritable
          ? AccountRole.WRITABLE_SIGNER
          : AccountRole.READONLY_SIGNER
        : k.isWritable
          ? AccountRole.WRITABLE
          : AccountRole.READONLY,
    })),
  };
}
const [create, table] = await AddressLookupTableProgram.createLookupTable({
  authority: payer.publicKey,
  payer: payer.publicKey,
  recentSlot: await chain.rpc.call("getSlot", [{ commitment: "finalized" }]),
});
await send([kit(create)]);
const keys = new Set<Address>([
  domain,
  signing,
  ledger,
  vault,
  vaultAuthority,
  mint,
]);
for (const m of markets) {
  for (const value of Object.values(await marketAccounts(m.id)))
    keys.add(value);
  for (const nominee of m.nominees)
    for (const [k, v] of Object.entries(nominee))
      if (k !== "id") keys.add(address(String(v)));
  for (const side of ["long", "short"] as const)
    for (const index of [-1n, 0n])
      keys.add(
        await c.riskPageAddress({ market: m.id, shard: 0, side, index }),
      );
}
for (let n = 0; n < keys.size; n += 18)
  await send([
    kit(
      AddressLookupTableProgram.extendLookupTable({
        authority: payer.publicKey,
        payer: payer.publicKey,
        lookupTable: table,
        addresses: [...keys].slice(n, n + 18).map((k) => new PublicKey(k)),
      }),
    ),
  ]);
const venue: Venue = {
  genesis,
  domain,
  signing,
  ledger,
  vault,
  vaultAuthority,
  mint,
  program: c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  markets,
  table: table.address,
};
const faucet = new Map<Address, Promise<string>>();
async function fund(owner: Address) {
  const ata = await walletAccount(owner, mint);
  // The non-idempotent create locks a successful grant to this new token account.
  // Reserving the original promise also coalesces concurrent browser requests.
  return send([
    grantSol(owner, 100_000_000n),
    getCreateAssociatedTokenInstruction({ payer, owner, mint, ata }),
    getMintToInstruction({
      mint,
      token: ata,
      mintAuthority: payer,
      amount: 10_000n,
    }),
  ]);
}
let busy = false;
const timer = setInterval(async () => {
  if (busy) return;
  busy = true;
  try {
    for (const publish of publications) await publish();
  } catch (e) {
    console.error("Quote refresh", e);
  } finally {
    busy = false;
  }
}, 10_000);
const server = createServer(async (req, res) => {
  res.setHeader("Content-Type", "application/json");
  res.setHeader("Cache-Control", "no-store");
  try {
    if (req.headers.host !== "127.0.0.1:18124") throw Error("Unknown host");
    if (req.method === "GET" && req.url === "/config") {
      res.end(JSON.stringify(venue));
      return;
    }
    if (
      req.method !== "POST" ||
      req.headers.origin !== uiOrigin ||
      !req.url?.startsWith("/fund/")
    ) {
      res.writeHead(403);
      res.end("{}");
      return;
    }
    const owner = address(req.url.slice(6));
    let grant = faucet.get(owner);
    if (!grant) {
      grant = fund(owner);
      faucet.set(owner, grant);
    }
    try {
      res.end(JSON.stringify({ signature: await grant }));
    } catch (error) {
      if (faucet.get(owner) === grant) faucet.delete(owner);
      throw error;
    }
  } catch (e) {
    res.writeHead(400);
    res.end(
      JSON.stringify({
        error: e instanceof Error ? e.message : "Demo request refused",
      }),
    );
  }
});
server.listen(18124, "127.0.0.1", () => console.log("Local venue ready"));
server.on("close", () => clearInterval(timer));
